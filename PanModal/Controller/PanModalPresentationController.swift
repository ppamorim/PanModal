//
//  PanModalPresentationController.swift
//  PanModal
//
//  Copyright © 2019 Tiny Speck, Inc. All rights reserved.
//  Copyright 2026 Corkscrews
//

// Splitting this file would expose the controller's private state
// swiftlint:disable file_length

#if os(iOS)
import UIKit

/**
 The PanModalPresentationController is the middle layer between the presentingViewController
 and the presentedViewController.

 It controls the coordination between the individual transition classes as well as
 provides an abstraction over how the presented view is presented & displayed.

 For example, we add a drag indicator view above the presented view and
 a background overlay between the presenting & presented view.

 The presented view's layout configuration & presentation is defined using the PanModalPresentable.

 By conforming to the PanModalPresentable protocol & overriding values
 the presented view can define its layout configuration & presentation.
 */
open class PanModalPresentationController: UIPresentationController {

  /**
   Enum representing the possible presentation states
   */
  public enum PresentationState {
    case shortForm
    case longForm
  }

  /**
   Constants
   */
  struct Constants {
    static let dragIndicatorOffset = CGFloat(8.0)
    static let dragIndicatorSize = CGSize(width: 36.0, height: 5.0)
    static let snapMovementSensitivity = CGFloat(0.7)
    static let maximumRegularWidth = CGFloat(600.0)
    static let maximumOverscroll = CGFloat(60.0)
    static let overscrollRate = CGFloat(0.55)
  }

  // MARK: - Properties

  /**
   A flag to track if the presented view is animating
   */
  private var isPresentedViewAnimating = false {
    didSet {
      if isPresentedViewAnimating {
        panGestureRecognizer.isEnabled = false
      } else {
        panGestureRecognizer.isEnabled = true
      }
    }
  }

  /**
   A flag to determine if scrolling should seamlessly transition
   from the pan modal container view to the scroll view
   once the scroll limit has been reached.
   */
  private var extendsPanScrolling = true

  /**
   A flag to determine if scrolling should be limited to the longFormHeight.
   Return false to cap scrolling at .max height.
   */
  private var anchorModalToLongForm = true

  /**
   How far the embedded scroll view is scrolled from its top, including its top content inset
   */
  private var scrollViewYOffset: CGFloat = 0.0

  /**
   The offsets that `haltScrolling` moved the scroll view away from in this turn of the run loop
   */
  private var haltedOffsets: Set<CGFloat> = []

  /**
   An observer for the scroll view content offset
   */
  private var scrollObserver: NSKeyValueObservation? {
    didSet {
      oldValue?.invalidate()
    }
  }

  /**
   An observer for the scroll view content size
   */
  private var contentSizeObserver: NSKeyValueObservation? {
    didSet {
      oldValue?.invalidate()
    }
  }

  /**
   The current scroll view being observed
   */
  private weak var currentScrollView: UIScrollView?

  /**
   The part of the current scroll view's bottom content inset that was added by this class
   */
  private var addedBottomInset: CGFloat = 0

  // store the y positions so we don't have to keep re-calculating

  /**
   The y value for the short form presentation state
   */
  private var shortFormPosition: CGFloat = 0

  /**
   The y value for the long form presentation state
   */
  private var longFormPosition: CGFloat = 0

  /**
   The orientation that the current constraints of the presented view were created for
   */
  private var constrainedOrientation: PanModalOrientation?

  /**
   The constraints that own the layout of the presented view
   */
  private var layoutConstraints: [NSLayoutConstraint] = []

  /**
   Size of the presented view along the drag axis, relative to the container view
   */
  private var lengthConstraint: NSLayoutConstraint?

  /**
   Size of the presented view across the drag axis, relative to the container view
   */
  private var crossLengthConstraint: NSLayoutConstraint?

  /**
   Limits the width of the presented view, only active when there is a `maximumWidth`
   */
  private lazy var maximumWidthConstraint: NSLayoutConstraint =
    presentedView.widthAnchor.constraint(lessThanOrEqualToConstant: Constants.maximumRegularWidth)

  /**
   The current position of the presented view.
   Unlike its frame, this isn't rounded & doesn't depend on a layout pass
   */
  private var currentPosition: CGFloat {
    panContainerView.positionConstraint?.constant ?? 0
  }

  /**
   Determine anchored position based on the `anchorModalToLongForm` flag
   */
  private var anchoredPosition: CGFloat {
    guard let presentable = presentable else {
      return 0
    }

    if anchorModalToLongForm {
      return longFormPosition
    }

    return max(presentable.orientation == .horizontal ? presentable.horizontalOffset : presentable.verticalOffset, 0)
  }

  /**
   The width limit of the pan modal, nil when it isn't limited
   */
  var maximumWidth: CGFloat? {
    guard presentable?.orientation == .vertical,
          traitCollection.horizontalSizeClass == .regular
    else { return nil }
    return Constants.maximumRegularWidth
  }

  /**
   Configuration object for PanModalPresentationController
   */
  private var presentable: PanModalPresentable? {
    presentedViewController as? PanModalPresentable
  }

  // MARK: - Views

  /**
   Background view used as an overlay over the presenting view
   */
  private lazy var backgroundView: DimmedView = {
    let view: DimmedView
    if let color = presentable?.panModalBackgroundColor {
      view = DimmedView(dimColor: color)
    } else {
      view = DimmedView()
    }
    view.didTap = { [weak self] _ in
      guard let self = self,
            let presentable = self.presentable,
            presentable.allowsTapToDismiss else { return }
      self.presentedViewController.dismiss(animated: true)
    }
    return view
  }()

  /**
   A wrapper around the presented view so that we can modify
   the presented view apperance without changing
   the presented view's properties
   */
  private lazy var panContainerView: PanContainerView = {
    let view = PanContainerView(
      presentedView: presentedViewController.view,
      frame: containerView?.frame ?? .zero
    )
    view.backgroundColor = presentedViewController.view.backgroundColor ?? .clear
    view.isOpaque = false
    return view
  }()

  /**
   Drag Indicator View
   */
  private lazy var dragIndicatorView: DragIndicatorView = {
    let view: DragIndicatorView = DragIndicatorView()
    view.translatesAutoresizingMaskIntoConstraints = false
    view.backgroundColor = presentable?.dragIndicatorBackgroundColor
    view.layer.cornerRadius = Constants.dragIndicatorSize.height / 2.0
    return view
  }()

  /**
   Override presented view to return the pan container wrapper
   */
  public override var presentedView: UIView {
    // viewDidLoad can query presentedView, so run it before the lazy container's initializer to avoid creating two
    presentedViewController.loadViewIfNeeded()
    return panContainerView
  }

  // MARK: - Gesture Recognizers

  /**
   Gesture recognizer to detect & track pan gestures
   */
  private lazy var panGestureRecognizer: UIPanGestureRecognizer = {
    let gesture = UIPanGestureRecognizer(
      target: self,
      action: #selector(didPanOnPresentedView(_ :))
    )
    gesture.minimumNumberOfTouches = 1
    gesture.maximumNumberOfTouches = 1
    gesture.delegate = self
    return gesture
  }()

  /**
   Flag used to detect when the PanModal is being either dismissed
   by swiping it down or by calling the function `dismiss(_)`.
   */
  private var dismissFromGestureRecognizer: Bool = false

  // MARK: - Transitions

  override public func presentationTransitionWillBegin() {
    guard let containerView = self.containerView else {
      return
    }

    layoutBackgroundView(in: containerView)
    layoutPresentedView(in: containerView)
    configureScrollViewInsets()

    guard let coordinator = presentedViewController.transitionCoordinator else {
      backgroundView.dimState = .max
      return
    }

    containerView.setNeedsLayout()
    containerView.layoutIfNeeded()

    coordinator.animate(alongsideTransition: { [weak self] _ in
      guard let self = self else { return }
      self.adjustPresentedViewConstraints()
      self.backgroundView.dimState = .max
      self.presentedViewController.setNeedsStatusBarAppearanceUpdate()
    })
  }

  override public func presentationTransitionDidEnd(_ completed: Bool) {
    if completed {
      return
    }
    backgroundView.removeFromSuperview()
    dragIndicatorView.removeFromSuperview()
    presentedView.removeFromSuperview()
    cleanUp()
  }

  override public func dismissalTransitionWillBegin() {
    presentable?.panModalWillDismiss(fromGestureRecognizer: dismissFromGestureRecognizer)

    guard let coordinator = presentedViewController.transitionCoordinator else {
      backgroundView.dimState = .off
      return
    }

    /**
     Drag indicator is drawn outside of view bounds
     so hiding it on view dismiss means avoiding visual bugs
     */
    coordinator.animate(alongsideTransition: { [weak self] _ in
      self?.backgroundView.dimState = .off
      self?.dragIndicatorView.alpha = 0
      self?.presentingViewController.setNeedsStatusBarAppearanceUpdate()
    })
  }

  override public func dismissalTransitionDidEnd(_ completed: Bool) {
    defer { dismissFromGestureRecognizer = false }

    if !completed {
      dragIndicatorView.alpha = 1
      return
    }

    cleanUp()
    presentable?.panModalDidDismiss(fromGestureRecognizer: dismissFromGestureRecognizer)
  }

  /**
   Detaches from the views that can outlive this presentation
   */
  private func cleanUp() {
    observe(scrollView: nil)
    containerView?.removeGestureRecognizer(panGestureRecognizer)

    // Undo PanContainerView's change, as the view controller can be reused outside of a pan modal
    presentedViewController.view.translatesAutoresizingMaskIntoConstraints = true
  }

  /**
   Update presented view size in response to size class changes
   */
  override public func viewWillTransition(
    to size: CGSize,
    with coordinator: UIViewControllerTransitionCoordinator
  ) {
    super.viewWillTransition(to: size, with: coordinator)
    coordinator.animate(alongsideTransition: { [weak self] _ in
      guard let self = self else { return }

      // Positions depend on the container size: recalculate them, staying in the current form
      let positions = [self.longFormPosition, self.shortFormPosition]
      let isLongForm = self.nearest(to: self.currentPosition, inValues: positions) == self.longFormPosition
      self.containerView?.layoutIfNeeded()
      self.configureViewLayout()
      if !self.presentedViewController.isBeingDismissed {
        self.panContainerView.positionConstraint?.constant = isLongForm ? self.longFormPosition : self.shortFormPosition
      }

      self.adjustPresentedViewConstraints()
    })
  }

  /**
   Safely update the animation state
   */
  private func updateAnimationState(_ isAnimating: Bool) {
    isPresentedViewAnimating = isAnimating
  }

}

// MARK: - Public Methods

public extension PanModalPresentationController {

  /**
   Transition the PanModalPresentationController
   to the given presentation state
   */
  func transition(to state: PresentationState) {

    guard presentable?.shouldTransition(to: state) == true
    else {
      settleOverscroll()
      return
    }

    presentable?.willTransition(to: state)

    switch state {
    case .shortForm:
      snap(to: shortFormPosition)
    case .longForm:
      snap(to: longFormPosition)
    }
  }

  /**
   Operations on the scroll view, such as content height changes,
   or when inserting/deleting rows can cause the pan modal to jump,
   caused by the pan modal responding to content offset changes.

   To avoid this, you can call this method to perform scroll view updates,
   with scroll observation temporarily disabled.
   */
  func performUpdates(_ updates: () -> Void) {

    guard let scrollView: UIScrollView = presentable?.panScrollable
    else { return }

    // Pause scroll observer
    scrollObserver?.invalidate()
    scrollObserver = nil

    // Perform updates
    updates()

    // Resume scroll observer
    trackScrolling(scrollView)
    observe(scrollView: scrollView)
  }

  /**
   Updates the PanModalPresentationController layout
   based on values in the PanModalPresentable

   - Note: This should be called whenever any
   pan modal presentable value changes after the initial presentation
   */
  func setNeedsLayoutUpdate() {
    configureViewLayout()
    adjustPresentedViewConstraints()

    // Re-observe scroll view to ensure we're tracking the current one
    observe(scrollView: presentable?.panScrollable)

    configureScrollViewInsets()
  }

}

// MARK: - Presented View Layout Configuration

private extension PanModalPresentationController {

  /**
   Boolean flag to determine if the presented view is anchored
   */
  var isPresentedViewAnchored: Bool {

    guard !isPresentedViewAnimating && extendsPanScrolling else {
      return false
    }

    return currentPosition.rounded() <= anchoredPosition.rounded()
  }

  /**
   Adds the presented view to the given container view
   & configures the view elements such as drag indicator, rounded corners
   based on the pan modal presentable.
   */
  func layoutPresentedView(in containerView: UIView) {

    /**
     If the presented view controller does not conform to pan modal presentable
     don't configure
     */
    guard presentable != nil
    else { return }

    /**
     ⚠️ If this class is NOT used in conjunction with the PanModalPresentationAnimator
     & PanModalPresentable, the presented view should be added to the container view
     in the presentation animator instead of here
     */
    containerView.addSubview(presentedView)
    containerView.addGestureRecognizer(panGestureRecognizer)
    // Content is measured to find the positions, so it needs its final width first
    adjustPresentedViewConstraints()

    setNeedsLayoutUpdate()
    adjustPanContainerBackgroundColor()
  }

  /**
   Creates the constraints that own the layout of the presented view.
   Its size doesn't change while dragging, so it slides past the edge of the container view
   */
  func constrainPresentedView(to containerView: UIView, orientation: PanModalOrientation) {
    presentedView.translatesAutoresizingMaskIntoConstraints = false
    containerView.addSubview(dragIndicatorView)

    let position: NSLayoutConstraint
    let length: NSLayoutConstraint
    let crossLength: NSLayoutConstraint
    let crossCenter: NSLayoutConstraint

    switch orientation {
    case .vertical:
      position = presentedView.topAnchor.constraint(equalTo: containerView.topAnchor)
      length = presentedView.heightAnchor.constraint(equalTo: containerView.heightAnchor)
      crossLength = presentedView.widthAnchor.constraint(equalTo: containerView.widthAnchor)
      crossCenter = presentedView.centerXAnchor.constraint(equalTo: containerView.centerXAnchor)
      // Gives way to the maximum width
      crossLength.priority = UILayoutPriority(rawValue: 999)
    case .horizontal:
      position = presentedView.leftAnchor.constraint(equalTo: containerView.leftAnchor)
      length = presentedView.widthAnchor.constraint(equalTo: containerView.widthAnchor)
      crossLength = presentedView.heightAnchor.constraint(equalTo: containerView.heightAnchor)
      crossCenter = presentedView.centerYAnchor.constraint(equalTo: containerView.centerYAnchor)
    }

    position.constant = currentPosition
    NSLayoutConstraint.deactivate(layoutConstraints)
    layoutConstraints = [position, length, crossLength, crossCenter]
      + dragIndicatorConstraints(orientation: orientation)
    NSLayoutConstraint.activate(layoutConstraints)
    constrainedOrientation = orientation
    panContainerView.positionConstraint = position
    lengthConstraint = length
    crossLengthConstraint = crossLength
  }

  /**
   Updates the size & appearance of the presentedView & snaps it to the nearest form
   */
  func adjustPresentedViewConstraints() {

    guard let containerView = containerView,
          let presentable = presentable,
          presentedView.superview === containerView
    else { return }

    // The orientation can change after the presentation, for example on rotation
    if presentable.orientation != constrainedOrientation {
      constrainPresentedView(to: containerView, orientation: presentable.orientation)
    }

    lengthConstraint?.constant = -anchoredPosition
    crossLengthConstraint?.constant = presentable.orientation == .horizontal
      ? -presentable.verticalOffset
      : -presentable.horizontalOffset

    if let maximumWidth = maximumWidth {
      maximumWidthConstraint.constant = maximumWidth
    }
    maximumWidthConstraint.isActive = maximumWidth != nil

    // Snap to the nearest form, as size changes can leave the container out of sync.
    // While dismissing, the container is on its way offscreen and must not be pulled back.
    if !presentedViewController.isBeingDismissed {
      let positions = [shortFormPosition, longFormPosition]
      panContainerView.positionConstraint?.constant = nearest(to: currentPosition, inValues: positions)
    }

    addRoundedCorners(to: presentedView)
    dragIndicatorView.isHidden = !presentable.showDragIndicator

    containerView.layoutIfNeeded()

    // Compares the scroll view's content with its frame, so it needs the final layout
    extendsPanScrolling = presentable.allowsExtendedPanScrolling
  }

  /**
   Adds a background color to the pan container view
   in order to avoid a gap at the bottom
   during initial view presentation in longForm (when view bounces)
   */
  func adjustPanContainerBackgroundColor() {
    // The container may have been created during viewDidLoad, before the final color was set
    panContainerView.backgroundColor = presentedViewController.view.backgroundColor ?? .clear
  }

  /**
   Adds the background view to the view hierarchy
   & configures its layout constraints.
   */
  func layoutBackgroundView(in containerView: UIView) {
    backgroundView.translatesAutoresizingMaskIntoConstraints = false
    containerView.addSubview(backgroundView)
    backgroundView.topAnchor.constraint(equalTo: containerView.topAnchor).isActive = true
    backgroundView.leadingAnchor.constraint(equalTo: containerView.leadingAnchor).isActive = true
    backgroundView.trailingAnchor.constraint(equalTo: containerView.trailingAnchor).isActive = true
    backgroundView.bottomAnchor.constraint(equalTo: containerView.bottomAnchor).isActive = true
  }

  /**
   Constraints that keep the drag indicator outside of the presented view's leading edge along the drag axis
   */
  func dragIndicatorConstraints(orientation: PanModalOrientation) -> [NSLayoutConstraint] {
    switch orientation {
    case .vertical:
      return [
        dragIndicatorView.widthAnchor.constraint(equalToConstant: Constants.dragIndicatorSize.width),
        dragIndicatorView.heightAnchor.constraint(equalToConstant: Constants.dragIndicatorSize.height),
        dragIndicatorView.centerXAnchor.constraint(equalTo: presentedView.centerXAnchor),
        dragIndicatorView.bottomAnchor.constraint(
          equalTo: presentedView.topAnchor,
          constant: -Constants.dragIndicatorOffset
        )
      ]
    case .horizontal:
      return [
        dragIndicatorView.widthAnchor.constraint(equalToConstant: Constants.dragIndicatorSize.height),
        dragIndicatorView.heightAnchor.constraint(equalToConstant: Constants.dragIndicatorSize.width),
        dragIndicatorView.centerYAnchor.constraint(equalTo: presentedView.centerYAnchor),
        dragIndicatorView.rightAnchor.constraint(
          equalTo: presentedView.leftAnchor,
          constant: -Constants.dragIndicatorOffset
        )
      ]
    }
  }

  /**
   Calculates & stores the layout anchor points & options
   */
  func configureViewLayout() {

    guard let layoutPresentable = presentedViewController as? PanModalPresentable.LayoutType else {
      return
    }

    shortFormPosition = layoutPresentable.shortFormPosition
    longFormPosition = layoutPresentable.longFormPosition
    anchorModalToLongForm = layoutPresentable.anchorModalToLongForm

    containerView?.isUserInteractionEnabled = layoutPresentable.isUserInteractionEnabled
  }

  /**
   Configures the scroll view insets
   */
  func configureScrollViewInsets() {

    guard
      let scrollView = currentScrollView,
      !scrollView.isScrolling
    else { return }

    /**
     Disable vertical scroll indicator until we start to scroll
     to avoid visual bugs
     */
    scrollView.showsVerticalScrollIndicator = false
    scrollView.scrollIndicatorInsets = presentable?.scrollIndicatorInsets ?? .zero

    /**
     Add the safe area to the scroll view's own contentInset,
     replacing the inset added by the previous update
     */
    let bottomInset = presentingViewController.view.safeAreaInsets.bottom
    scrollView.contentInset.bottom += bottomInset - addedBottomInset
    addedBottomInset = bottomInset

    /**
     As we adjust the bounds during `handleScrollViewTopBounce`
     we should assume that contentInsetAdjustmentBehavior will not be correct
     */
    scrollView.contentInsetAdjustmentBehavior = .never
  }

}

// MARK: - Pan Gesture Event Handler

private extension PanModalPresentationController {

  /**
   The designated function for handling pan gesture events
   */
  @objc func didPanOnPresentedView(_ recognizer: UIPanGestureRecognizer) {

    if recognizer.state == .began {
      // The content can change after the last layout update, for example once it has loaded
      extendsPanScrolling = presentable?.allowsExtendedPanScrolling == true
    }

    guard
      shouldRespond(to: recognizer),
      let containerView = containerView
    else {
      recognizer.setTranslation(.zero, in: recognizer.view)
      settleOverscroll()
      return
    }

    switch recognizer.state {
    case .began, .changed:

      /**
       Respond accordingly to pan gesture translation
       */
      let previousPosition = currentPosition
      respond(to: recognizer)

      /**
       If presentedView is translated above the longForm threshold, treat as transition.
       Only when it gets there, as it stays at or above the threshold for the rest of the drag
       */
      if currentPosition <= anchoredPosition && previousPosition > anchoredPosition && extendsPanScrolling {
        presentable?.willTransition(to: .longForm)
      }

    default:

      let velocity = recognizer.velocity(in: presentedView)
      if presentable?.orientation == .horizontal {
        finishPan(velocity: velocity.x, offscreenPosition: containerView.bounds.width)
      } else {
        finishPan(velocity: velocity.y, offscreenPosition: containerView.bounds.height)
      }
    }
  }

  /**
   Transition to a presentation state or dismiss once the pan gesture ends
   */
  func finishPan(velocity: CGFloat, offscreenPosition: CGFloat) {
    /**
     Use velocity sensitivity value to restrict snapping
     */
    if isVelocityWithinSensitivityRange(velocity) {

      /**
       If velocity is within the sensitivity range,
       transition to a presentation state or dismiss entirely.

       This allows the user to dismiss directly from long form
       instead of going to the short form state first, if `shouldDismissWhenLongForm` is set.
       */
      if velocity < 0 {
        transition(to: .longForm)
      } else if presentable?.allowsDragToDismiss == false
        || (presentable?.shouldDismissWhenLongForm == false
            && currentPosition < shortFormPosition
            && nearest(to: currentPosition, inValues: [longFormPosition, offscreenPosition]) == longFormPosition) {
        transition(to: .shortForm)
      } else {
        dismissFromGestureRecognizer = true
        presentedViewController.dismiss(animated: true)
      }

    } else {

      /**
       The `offscreenPosition` is used to determine
       how close the presented view is to the edge of the screen
       */
      let position = nearest(to: currentPosition, inValues: [offscreenPosition, shortFormPosition, longFormPosition])

      if position == longFormPosition {
        transition(to: .longForm)
      } else if position == shortFormPosition || presentable?.allowsDragToDismiss == false {
        transition(to: .shortForm)
      } else {
        dismissFromGestureRecognizer = true
        presentedViewController.dismiss(animated: true)
      }
    }
  }

  /**
   Determine if the pan modal should respond to the gesture recognizer.

   If the pan modal is already being dragged & the delegate returns false, ignore until
   the recognizer is back to it's original state (.began)

   ⚠️ This is the only time we should be cancelling the pan modal gesture recognizer
   */
  func shouldRespond(to panGestureRecognizer: UIPanGestureRecognizer) -> Bool {
    guard
      presentable?.shouldRespond(to: panGestureRecognizer) == true ||
        !(panGestureRecognizer.state == .began || panGestureRecognizer.state == .cancelled)
    else {
      panGestureRecognizer.isEnabled = false
      panGestureRecognizer.isEnabled = true
      return false
    }
    return !shouldFail(panGestureRecognizer: panGestureRecognizer)
  }

  /**
   Communicate intentions to presentable and adjust subviews in containerView
   */
  func respond(to panGestureRecognizer: UIPanGestureRecognizer) {
    presentable?.willRespond(to: panGestureRecognizer)

    let translation: CGPoint = panGestureRecognizer.translation(in: presentedView)
    var displacement: CGFloat = presentable?.orientation == .horizontal ? translation.x : translation.y
    let limit = anchoredPosition
    var position = currentPosition

    if position < limit {
      // Back to the distance that was dragged, so that the modal returns along the same curve
      position = limit - dragDistance(forOverscroll: limit - position)
    } else if position < longFormPosition {
      /**
       If the presentedView is not anchored to long form, reduce the rate of movement
       above the threshold
       */
      displacement /= 2.0
    }
    position += displacement

    if position < limit {
      // Content that can scroll takes over at the limit
      let isScrollingContent = extendsPanScrolling && isPanningScrollView(panGestureRecognizer)
      position = isScrollingContent ? limit : limit - overscroll(forDragDistance: limit - position)
    }
    adjust(to: position)
    panGestureRecognizer.setTranslation(.zero, in: presentedView)
  }

  /**
   How far the presented view can be dragged past its anchored position, without leaving the container view
   */
  var overscrollLimit: CGFloat {
    max(min(Constants.maximumOverscroll, anchoredPosition), 0)
  }

  /**
   Resists the drag more & more as the overscroll gets closer to its limit, which is never reached
   */
  func overscroll(forDragDistance distance: CGFloat) -> CGFloat {
    let resisted = distance * Constants.overscrollRate
    return overscrollLimit * resisted / (overscrollLimit + resisted)
  }

  /**
   Inverse of `overscroll(forDragDistance:)`
   */
  func dragDistance(forOverscroll overscroll: CGFloat) -> CGFloat {
    overscrollLimit * overscroll / (Constants.overscrollRate * (overscrollLimit - overscroll))
  }

  /**
   Brings the presented view back when the drag ends without a transition
   */
  func settleOverscroll() {
    if currentPosition < anchoredPosition {
      snap(to: anchoredPosition)
    }
  }

  /**
   Determines if we should fail the gesture recognizer based on certain conditions

   We fail the presented view's pan gesture recognizer if we are actively scrolling on the scroll view.
   This allows the user to drag whole view controller from outside scrollView touch area.

   Unfortunately, cancelling a gestureRecognizer means that we lose the effect of transition scrolling
   from one view to another in the same pan gesture so don't cancel
   */
  func shouldFail(panGestureRecognizer: UIPanGestureRecognizer) -> Bool {

    /**
     Allow api consumers to override the internal conditions &
     decide if the pan gesture recognizer should be prioritized.

     ⚠️ This is the only time we should be cancelling the panScrollable recognizer,
     for the purpose of ensuring we're no longer tracking the scrollView
     */
    guard !shouldPrioritize(panGestureRecognizer: panGestureRecognizer) else {
      presentable?.panScrollable?.panGestureRecognizer.isEnabled = false
      presentable?.panScrollable?.panGestureRecognizer.isEnabled = true
      return false
    }

    guard
      isPresentedViewAnchored,
      // An overscrolled view has to follow the drag until it is back
      currentPosition >= anchoredPosition,
      let scrollView: UIScrollView = presentable?.panScrollable,
      scrollView.contentOffset.y > -scrollView.contentInset.top
    else {
      return false
    }

    return isPanningScrollView(panGestureRecognizer)
  }

  /**
   Determine if the gesture is over the embedded scrollView, or already scrolls it
   */
  func isPanningScrollView(_ panGestureRecognizer: UIPanGestureRecognizer) -> Bool {
    guard let scrollView = presentable?.panScrollable else { return false }
    return scrollView.bounds.contains(panGestureRecognizer.location(in: scrollView)) || scrollView.isScrolling
  }

  /**
   Determine if the presented view's panGestureRecognizer should be prioritized over
   embedded scrollView's panGestureRecognizer.
   */
  func shouldPrioritize(panGestureRecognizer: UIPanGestureRecognizer) -> Bool {
    panGestureRecognizer.state == .began &&
    presentable?.shouldPrioritize(panModalGestureRecognizer: panGestureRecognizer) == true
  }

  /**
   Check if the given velocity is within the sensitivity range
   */
  func isVelocityWithinSensitivityRange(_ velocity: CGFloat) -> Bool {
    (abs(velocity) - (1000 * (1 - Constants.snapMovementSensitivity))) > 0
  }

  func snap(to position: CGFloat) {
    let position = max(position, anchoredPosition)
    // Apply pending layout first, so that it isn't animated
    containerView?.layoutIfNeeded()

    updateAnimationState(true)
    PanModalAnimator.animate(
      { [weak self] in
        self?.adjust(to: position)
      },
      config: presentable,
      { [weak self] _ in
        // Also reset when interrupted, otherwise the pan gesture stays disabled
        self?.updateAnimationState(false)
      }
    )
  }

  /**
   Sets the position of the presentedView & adjusts the backgroundView.
   */
  func adjust(to position: CGFloat) {
    panContainerView.positionConstraint?.constant = position
    // Restores the length reduced by `handleScrollViewTopBounce`,
    // and extends it during an overscroll to avoid a gap at the opposite edge
    lengthConstraint?.constant = -min(position, anchoredPosition)
    let safeAreaInsets = panContainerView.safeAreaInsets
    containerView?.layoutIfNeeded()

    // The safe area depends on the position, but moving the presented view doesn't lay out its content again
    if panContainerView.safeAreaInsets != safeAreaInsets {
      presentedViewController.view.setNeedsLayout()
      containerView?.layoutIfNeeded()
    }

    guard currentPosition > shortFormPosition else {
      backgroundView.dimState = .max
      return
    }

    let containerSize = containerView?.bounds.size ?? .zero
    let offscreenPosition = presentable?.orientation == .horizontal ? containerSize.width : containerSize.height
    guard offscreenPosition > shortFormPosition else {
      backgroundView.dimState = .off
      return
    }
    // Fades out completely once the presented view is offscreen
    let displacementFromShortForm: CGFloat = currentPosition - shortFormPosition
    backgroundView.dimState = .percent(1.0 - displacementFromShortForm / (offscreenPosition - shortFormPosition))
  }

  /**
   Finds the nearest value to a given number out of a given array of float values

   - Parameters:
   - number: reference float we are trying to find the closest value to
   - values: array of floats we would like to compare against
   */
  func nearest(to number: CGFloat, inValues values: [CGFloat]) -> CGFloat {
    guard let nearestVal: CGFloat = values.min(by: { abs(number - $0) < abs(number - $1) })
    else { return number }
    return nearestVal
  }
}

// MARK: - UIScrollView Observer

private extension PanModalPresentationController {

  /**
   Creates & stores an observer on the given scroll view's content offset.
   This allows us to track scrolling without overriding the scrollView delegate
   */
  func observe(scrollView: UIScrollView?) {
    // If the scroll view hasn't changed, don't recreate the observer unless `performUpdates` paused it
    guard scrollView !== currentScrollView || scrollObserver == nil else { return }

    scrollObserver = nil

    if scrollView !== currentScrollView {
      contentSizeObserver = nil
      // The previous scroll view can be shown again, so don't leave our inset in it
      currentScrollView?.contentInset.bottom -= addedBottomInset
      addedBottomInset = 0
      currentScrollView = scrollView
      haltedOffsets.removeAll()
      // Hold the new scroll view where it is, not where the previous one was.
      // An offset of 0 is at the top too: UIKit doesn't move it when a top inset is set before scrolling
      scrollViewYOffset = scrollView.map { $0.contentOffset.y > 0 ? $0.contentOffset.y + $0.contentInset.top : 0 } ?? 0
    }

    // Create new observer if we have a scroll view
    guard let scrollView = scrollView else { return }

    scrollObserver = scrollView.observe(
      \.contentOffset, options: [.old, .new]
    ) { [weak self] scrollView, change in
      guard let self = self,
            self.containerView != nil,
            !self.presentedViewController.isBeingDismissed,
            !self.presentedViewController.isBeingPresented else {
        return
      }

      self.didPanOnScrollView(scrollView, change: change)
    }

    if contentSizeObserver == nil {
      contentSizeObserver = scrollView.observe(
        \.contentSize, options: [.old, .new]
      ) { [weak self] _, change in
        guard let self = self,
              change.oldValue != change.newValue,
              self.containerView != nil,
              !self.presentedViewController.isBeingDismissed else {
          return
        }

        self.extendsPanScrolling = self.presentable?.allowsExtendedPanScrolling == true
      }
    }
  }

  /**
   Scroll view content offset change event handler

   Also when scrollView is scrolled to the top, we disable the scroll indicator
   otherwise glitchy behaviour occurs

   This is also shown in Apple Maps (reverse engineering)
   which allows us to seamlessly transition scrolling from the panContainerView to the scrollView
   */
  func didPanOnScrollView(
    _ scrollView: UIScrollView,
    change: NSKeyValueObservedChange<CGPoint>
  ) {

    guard
      !presentedViewController.isBeingDismissed,
      !presentedViewController.isBeingPresented
    else { return }

    if !isPresentedViewAnchored && scrollView.contentOffset.y > -scrollView.contentInset.top {
      haltScrolling(scrollView)
      return
    }

    if scrollView.isScrolling || isPresentedViewAnimating {
      if isPresentedViewAnchored {
        trackScrolling(scrollView)
        return
      }
      haltScrolling(scrollView)
      return
    }

    if presentedViewController.view.isKind(of: UIScrollView.self)
        && !isPresentedViewAnimating
        && scrollView.contentOffset.y <= -scrollView.contentInset.top {
      handleScrollViewTopBounce(scrollView: scrollView, change: change)
      return
    }

    trackScrolling(scrollView)
  }

  /**
   Halts the scroll of a given scroll view & anchors it at the `scrollViewYOffset`
   */
  func haltScrolling(_ scrollView: UIScrollView) {
    let yOffset = scrollViewYOffset - scrollView.contentInset.top
    // Setting the offset notifies the observer again, so skip it when already there (within rounding)
    if abs(scrollView.contentOffset.y - yOffset) > 0.1 {
      if haltedOffsets.isEmpty {
        DispatchQueue.main.async { [weak self] in self?.haltedOffsets.removeAll() }
      }
      if haltedOffsets.insert(scrollView.contentOffset.y).inserted {
        scrollView.setContentOffset(CGPoint(x: scrollView.contentOffset.x, y: yOffset), animated: false)
      } else {
        // UIKit moved it back, as tables do when their rows change. Insisting would overflow the stack
        scrollViewYOffset = max(scrollView.contentOffset.y + scrollView.contentInset.top, 0)
      }
    }
    scrollView.showsVerticalScrollIndicator = false
  }

  /**
   As the user scrolls, track & save the scroll view y offset.
   This helps halt scrolling when we want to hold the scroll view in place.
   */
  func trackScrolling(_ scrollView: UIScrollView) {
    scrollViewYOffset = max(scrollView.contentOffset.y + scrollView.contentInset.top, 0.0)
    scrollView.showsVerticalScrollIndicator = true
  }

  /**
   To ensure that the scroll transition between the scrollView & the modal
   is completely seamless, we need to handle the case where content offset is negative.

   In this case, we follow the curve of the decelerating scroll view.
   This gives the effect that the modal view and the scroll view are one view entirely.

   - Note: This works best where the view behind view controller is a UIScrollView.
   So, for example, a UITableViewController.
   */
  func handleScrollViewTopBounce(
    scrollView: UIScrollView,
    change: NSKeyValueObservedChange<CGPoint>
  ) {
    // Horizontal modals don't move along the scroll direction
    guard let oldYValue = change.oldValue?.y, scrollView.isDecelerating, presentable?.orientation == .vertical
    else { return }

    let yOffset = scrollView.contentOffset.y

    if oldYValue > yOffset {
      /**
       Move the view in the opposite direction to the decreasing bounds
       until half way through the deceleration so that it appears
       as if we're transferring the scrollView drag momentum to the entire view.
       Decrease the length by the same offset so the scroll view stays in place
       and we can still get updates on its content offset
       */
      panContainerView.positionConstraint?.constant = longFormPosition - yOffset
      lengthConstraint?.constant = yOffset - anchoredPosition
    } else {
      scrollViewYOffset = 0
      snap(to: longFormPosition)
    }

    scrollView.showsVerticalScrollIndicator = false
  }
}

// MARK: - UIGestureRecognizerDelegate

extension PanModalPresentationController: UIGestureRecognizerDelegate {
  /**
   Do not require any other gesture recognizers to fail
   */
  public func gestureRecognizer(
    _ gestureRecognizer: UIGestureRecognizer,
    shouldBeRequiredToFailBy otherGestureRecognizer: UIGestureRecognizer
  ) -> Bool {
    false
  }

  /**
   Allow simultaneous gesture recognizers only when the other gesture recognizer's view
   is the pan scrollable view
   */
  public func gestureRecognizer(
    _ gestureRecognizer: UIGestureRecognizer,
    shouldRecognizeSimultaneouslyWith otherGestureRecognizer: UIGestureRecognizer
  ) -> Bool {
    guard let scrollView = presentable?.panScrollable else {
      return false
    }

    // Only allow simultaneous recognition with the scroll view's pan gesture
    return otherGestureRecognizer.view == scrollView &&
           otherGestureRecognizer is UIPanGestureRecognizer
  }

  /**
   Determine if the gesture recognizer should begin
   */
  public func gestureRecognizerShouldBegin(
    _ gestureRecognizer: UIGestureRecognizer
  ) -> Bool {
    guard let panGesture = gestureRecognizer as? UIPanGestureRecognizer else {
      return true
    }

    // Don't allow gesture to begin if we're in the middle of an animation
    if isPresentedViewAnimating {
      return false
    }

    // Check if the gesture should be allowed based on the presentable's configuration
    guard let presentable = presentable,
          presentable.shouldRespond(to: panGesture) else {
      return false
    }

    // Get the velocity and translation
    let velocity = panGesture.velocity(in: presentedView)
    let translation = panGesture.translation(in: presentedView)

    // Slow drags can begin without a velocity
    let direction = velocity == .zero ? translation : velocity

    // Determine if the gesture is in the correct direction based on orientation
    switch presentable.orientation {
    case .vertical:
      return abs(direction.y) >= abs(direction.x) && translation.y != 0
    case .horizontal:
      return abs(direction.x) >= abs(direction.y) && translation.x != 0
    }
  }

  /**
   Handle gesture recognizer state changes
   */
  public func gestureRecognizer(_ gestureRecognizer: UIGestureRecognizer, shouldReceive touch: UITouch) -> Bool {
    // Don't allow gesture if we're in the middle of an animation
    if isPresentedViewAnimating {
      return false
    }

    return true
  }
}

// MARK: - Rounded Corners

private extension PanModalPresentationController {
  /**
   Rounds the corners of the edge that the given view is dragged from, or removes the rounding
   */
  func addRoundedCorners(to view: UIView) {
    let radius = presentable?.shouldRoundTopCorners == true ? presentable?.cornerRadius ?? 0 : 0

    view.layer.cornerRadius = radius
    view.layer.masksToBounds = radius != 0
    view.layer.cornerCurve = .continuous
    view.layer.maskedCorners = presentable?.orientation == .horizontal
      ? [.layerMinXMinYCorner, .layerMinXMaxYCorner]
      : [.layerMinXMinYCorner, .layerMaxXMinYCorner]
  }
}

// MARK: - Helper Extensions

private extension UIScrollView {
  /**
   A flag to determine if a scroll view is scrolling
   */
  var isScrolling: Bool {
    return isDragging && !isDecelerating || isTracking
  }
}
#endif
