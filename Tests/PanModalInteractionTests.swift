//
//  PanModalInteractionTests.swift
//  PanModalTests
//
//  Copyright 2026 Corkscrews
//

#if os(iOS)
import XCTest
@testable import PanModal

/**
 Drags, scrolls & transitions of a pan modal in a 375 x 667 container
 */
class PanModalInteractionTests: XCTestCase {
  typealias ContainedPresentationController = PanModalTests.ContainedPresentationController

  /// Short form at y 367, long form at y 100
  class SheetViewController: UIViewController, PanModalPresentable {
    var scrollView: UIScrollView?
    var orientation = PanModalOrientation.vertical
    var allowsDragToDismiss = true
    var shouldDismissWhenLongForm = false
    var shouldUseAppearanceTransitions = false
    var shouldRoundTopCorners = true
    var transitions: [PanModalPresentationController.PresentationState] = []
    var dismissCount = 0
    // weak, as the presentation controller retains its presentedViewController
    weak var panModalController: PanModalPresentationController?
    override var presentationController: UIPresentationController? { return panModalController }

    var panScrollable: UIScrollView? { return scrollView }
    var verticalOffset: CGFloat { return 0 }
    var horizontalOffset: CGFloat { return 0 }
    var shortForm: PanModalHeight { return .contentHeightIgnoringSafeArea(300) }
    var longForm: PanModalHeight { return .maxHeightWithTopInset(100) }
    var transitionDuration: Double { return 0.01 }

    func willTransition(to state: PanModalPresentationController.PresentationState) {
      transitions.append(state)
    }

    override func dismiss(animated flag: Bool, completion: (() -> Void)? = nil) {
      dismissCount += 1
    }
  }

  class RecreatedScrollViewController: SheetViewController {
    override var panScrollable: UIScrollView? { return UIScrollView() }
  }

  class MockPanGestureRecognizer: UIPanGestureRecognizer {
    var mockedState = UIGestureRecognizer.State.changed
    var mockedTranslation = CGPoint.zero
    var mockedVelocity = CGPoint.zero
    /// In the coordinates of the container view
    var mockedLocation = CGPoint.zero
    weak var container: UIView?

    override var state: UIGestureRecognizer.State {
      get { return mockedState }
      set { mockedState = newValue }
    }
    override func translation(in view: UIView?) -> CGPoint { return mockedTranslation }
    override func setTranslation(_ translation: CGPoint, in view: UIView?) { mockedTranslation = translation }
    override func velocity(in view: UIView?) -> CGPoint { return mockedVelocity }
    override func location(in view: UIView?) -> CGPoint {
      return container?.convert(mockedLocation, to: view) ?? mockedLocation
    }
  }

  class TransitionContext: NSObject, UIViewControllerContextTransitioning {
    var completions: [Bool] = []
    let containerView = UIView()
    let isAnimated = true
    let isInteractive = false
    let transitionWasCancelled = false
    let presentationStyle = UIModalPresentationStyle.custom
    let targetTransform = CGAffineTransform.identity

    func updateInteractiveTransition(_ percentComplete: CGFloat) {}
    func finishInteractiveTransition() {}
    func cancelInteractiveTransition() {}
    func pauseInteractiveTransition() {}
    func completeTransition(_ didComplete: Bool) { completions.append(didComplete) }
    func viewController(forKey key: UITransitionContextViewControllerKey) -> UIViewController? { return nil }
    func view(forKey key: UITransitionContextViewKey) -> UIView? { return nil }
    func initialFrame(for viewController: UIViewController) -> CGRect { return .zero }
    func finalFrame(for viewController: UIViewController) -> CGRect { return .zero }
  }

  private let sheet = SheetViewController()
  private var controller: ContainedPresentationController!

  override func tearDown() {
    controller = nil
    super.tearDown()
  }

  private func present(_ sheet: SheetViewController? = nil, from presenting: UIViewController = UIViewController()) {
    let sheet = sheet ?? self.sheet
    controller = ContainedPresentationController(presentedViewController: sheet, presenting: presenting)
    sheet.panModalController = controller
    controller.presentationTransitionWillBegin()

    // As PanModalPresentationAnimator does
    controller.container.panContainerView?.positionConstraint?.constant = sheet.shortFormPosition
    controller.container.layoutIfNeeded()
    XCTAssertEqual(position, 367)
  }

  private func makeScrollView(contentSize: CGSize) -> UIScrollView {
    let scrollView = UIScrollView(frame: CGRect(x: 0, y: 0, width: 375, height: 200))
    scrollView.contentSize = contentSize
    return scrollView
  }

  private func pan(_ state: UIGestureRecognizer.State, by translation: CGFloat = 0, velocity: CGFloat = 0) {
    let recognizer = MockPanGestureRecognizer()
    recognizer.mockedState = state
    recognizer.mockedTranslation.y = translation
    recognizer.mockedVelocity.y = velocity
    pan(recognizer)
  }

  private func pan(_ recognizer: UIPanGestureRecognizer) {
    controller.perform(NSSelectorFromString("didPanOnPresentedView:"), with: recognizer)
  }

  private var position: CGFloat { return controller.presentedView.frame.minY }

  // MARK: - Drag

  func testFlickFromLongFormStopsInShortForm() {
    present()
    pan(.changed, by: -267)
    XCTAssertEqual(position, 100)

    pan(.ended, velocity: 1000)

    XCTAssertEqual(sheet.transitions.last, .shortForm)
    XCTAssertEqual(sheet.dismissCount, 0)
  }

  func testFlickFromLongFormDismissesWhenEnabled() {
    sheet.shouldDismissWhenLongForm = true
    present()
    pan(.changed, by: -267)

    pan(.ended, velocity: 1000)

    XCTAssertEqual(sheet.dismissCount, 1)
  }

  func testFlickNeverDismissesWhenDragToDismissIsDisabled() {
    sheet.allowsDragToDismiss = false
    sheet.shouldDismissWhenLongForm = true
    present()

    pan(.ended, velocity: 1000)

    XCTAssertEqual(sheet.transitions, [.shortForm])
    XCTAssertEqual(sheet.dismissCount, 0)
  }

  func testLongFormTransitionIsNotifiedOncePerDrag() {
    sheet.scrollView = makeScrollView(contentSize: CGSize(width: 375, height: 2000))
    present()

    pan(.changed, by: -267)
    pan(.changed, by: -10)
    pan(.changed, by: -10)

    XCTAssertEqual(position, 100)
    XCTAssertEqual(sheet.transitions, [.longForm])
  }

  func testBackgroundFadesOutAsTheModalLeavesTheScreen() {
    present()
    let background = controller.container.subviews.first { $0 is DimmedView }

    pan(.changed, by: 150)
    XCTAssertEqual(background?.alpha ?? -1, 0.5, accuracy: 0.01)

    pan(.changed, by: 150)
    XCTAssertEqual(background?.alpha ?? -1, 0, accuracy: 0.01)
  }

  func testScrollViewIsHitTestedInItsOwnCoordinates() {
    let scrollView = makeScrollView(contentSize: CGSize(width: 375, height: 2000))
    let wrapper = UIView(frame: CGRect(x: 0, y: 300, width: 375, height: 200))
    wrapper.addSubview(scrollView)
    sheet.view.addSubview(wrapper)
    sheet.scrollView = scrollView
    present()
    pan(.changed, by: -267)
    scrollView.contentOffset.y = 50

    let recognizer = MockPanGestureRecognizer()
    recognizer.container = controller.container

    // Over the scroll view (y 400 to 600 in the container), which scrolls instead of the modal
    recognizer.mockedLocation = CGPoint(x: 10, y: 450)
    recognizer.mockedTranslation.y = 20
    pan(recognizer)
    XCTAssertEqual(position, 100)

    // Above it
    recognizer.mockedLocation = CGPoint(x: 10, y: 150)
    recognizer.mockedTranslation.y = 20
    pan(recognizer)
    XCTAssertEqual(position, 120)
  }

  func testGestureBeginsOnSlowAndDiagonalDrags() {
    present()
    let recognizer = MockPanGestureRecognizer()

    recognizer.mockedTranslation = CGPoint(x: 1, y: 5)
    XCTAssertTrue(controller.gestureRecognizerShouldBegin(recognizer))

    recognizer.mockedVelocity = CGPoint(x: 50, y: 50)
    XCTAssertTrue(controller.gestureRecognizerShouldBegin(recognizer))

    recognizer.mockedVelocity = CGPoint(x: 60, y: 50)
    XCTAssertFalse(controller.gestureRecognizerShouldBegin(recognizer))
  }

  // MARK: - Scroll view

  func testHaltedScrollViewKeepsItsHorizontalOffsetAndTopInset() {
    let scrollView = makeScrollView(contentSize: CGSize(width: 1000, height: 2000))
    scrollView.contentInset.top = 30
    sheet.scrollView = scrollView
    present()

    // In short form the modal is dragged instead of the content
    scrollView.contentOffset = CGPoint(x: 15, y: 40)
    XCTAssertEqual(scrollView.contentOffset, CGPoint(x: 15, y: -30))

    // In long form the content scrolls, and stays there once the modal moves away
    pan(.changed, by: -267)
    scrollView.contentOffset.y = 40
    XCTAssertEqual(scrollView.contentOffset.y, 40)
    pan(.changed, by: 50)
    scrollView.contentOffset.y = 60
    XCTAssertEqual(scrollView.contentOffset, CGPoint(x: 15, y: 40))
  }

  func testScrollViewIsStillObservedAfterPerformUpdates() {
    let scrollView = makeScrollView(contentSize: CGSize(width: 375, height: 2000))
    sheet.scrollView = scrollView
    present()

    controller.performUpdates {}
    scrollView.contentOffset.y = 40

    XCTAssertEqual(scrollView.contentOffset.y, 0)
  }

  func testBottomInsetIsAddedToTheOneOfTheScrollView() {
    let presenting = UIViewController()
    let presentingView = PanModalTests.SafeAreaView()
    presentingView.mockedInsets.bottom = 34
    presenting.view = presentingView
    let scrollView = makeScrollView(contentSize: CGSize(width: 375, height: 2000))
    scrollView.contentInset.bottom = 16
    sheet.scrollView = scrollView

    present(from: presenting)
    controller.setNeedsLayoutUpdate()
    XCTAssertEqual(scrollView.contentInset.bottom, 50)

    sheet.scrollView = nil
    controller.setNeedsLayoutUpdate()
    XCTAssertEqual(scrollView.contentInset.bottom, 16)
  }

  func testScrollViewRecreatedByEachAccessDoesNotRecurse() {
    present(RecreatedScrollViewController())
    controller.setNeedsLayoutUpdate()
  }

  func testExtendedPanScrollingChecksBothAxesInHorizontalOrientation() {
    sheet.scrollView = makeScrollView(contentSize: CGSize(width: 1000, height: 100))
    XCTAssertFalse(sheet.allowsExtendedPanScrolling)

    sheet.orientation = .horizontal
    XCTAssertTrue(sheet.allowsExtendedPanScrolling)

    sheet.scrollView = makeScrollView(contentSize: CGSize(width: 375, height: 1000))
    XCTAssertTrue(sheet.allowsExtendedPanScrolling)
  }

  // MARK: - Layout

  func testOrientationChangeUpdatesDragIndicatorAndCorners() throws {
    present()
    let indicator = try XCTUnwrap(controller.container.subviews.first { $0 is DragIndicatorView })
    XCTAssertEqual(indicator.frame.size, CGSize(width: 36, height: 5))
    XCTAssertEqual(indicator.frame.maxY, controller.presentedView.frame.minY - 8, accuracy: 0.5)

    sheet.orientation = .horizontal
    controller.setNeedsLayoutUpdate()

    XCTAssertEqual(indicator.frame.size, CGSize(width: 5, height: 36))
    XCTAssertEqual(indicator.frame.maxX, controller.presentedView.frame.minX - 8, accuracy: 0.5)
    XCTAssertEqual(controller.presentedView.layer.maskedCorners, [.layerMinXMinYCorner, .layerMinXMaxYCorner])

    sheet.shouldRoundTopCorners = false
    controller.setNeedsLayoutUpdate()

    XCTAssertEqual(controller.presentedView.layer.cornerRadius, 0)
    XCTAssertTrue(indicator.isHidden)
  }

  // MARK: - Transitions

  func testCancelledPresentationIsCleanedUp() {
    present()
    XCTAssertEqual(controller.container.gestureRecognizers?.count, 1)

    controller.presentationTransitionDidEnd(false)

    XCTAssertEqual(controller.container.subviews, [])
    XCTAssertEqual(controller.container.gestureRecognizers ?? [], [])
  }

  func testAnimatorCompletesTheTransitionWithoutViewControllers() {
    for style in [PanModalPresentationAnimator.TransitionStyle.presentation, .dismissal] {
      let context = TransitionContext()
      PanModalPresentationAnimator(transitionStyle: style).animateTransition(using: context)
      XCTAssertEqual(context.completions, [false])
    }
  }

}

/**
 Presentations by UIKit, that need the host app
 */
class PanModalPresentationTests: XCTestCase {
  class ParentViewController: UIViewController {
    var events: [String] = []
    override func viewWillAppear(_ animated: Bool) { events.append("willAppear") }
    override func viewDidAppear(_ animated: Bool) { events.append("didAppear") }
    override func viewWillDisappear(_ animated: Bool) { events.append("willDisappear") }
    override func viewDidDisappear(_ animated: Bool) { events.append("didDisappear") }
  }

  class ModalViewController: UIViewController, PanModalPresentable {
    var shouldUseAppearanceTransitions = false
    var panScrollable: UIScrollView? { return nil }
    var transitionDuration: Double { return 0.01 }
  }

  func testParentAppearanceIsBalanced() throws {
    // Not inside of the assertions, which would report a skip as a failure
    let events = try parentEvents(shouldUseAppearanceTransitions: false)
    XCTAssertEqual(events, ["willDisappear", "didDisappear", "willAppear", "didAppear"])

    let overContextEvents = try parentEvents(shouldUseAppearanceTransitions: true)
    XCTAssertEqual(overContextEvents, [])
  }

  private func parentEvents(shouldUseAppearanceTransitions: Bool) throws -> [String] {
    // UIApplication.shared traps without a host app, for example in the Swift package's test bundle
    let application = UIApplication.value(forKeyPath: #keyPath(UIApplication.shared)) as? UIApplication
    guard let scene = application?.connectedScenes.first as? UIWindowScene else {
      throw XCTSkip("Needs a host app")
    }
    let window = UIWindow(windowScene: scene)
    let parent = ParentViewController()
    window.rootViewController = parent
    window.makeKeyAndVisible()
    defer { window.isHidden = true }
    // Let the window finish its own appearance transition
    RunLoop.main.run(until: Date(timeIntervalSinceNow: 0.1))
    parent.events = []

    let modal = ModalViewController()
    modal.shouldUseAppearanceTransitions = shouldUseAppearanceTransitions
    let presented = expectation(description: "presented")
    parent.presentPanModal(modal) { presented.fulfill() }
    wait(for: [presented], timeout: 5)

    XCTAssertEqual(modal.topLayoutOffset, window.safeAreaInsets.top)
    XCTAssertEqual(modal.bottomLayoutOffset, window.safeAreaInsets.bottom)
    XCTAssertEqual(
      modal.view.convert(CGPoint.zero, to: nil).y, window.safeAreaInsets.top + 21, accuracy: 0.5
    )

    let dismissed = expectation(description: "dismissed")
    modal.dismiss(animated: true) { dismissed.fulfill() }
    wait(for: [dismissed], timeout: 5)
    return parent.events
  }

}
#endif
