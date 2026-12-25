//
//  PanModalPresentationAnimator.swift
//  PanModal
//
//  Copyright © 2019 Tiny Speck, Inc. All rights reserved.
//  Copyright 2026 Corkscrews
//

#if os(iOS)
import UIKit

/**
 Handles the animation of the presentedViewController as it is presented or dismissed.

 This is a vertical animation that
 - Animates up from the bottom of the screen
 - Dismisses from the top to the bottom of the screen

 This can be used as a standalone object for transition animation,
 but is primarily used in the PanModalPresentationDelegate for handling pan modal transitions.

 - Note: The presentedViewController can conform to PanModalPresentable to adjust
 it's starting position through manipulating the shortForm
 */

public class PanModalPresentationAnimator: NSObject {

  /**
   Enum representing the possible transition styles
   */
  public enum TransitionStyle {
    case presentation
    case dismissal
  }

  // MARK: - Properties

  /**
   The transition style
   */
  private let transitionStyle: TransitionStyle

  /**
   Haptic feedback generator (during presentation)
   */
  private var feedbackGenerator: UISelectionFeedbackGenerator?

  // MARK: - Initializers

  required public init(transitionStyle: TransitionStyle) {
    self.transitionStyle = transitionStyle
    super.init()

    /**
     Prepare haptic feedback, only during the presentation state
     */
    if case .presentation = transitionStyle {
      feedbackGenerator = UISelectionFeedbackGenerator()
      feedbackGenerator?.prepare()
    }
  }

  /**
   Animate presented view controller presentation
   */
  private func animatePresentation(transitionContext: UIViewControllerContextTransitioning) {

    guard
      let toVC = transitionContext.viewController(forKey: .to),
      let fromVC = transitionContext.viewController(forKey: .from)
    else { return }

    let presentable: PanModalPresentable.LayoutType? = panModalLayoutType(from: transitionContext)

    let orientation: PanModalOrientation = presentable?.orientation ?? PanModalOrientation.vertical

    let containerView: UIView = transitionContext.containerView

    if presentable?.shouldUseAppearanceTransitions == true {

      // Presents the view in shortForm position, initially
      let position: CGFloat = presentable?.shortFormPosition ?? 0.0

      // Use panView as presentingView if it already exists within the containerView
      let panView: UIView = transitionContext.containerView.panContainerView ?? toVC.view

      // Frame of a standalone view, a PanContainerView is laid out by its constraints
      if !(panView is PanContainerView) {
        panView.frame = transitionContext.finalFrame(for: toVC)
        if orientation == .horizontal {
          panView.frame.origin.y = presentable?.topLayoutOffset ?? 0.0
          panView.frame.size.height -= (presentable?.topLayoutOffset ?? 0.0) +  (presentable?.bottomLayoutOffset ?? 0.0)
        }
      }

      // Move presented view offscreen (from the bottom)
      move(panView, to: offscreenPosition(in: containerView, orientation: orientation), orientation: orientation, in: containerView)

      // Haptic feedback
      if presentable?.isHapticFeedbackEnabled == true {
        feedbackGenerator?.selectionChanged()
      }

      PanModalAnimator.animate(
        {
          self.move(panView, to: position, orientation: orientation, in: containerView)
        }, config: presentable
      ) { [weak self] _ in
        // Calls viewDidAppear and viewDidDisappear
        transitionContext.completeTransition(!transitionContext.transitionWasCancelled)
        self?.feedbackGenerator = nil
      }

      return
    }

    // Calls viewWillAppear and viewWillDisappear
    fromVC.beginAppearanceTransition(false, animated: true)

    // Presents the view in shortForm position, initially
    let position: CGFloat = presentable?.shortFormPosition ?? 0.0

    // Use panView as presentingView if it already exists within the containerView
    let panContainerView: UIView = transitionContext.containerView.panContainerView ?? toVC.view

    // Frame of a standalone view, a PanContainerView is laid out by its constraints
    if !(panContainerView is PanContainerView) {
      panContainerView.frame = transitionContext.finalFrame(for: toVC)
    }

    // Move presented view offscreen (from the bottom)
    move(panContainerView, to: offscreenPosition(in: containerView, orientation: orientation), orientation: orientation, in: containerView)

    // Haptic feedback
    if presentable?.isHapticFeedbackEnabled == true {
      feedbackGenerator?.selectionChanged()
    }

    PanModalAnimator.animate(
      {
        self.move(panContainerView, to: position, orientation: orientation, in: containerView)
      },
      config: presentable
    ) { [weak self] _ in
      // Calls viewDidAppear and viewDidDisappear
      fromVC.endAppearanceTransition()
      transitionContext.completeTransition(!transitionContext.transitionWasCancelled)
      self?.feedbackGenerator = nil
    }
  }

  /**
   Animate presented view controller dismissal
   */
  private func animateDismissal(transitionContext: UIViewControllerContextTransitioning) {

    guard
      let toVC = transitionContext.viewController(forKey: .to),
      let fromVC = transitionContext.viewController(forKey: .from)
    else { return }

    // Calls viewWillAppear and viewWillDisappear
    toVC.beginAppearanceTransition(true, animated: true)

    let presentable = panModalLayoutType(from: transitionContext)

    let orientation: PanModalOrientation = presentable?.orientation ?? PanModalOrientation.vertical

    let containerView: UIView = transitionContext.containerView

    let panView: UIView = transitionContext.containerView.panContainerView ?? fromVC.view

    // Apply pending layout first, so that it isn't animated
    containerView.layoutIfNeeded()

    PanModalAnimator.animate(
      {
        self.move(panView, to: self.offscreenPosition(in: containerView, orientation: orientation), orientation: orientation, in: containerView)
      }, config: presentable
    ) { _ in
      fromVC.view.removeFromSuperview()
      // Calls viewDidAppear and viewDidDisappear
      toVC.endAppearanceTransition()
      transitionContext.completeTransition(!transitionContext.transitionWasCancelled)
    }
  }

  /**
   Position at which the pan modal is out of the container view
   */
  private func offscreenPosition(in containerView: UIView, orientation: PanModalOrientation) -> CGFloat {
    orientation == .horizontal ? containerView.frame.width : containerView.frame.height
  }

  /**
   Moves the view along the axis of its orientation, through its constraint if it has one.
   A standalone view, without a PanModalPresentationController, is moved by its frame
   */
  private func move(
    _ panView: UIView,
    to position: CGFloat,
    orientation: PanModalOrientation,
    in containerView: UIView
  ) {
    if let positionConstraint = (panView as? PanContainerView)?.positionConstraint {
      positionConstraint.constant = position
      containerView.layoutIfNeeded()
      return
    }

    switch orientation {
    case .vertical:
      panView.frame.origin.y = position
    case .horizontal:
      panView.frame.origin.x = position
    }
  }

  /**
   Extracts the PanModal from the transition context, if it exists
   */
  private func panModalLayoutType(from context: UIViewControllerContextTransitioning) -> PanModalPresentable.LayoutType? {
    switch transitionStyle {
    case .presentation:
      return context.viewController(forKey: .to) as? PanModalPresentable.LayoutType
    case .dismissal:
      return context.viewController(forKey: .from) as? PanModalPresentable.LayoutType
    }
  }

}

// MARK: - UIViewControllerAnimatedTransitioning Delegate

extension PanModalPresentationAnimator: UIViewControllerAnimatedTransitioning {

  /**
   Returns the transition duration
   */
  public func transitionDuration(using transitionContext: UIViewControllerContextTransitioning?) -> TimeInterval {
    guard
      let context = transitionContext,
      let presentable = panModalLayoutType(from: context)
    else { return PanModalAnimator.Constants.defaultTransitionDuration }
    return presentable.transitionDuration
  }

  /**
   Performs the appropriate animation based on the transition style
   */
  public func animateTransition(using transitionContext: UIViewControllerContextTransitioning) {
    switch transitionStyle {
    case .presentation:
      animatePresentation(transitionContext: transitionContext)
    case .dismissal:
      animateDismissal(transitionContext: transitionContext)
    }
  }

}
#endif
