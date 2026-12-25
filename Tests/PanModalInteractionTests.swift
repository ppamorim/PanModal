//
//  PanModalInteractionTests.swift
//  PanModalTests
//
//  Copyright 2026 Corkscrews
//

// The interaction tests share their mocks & helpers
// swiftlint:disable file_length

#if os(iOS)
import XCTest
@testable import PanModal

/**
 Drags, scrolls & transitions of a pan modal in a 375 x 667 container
 */
class PanModalInteractionTests: XCTestCase { // swiftlint:disable:this type_body_length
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
    var allowsTransitions = true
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

    func shouldTransition(to state: PanModalPresentationController.PresentationState) -> Bool {
      return allowsTransitions
    }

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

  func testDragPastLongFormIsIncreasinglyResisted() {
    present()
    pan(.changed, by: -267)

    pan(.changed, by: -50)
    let firstStep = 100 - position
    pan(.changed, by: -50)
    let secondStep = 100 - firstStep - position

    XCTAssertGreaterThan(firstStep, 0)
    XCTAssertLessThan(firstStep, 50)
    XCTAssertGreaterThan(secondStep, 0)
    XCTAssertLessThan(secondStep, firstStep)
    // No gap below the modal
    XCTAssertEqual(controller.presentedView.frame.maxY, 667, accuracy: 0.5)

    // Even the longest drag stays within the limit
    pan(.changed, by: -10_000)
    XCTAssertGreaterThanOrEqual(position, 40)

    // The modal is back once the finger is
    pan(.changed, by: 10_100)
    XCTAssertEqual(position, 100, accuracy: 0.5)
  }

  func testOverscrollSettlesInLongForm() {
    present()
    pan(.changed, by: -367)
    XCTAssertLessThan(position, 100)

    pan(.ended)

    XCTAssertEqual(sheet.transitions, [.longForm])
    XCTAssertEqual(position, 100)
    XCTAssertEqual(controller.presentedView.frame.maxY, 667)
  }

  func testOverscrollSettlesWhenTheTransitionIsRefused() {
    sheet.allowsTransitions = false
    present()
    pan(.changed, by: -367)
    XCTAssertLessThan(position, 100)

    pan(.ended)

    XCTAssertEqual(sheet.transitions, [])
    XCTAssertEqual(position, 100)
  }

  func testHeaderAboveScrolledContentCanOverscroll() {
    let scrollView = makeScrollView(contentSize: CGSize(width: 375, height: 2000))
    sheet.scrollView = scrollView
    present()
    pan(.changed, by: -267)
    scrollView.contentOffset.y = 50

    let recognizer = MockPanGestureRecognizer()
    recognizer.mockedLocation = CGPoint(x: 10, y: -20)
    recognizer.mockedTranslation.y = -50
    pan(recognizer)
    XCTAssertLessThan(position, 100)

    // Settles even when the drag ends over the content
    recognizer.mockedLocation = CGPoint(x: 10, y: 60)
    recognizer.mockedState = .ended
    pan(recognizer)
    XCTAssertEqual(position, 100)
    XCTAssertEqual(scrollView.contentOffset.y, 50)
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

  func testReloadingAHaltedTableDoesNotRecurse() {
    class SelfSizingCell: UITableViewCell {
      override func systemLayoutSizeFitting(
        _ targetSize: CGSize,
        withHorizontalFittingPriority horizontalFittingPriority: UILayoutPriority,
        verticalFittingPriority: UILayoutPriority
      ) -> CGSize {
        return CGSize(width: targetSize.width, height: 63)
      }
    }
    class DataSource: NSObject, UITableViewDataSource {
      var rows = 50
      func tableView(_ tableView: UITableView, numberOfRowsInSection section: Int) -> Int { return rows }
      func tableView(_ tableView: UITableView, cellForRowAt indexPath: IndexPath) -> UITableViewCell {
        return SelfSizingCell()
      }
    }

    // Fewer rows move the table to its new end, self-sizing ones also move it while they are measured
    for (rows, estimatedRowHeight) in [(0, 0), (10, 0), (10, 44), (80, 44)] {
      let dataSource = DataSource()
      let table = UITableView(frame: CGRect(x: 0, y: 0, width: 375, height: 200))
      table.dataSource = dataSource
      table.rowHeight = estimatedRowHeight == 0 ? 44 : UITableView.automaticDimension
      table.estimatedRowHeight = CGFloat(estimatedRowHeight)
      table.contentInset.top = 20
      let sheet = SheetViewController()
      sheet.scrollView = table
      sheet.view.addSubview(table)
      present(sheet)
      // Tables only correct their offset in a window
      let window = UIWindow(frame: controller.container.frame)
      window.addSubview(controller.container)
      window.isHidden = false
      table.layoutIfNeeded()
      pan(.changed, by: -267)
      table.contentOffset.y = 1900
      table.layoutIfNeeded()
      pan(.changed, by: 50)

      dataSource.rows = rows
      table.reloadData()
      table.layoutIfNeeded()

      XCTAssertGreaterThanOrEqual(table.contentOffset.y, -20)
      XCTAssertLessThanOrEqual(table.contentOffset.y, max(table.contentSize.height - 200, -20) + 0.5)
    }
  }

  func testContentAddedAfterThePresentationScrollsInLongForm() {
    let scrollView = makeScrollView(contentSize: CGSize(width: 375, height: 100))
    sheet.scrollView = scrollView
    present()
    scrollView.contentSize.height = 2000

    pan(.began)
    // In short form the modal is still dragged instead of the content
    scrollView.contentOffset.y = 40
    XCTAssertEqual(scrollView.contentOffset.y, 0)

    pan(.changed, by: -267)
    scrollView.contentOffset.y = 40
    XCTAssertEqual(position, 100)
    XCTAssertEqual(scrollView.contentOffset.y, 40)
  }

  func testContentSizeChangesInLongFormUpdateScrollingWithoutPanGesture() {
    let scrollView = makeScrollView(contentSize: CGSize(width: 375, height: 100))
    sheet.scrollView = scrollView
    present()
    pan(.changed, by: -267)
    XCTAssertEqual(position, 100)

    // Growing content enables scrolling immediately without a pan gesture beginning
    scrollView.contentSize.height = 2000
    scrollView.contentOffset.y = 40
    XCTAssertEqual(scrollView.contentOffset.y, 40)

    // Shrinking content back disables extended pan scrolling so dragging overscrolls again
    scrollView.contentOffset.y = 0
    scrollView.contentSize.height = 100
    pan(.changed, by: -50)
    XCTAssertLessThan(position, 100)
  }

  func testNewScrollViewIsNotMovedToTheOffsetOfThePreviousOne() {
    let scrollView = makeScrollView(contentSize: CGSize(width: 375, height: 2000))
    sheet.scrollView = scrollView
    present()
    pan(.changed, by: -267)
    scrollView.contentOffset.y = 40

    let newScrollView = makeScrollView(contentSize: CGSize(width: 375, height: 2000))
    sheet.scrollView = newScrollView
    controller.setNeedsLayoutUpdate()
    pan(.changed, by: 50)
    newScrollView.contentOffset.y = 10

    XCTAssertEqual(newScrollView.contentOffset.y, 0)

    // One that is already scrolled stays there
    let scrolledView = makeScrollView(contentSize: CGSize(width: 375, height: 2000))
    scrolledView.contentOffset.y = 80
    sheet.scrollView = scrolledView
    controller.setNeedsLayoutUpdate()
    pan(.changed, by: 50)
    scrolledView.contentOffset.y = 90

    XCTAssertEqual(scrolledView.contentOffset.y, 80)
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

}
#endif
