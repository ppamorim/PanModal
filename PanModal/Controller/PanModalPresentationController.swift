//
//  PanModalPresentationController.swift
//  PanModal
//
//  Copyright © 2019 Tiny Speck, Inc. All rights reserved.
//  Copyright 2026 Corkscrews
//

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
    static let minimumTransitionDuration: Double = 0.15
    static let maximumTransitionDuration: Double = 0.5
    static let defaultTransitionDuration: Double = 0.3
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
   The y content offset value of the embedded scroll view
   */
  private var scrollViewYOffset: CGFloat = 0.0

  /**
   An observer for the scroll view content offset
   */
  private var scrollObserver: NSKeyValueObservation? {
    didSet {
      oldValue?.invalidate()
    }
  }

  /**
   The current scroll view being observed
   */
  private weak var currentScrollView: UIScrollView?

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

  /**
   Get the validated transition duration from the presentable
   */
  private var validatedTransitionDuration: Double {
    guard let presentable = presentable else {
      return Constants.defaultTransitionDuration
    }

    let duration = presentable.transitionDuration
    return min(max(duration, Constants.minimumTransitionDuration), Constants.maximumTransitionDuration)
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

  // MARK: - Deinitializers

  deinit {
    // Clean up scroll view observation
    scrollObserver?.invalidate()
    scrollObserver = nil

    // Remove gesture recognizer
    containerView?.removeGestureRecognizer(panGestureRecognizer)

    // Clear references
    currentScrollView = nil
  }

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
      self?.presentingViewController.setNeedsStatusBarAppearanceUpdate()
    })
  }

  override public func dismissalTransitionDidEnd(_ completed: Bool) {
    if !completed {
      return
    }

    // Clean up after dismissal
    scrollObserver?.invalidate()
    scrollObserver = nil
    currentScrollView = nil
    containerView?.removeGestureRecognizer(panGestureRecognizer)

    // Undo PanContainerView's change, as the view controller can be reused outside of a pan modal
    presentedViewController.view.translatesAutoresizingMaskIntoConstraints = true

    presentable?.panModalDidDismiss(fromGestureRecognizer: dismissFromGestureRecognizer)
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
      guard let self = self,
            let presentable = self.presentable
      else { return }

      // Positions depend on the container size: recalculate them, staying in the current form
      let positions = [self.longFormPosition, self.shortFormPosition]
      let isLongForm = self.nearest(to: self.currentPosition, inValues: positions) == self.longFormPosition
      self.containerView?.layoutIfNeeded()
      self.configureViewLayout()
      if !self.presentedViewController.isBeingDismissed {
        self.panContainerView.positionConstraint?.constant = isLongForm ? self.longFormPosition : self.shortFormPosition
      }

      self.adjustPresentedViewConstraints()
      if presentable.shouldRoundTopCorners {
        self.addRoundedCorners(to: self.presentedView)
      }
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
    else { return }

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
    if let scrollView = presentable?.panScrollable {
      observe(scrollView: scrollView)
    } else {
      observe(scrollView: nil)
    }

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
    guard let presentable = presentable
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

    if presentable.shouldRoundTopCorners {
      addRoundedCorners(to: presentedView)
    }

    if presentable.showDragIndicator {
      addDragIndicatorView(to: containerView, on: presentedView)
    }

    setNeedsLayoutUpdate()
    adjustPanContainerBackgroundColor()
  }

  /**
   Creates the constraints that own the layout of the presented view.
   Its size doesn't change while dragging, so it slides past the edge of the container view
   */
  func constrainPresentedView(to containerView: UIView, orientation: PanModalOrientation) {
    presentedView.translatesAutoresizingMaskIntoConstraints = false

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
    NSLayoutConstraint.activate(layoutConstraints)
    constrainedOrientation = orientation
    panContainerView.positionConstraint = position
    lengthConstraint = length
    crossLengthConstraint = crossLength
  }

  /**
   Updates the size of the presentedView & snaps it to the nearest form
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

    containerView.layoutIfNeeded()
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
   Adds the drag indicator view to the view hierarchy
   & configures its layout constraints.
   */
  func addDragIndicatorView(to view: UIView, on presentedView: UIView) {
    view.addSubview(dragIndicatorView)
    let presentable = presentable?.orientation ?? PanModalOrientation.vertical
    switch presentable {
    case .vertical:
      dragIndicatorView.widthAnchor.constraint(equalToConstant: Constants.dragIndicatorSize.width).isActive = true
      dragIndicatorView.heightAnchor.constraint(equalToConstant: Constants.dragIndicatorSize.height).isActive = true
      dragIndicatorView.centerXAnchor.constraint(equalTo: presentedView.centerXAnchor).isActive = true
      dragIndicatorView.bottomAnchor.constraint(equalTo: presentedView.topAnchor, constant: -Constants.dragIndicatorOffset).isActive = true
    case .horizontal:
      dragIndicatorView.widthAnchor.constraint(equalToConstant: Constants.dragIndicatorSize.height).isActive = true
      dragIndicatorView.heightAnchor.constraint(equalToConstant: Constants.dragIndicatorSize.width).isActive = true
      dragIndicatorView.centerYAnchor.constraint(equalTo: presentedView.centerYAnchor).isActive = true
      dragIndicatorView.trailingAnchor.constraint(equalTo: presentedView.leadingAnchor, constant: -Constants.dragIndicatorOffset).isActive = true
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
    extendsPanScrolling = layoutPresentable.allowsExtendedPanScrolling

    containerView?.isUserInteractionEnabled = layoutPresentable.isUserInteractionEnabled
  }

  /**
   Configures the scroll view insets
   */
  func configureScrollViewInsets() {

    guard
      let scrollView = presentable?.panScrollable,
      !scrollView.isScrolling
    else { return }

    /**
     Disable vertical scroll indicator until we start to scroll
     to avoid visual bugs
     */
    scrollView.showsVerticalScrollIndicator = false
    scrollView.scrollIndicatorInsets = presentable?.scrollIndicatorInsets ?? .zero

    /**
     Set the appropriate contentInset as the configuration within this class
     offsets it
     */
    if #available(iOS 11.0, *) {
      scrollView.contentInset.bottom = presentingViewController.view.safeAreaInsets.bottom
    } else {
      scrollView.contentInset.bottom = presentingViewController.bottomLayoutGuide.length
    }

    /**
     As we adjust the bounds during `handleScrollViewTopBounce`
     we should assume that contentInsetAdjustmentBehavior will not be correct
     */
    if #available(iOS 11.0, *) {
      scrollView.contentInsetAdjustmentBehavior = .never
    }
  }

}

// MARK: - Pan Gesture Event Handler

private extension PanModalPresentationController {

  /**
   The designated function for handling pan gesture events
   */
  @objc func didPanOnPresentedView(_ recognizer: UIPanGestureRecognizer) {

    guard
      shouldRespond(to: recognizer),
      let containerView = containerView
    else {
      recognizer.setTranslation(.zero, in: recognizer.view)
      return
    }

    switch recognizer.state {
    case .began, .changed:

      /**
       Respond accordingly to pan gesture translation
       */
      respond(to: recognizer)

      /**
       If presentedView is translated above the longForm threshold, treat as transition
       */
      if currentPosition == anchoredPosition && extendsPanScrolling {
        presentable?.willTransition(to: .longForm)
      }

    default:

      /**
       Use velocity sensitivity value to restrict snapping
       */
      let velocity = recognizer.velocity(in: presentedView)

      if self.presentable?.orientation == .vertical {

        if isVelocityWithinSensitivityRange(velocity.y) {

          /**
           If velocity is within the sensitivity range,
           transition to a presentation state or dismiss entirely.

           This allows the user to dismiss directly from long form
           instead of going to the short form state first.
           */
          if velocity.y < 0 {
            transition(to: .longForm)
          } else if
            (nearest(to: currentPosition, inValues: [longFormPosition, containerView.bounds.height]) == longFormPosition
             && currentPosition < shortFormPosition) || presentable?.allowsDragToDismiss == false
              && presentable?.shouldDismissWhenLongForm == false {
            transition(to: .shortForm)

          } else {
            dismissFromGestureRecognizer = true
            presentedViewController.dismiss(animated: true)
          }

        } else {

          /**
           The `containerView.bounds.height` is used to determine
           how close the presented view is to the bottom of the screen
           */
          let position = nearest(to: currentPosition, inValues: [containerView.bounds.height, shortFormPosition, longFormPosition])

          if position == longFormPosition {
            transition(to: .longForm)

          } else if position == shortFormPosition || presentable?.allowsDragToDismiss == false {
            transition(to: .shortForm)

          } else {
            dismissFromGestureRecognizer = true
            presentedViewController.dismiss(animated: true)
          }

        }
        return
      }

      if isVelocityWithinSensitivityRange(velocity.x) {

        if velocity.x < 0 {
          transition(to: .longForm)
        } else if
          (nearest(to: currentPosition, inValues: [longFormPosition, containerView.bounds.width]) == longFormPosition
           && currentPosition < shortFormPosition) || presentable?.allowsDragToDismiss == false
            && presentable?.shouldDismissWhenLongForm == false {
          transition(to: .shortForm)

        } else {
          dismissFromGestureRecognizer = true
          presentedViewController.dismiss(animated: true)
        }

      } else {

        /**
         The `containerView.bounds.height` is used to determine
         how close the presented view is to the bottom of the screen
         */
        let position = nearest(to: currentPosition, inValues: [containerView.bounds.width, shortFormPosition, longFormPosition])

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
    /**
     If the presentedView is not anchored to long form, reduce the rate of movement
     above the threshold
     */
    if currentPosition < longFormPosition {
      displacement /= 2.0
    }
    adjust(to: currentPosition + displacement)
    panGestureRecognizer.setTranslation(.zero, in: presentedView)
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
      let scrollView: UIScrollView = presentable?.panScrollable,
      scrollView.contentOffset.y > -scrollView.contentInset.top
    else {
      return false
    }

    let loc = panGestureRecognizer.location(in: presentedView)
    return (scrollView.frame.contains(loc) || scrollView.isScrolling)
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
    // Apply pending layout first, so that it isn't animated
    containerView?.layoutIfNeeded()

    updateAnimationState(true)
    PanModalAnimator.animate(
      { [weak self] in
        self?.adjust(to: position)
      },
      config: presentable
    ) { [weak self] _ in
      // Also reset when interrupted, otherwise the pan gesture stays disabled
      self?.updateAnimationState(false)
    }
  }

  /**
   Sets the position of the presentedView & adjusts the backgroundView.
   */
  func adjust(to position: CGFloat) {
    panContainerView.positionConstraint?.constant = max(position, anchoredPosition)
    // Restore the length reduced by `handleScrollViewTopBounce`
    lengthConstraint?.constant = -anchoredPosition
    containerView?.layoutIfNeeded()

    guard currentPosition > shortFormPosition else {
      backgroundView.dimState = .max
      return
    }

    let displacementFromShortForm: CGFloat = currentPosition - shortFormPosition
    let length: CGFloat = presentable?.orientation == .horizontal
      ? presentedView.frame.width
      : presentedView.frame.height
    backgroundView.dimState = .percent(1.0 - (displacementFromShortForm / length))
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
    // If the scroll view hasn't changed, don't recreate the observer
    guard scrollView !== currentScrollView else { return }

    // Clean up existing observer and reference
    scrollObserver?.invalidate()
    scrollObserver = nil
    currentScrollView = scrollView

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

    setNeedsLayoutUpdate()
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
    scrollView.setContentOffset(
      CGPoint(x: 0, y: scrollViewYOffset - scrollView.contentInset.top),
      animated: false
    )
    scrollView.showsVerticalScrollIndicator = false
  }

  /**
   As the user scrolls, track & save the scroll view y offset.
   This helps halt scrolling when we want to hold the scroll view in place.
   */
  func trackScrolling(_ scrollView: UIScrollView) {
    scrollViewYOffset = max(scrollView.contentOffset.y, 0.0)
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

    // Determine if the gesture is in the correct direction based on orientation
    switch presentable.orientation {
    case .vertical:
      return abs(velocity.y) > abs(velocity.x) && translation.y != 0
    case .horizontal:
      return abs(velocity.x) > abs(velocity.y) && translation.x != 0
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

// MARK: - UIBezierPath

private extension PanModalPresentationController {
  /**
   Draws top rounded corners on a given view
   We have to set a custom path for corner rounding
   because we render the dragIndicator outside of view bounds
   */
  func addRoundedCorners(to view: UIView) {
    let radius = presentable?.cornerRadius ?? 0

    if radius == 0 {
      // In case removing the radius
      view.layer.cornerRadius = 0
      view.layer.masksToBounds = false
      return
    }

    view.layer.cornerRadius = radius
    view.layer.masksToBounds = true

    if #available(iOS 11.0, *) {
      let maskedCorners: CACornerMask = CACornerMask(
        rawValue: createMask(
          corners: self.presentable?.orientation == .vertical
          ? [.topLeft, .topRight]
          : [.topLeft, .bottomLeft]
        )
      )
      view.layer.maskedCorners = maskedCorners
      if #available(iOS 13.0, *) {
        view.layer.cornerCurve = .continuous
      }
    }
  }

  enum Corner: Int {
    case bottomRight = 0,
         topRight,
         bottomLeft,
         topLeft
  }

  @available(iOS 11.0, *)
  private func parseCorner(corner: Corner) -> CACornerMask.Element {
    let corners: [CACornerMask.Element] = [
      .layerMaxXMaxYCorner,
      .layerMaxXMinYCorner,
      .layerMinXMaxYCorner,
      .layerMinXMinYCorner
    ]
    return corners[corner.rawValue]
  }

  @available(iOS 11.0, *)
  private func createMask(corners: [Corner]) -> UInt {
    corners.reduce(0, { (lhs, rhs) -> UInt in lhs + parseCorner(corner: rhs).rawValue })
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
