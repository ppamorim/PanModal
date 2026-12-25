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

    let dragIndicatorView: DragIndicatorView? = transitionContext.containerView.dragIndicatorView

    let orientation: PanModalOrientation = presentable?.orientation ?? PanModalOrientation.vertical

    if presentable?.shouldUseAppearanceTransitions == true {

      // Presents the view in shortForm position, initially
      let position: CGFloat = presentable?.shortFormPosition ?? 0.0

      // Use panView as presentingView if it already exists within the containerView
      let panView: UIView = transitionContext.containerView.panContainerView ?? toVC.view

      // Move presented view offscreen (from the bottom)
      panView.frame = transitionContext.finalFrame(for: toVC)

      switch orientation {
      case PanModalOrientation.vertical:
        panView.frame.origin.y = transitionContext.containerView.frame.height
        dragIndicatorView?.frame.origin.y = transitionContext.containerView.frame.height
      case PanModalOrientation.horizontal:
        panView.frame.origin.y = presentable?.topLayoutOffset ?? 0.0
        panView.frame.origin.x = transitionContext.containerView.frame.width
        panView.frame.size.height -= (presentable?.topLayoutOffset ?? 0.0) +  (presentable?.bottomLayoutOffset ?? 0.0)
        dragIndicatorView?.frame.origin.x = transitionContext.containerView.frame.width
      }

      // Haptic feedback
      if presentable?.isHapticFeedbackEnabled == true {
        feedbackGenerator?.selectionChanged()
      }

      PanModalAnimator.animate(
        {
          switch orientation {
          case PanModalOrientation.vertical:
            panView.frame.origin.y = position
            dragIndicatorView?.frame.origin.y = position
          case PanModalOrientation.horizontal:
            panView.frame.origin.x = position
          }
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

    // Move presented view offscreen (from the bottom)
    panContainerView.frame = transitionContext.finalFrame(for: toVC)

    switch orientation {
    case PanModalOrientation.vertical:
      panContainerView.frame.origin.y = transitionContext.containerView.frame.height
    case PanModalOrientation.horizontal:
      panContainerView.frame.origin.x = transitionContext.containerView.frame.width
    }

    // Haptic feedback
    if presentable?.isHapticFeedbackEnabled == true {
      feedbackGenerator?.selectionChanged()
    }

    PanModalAnimator.animate(
      {
        switch orientation {
        case PanModalOrientation.vertical:
          panContainerView.frame.origin.y = position
          dragIndicatorView?.frame.origin.y = position
        case PanModalOrientation.horizontal:
          panContainerView.frame.origin.x = position
          dragIndicatorView?.frame.origin.x = position
        }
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

    let dragIndicatorView: DragIndicatorView? = transitionContext.containerView.dragIndicatorView

    let panView: UIView = transitionContext.containerView.panContainerView ?? fromVC.view

    PanModalAnimator.animate(
      {
        switch orientation {
        case PanModalOrientation.vertical:
          panView.frame.origin.y = transitionContext.containerView.frame.height
          dragIndicatorView?.frame.origin.y = transitionContext.containerView.frame.height
        case PanModalOrientation.horizontal:
          panView.frame.origin.x = transitionContext.containerView.frame.width
          dragIndicatorView?.frame.origin.x = transitionContext.containerView.frame.width
        }
      }, config: presentable
    ) { _ in
      fromVC.view.removeFromSuperview()
      // Calls viewDidAppear and viewDidDisappear
      toVC.endAppearanceTransition()
      transitionContext.completeTransition(!transitionContext.transitionWasCancelled)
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
