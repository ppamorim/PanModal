//
//  PanModalTests.swift
//  PanModalTests
//
//  Created by Tosin Afolabi on 2/26/19.
//  Copyright © 2019 PanModal. All rights reserved.
//  Copyright 2026 Corkscrews
//

#if os(iOS)
import XCTest
@testable import PanModal

class PanModalTests: XCTestCase {

  class MockViewController: UIViewController, PanModalPresentable {
    var panScrollable: UIScrollView? { return nil }
    // weak, as the presentation controller retains its presentedViewController
    weak var panModalController: PanModalPresentationController?
    override var presentationController: UIPresentationController? { return panModalController }
  }

  class AdjustedMockViewController: UITableViewController, PanModalPresentable {
    var panScrollable: UIScrollView? { return tableView }
    var shortForm: PanModalHeight { return .contentHeight(300) }
    var longForm: PanModalHeight { return .maxHeightWithTopInset(50) }
    // weak, as the presentation controller retains its presentedViewController
    weak var panModalController: PanModalPresentationController?
    override var presentationController: UIPresentationController? { return panModalController }
  }

  class PresentedViewQueryingViewController: UIViewController, PanModalPresentable {
    var panScrollable: UIScrollView? { return nil }
    // weak, as the presentation controller retains its presentedViewController
    weak var panModalController: PanModalPresentationController?
    private(set) var presentedViewDuringLoad: UIView?

    override func viewDidLoad() {
      super.viewDidLoad()
      presentedViewDuringLoad = panModalController?.presentedView
      view.backgroundColor = .red
    }
  }

  class ResizableViewController: UIViewController, PanModalPresentable {
    var panScrollable: UIScrollView? { return nil }
    var verticalOffset: CGFloat { return 0 }
    var topInset: CGFloat = 400
    var longForm: PanModalHeight { return .maxHeightWithTopInset(topInset) }
  }

  class SafeAreaView: UIView {
    // for testing purposes - to mimic safe area insets
    var mockedInsets = UIEdgeInsets(top: 20, left: 0, bottom: 0, right: 0)
    override var safeAreaInsets: UIEdgeInsets { return mockedInsets }
  }

  class ContainedPresentationController: PanModalPresentationController {
    // Constraint changes are only laid out in a window
    private let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 1024, height: 1024))
    let container = SafeAreaView(frame: CGRect(x: 0, y: 0, width: 375, height: 667))
    override var containerView: UIView? {
      if container.window == nil {
        window.addSubview(container)
      }
      return container
    }
  }

  class LimitedWidthPresentationController: ContainedPresentationController {
    // for testing purposes - to mimic a regular width window
    override var maximumWidth: CGFloat? { return 600 }
  }

  class SizeClassPresentationController: PanModalPresentationController {
    var horizontalSizeClass = UIUserInterfaceSizeClass.unspecified
    override var traitCollection: UITraitCollection {
      return UITraitCollection(horizontalSizeClass: horizontalSizeClass)
    }
  }

  class AspectRatioViewController: UIViewController, PanModalPresentable {
    var panScrollable: UIScrollView? { return nil }
    var verticalOffset: CGFloat { return 0 }
    // weak, as the presentation controller retains its presentedViewController
    weak var panModalController: PanModalPresentationController?
    override var presentationController: UIPresentationController? { return panModalController }

    override func viewDidLoad() {
      super.viewDidLoad()
      let content = UIView()
      content.translatesAutoresizingMaskIntoConstraints = false
      view.addSubview(content)
      let height = content.heightAnchor.constraint(equalTo: content.widthAnchor, multiplier: 0.5)
      height.priority = .defaultHigh
      NSLayoutConstraint.activate([
        height,
        content.topAnchor.constraint(equalTo: view.topAnchor),
        content.bottomAnchor.constraint(equalTo: view.bottomAnchor),
        content.leadingAnchor.constraint(equalTo: view.leadingAnchor),
        content.trailingAnchor.constraint(equalTo: view.trailingAnchor)
      ])
    }
  }

  class HorizontalViewController: UIViewController, PanModalPresentable {
    var panScrollable: UIScrollView? { return nil }
    var orientation: PanModalOrientation { return .horizontal }
    var horizontalOffset: CGFloat { return 10 }
    var longForm: PanModalHeight { return .intrinsicHeightIgnoringSafeArea }
    // weak, as the presentation controller retains its presentedViewController
    weak var panModalController: PanModalPresentationController?
    override var presentationController: UIPresentationController? { return panModalController }

    override func viewDidLoad() {
      super.viewDidLoad()
      let content = UIView()
      content.translatesAutoresizingMaskIntoConstraints = false
      view.addSubview(content)
      let width = content.widthAnchor.constraint(equalToConstant: 120)
      width.priority = .defaultHigh
      NSLayoutConstraint.activate([
        width,
        content.topAnchor.constraint(equalTo: view.topAnchor),
        content.bottomAnchor.constraint(equalTo: view.bottomAnchor),
        content.leadingAnchor.constraint(equalTo: view.leadingAnchor),
        content.trailingAnchor.constraint(equalTo: view.trailingAnchor)
      ])
    }
  }

  private var viewController: AdjustedMockViewController!

  override func setUp() {
    super.setUp()
    viewController = AdjustedMockViewController()
  }

  override func tearDown() {
    super.tearDown()
    viewController = nil
  }

  func testPresentableDefaults() {

    let viewController = MockViewController()
    let controller = ContainedPresentationController(presentedViewController: viewController, presenting: nil)
    viewController.panModalController = controller

    XCTAssertEqual(viewController.verticalOffset, 41.0)
    XCTAssertEqual(viewController.shortForm, PanModalHeight.maxHeight)
    XCTAssertEqual(viewController.longForm, PanModalHeight.maxHeight)
    XCTAssertEqual(viewController.springDamping, 1.0)
    XCTAssertEqual(viewController.panModalBackgroundColor, UIColor.black.withAlphaComponent(0.7))
    XCTAssertEqual(viewController.dragIndicatorBackgroundColor, UIColor.lightGray)
    XCTAssertEqual(viewController.scrollIndicatorInsets, .zero)
    XCTAssertEqual(viewController.anchorModalToLongForm, true)
    XCTAssertEqual(viewController.allowsExtendedPanScrolling, false)
    XCTAssertEqual(viewController.allowsDragToDismiss, true)
    XCTAssertEqual(viewController.allowsTapToDismiss, true)
    XCTAssertEqual(viewController.isUserInteractionEnabled, true)
    XCTAssertEqual(viewController.isHapticFeedbackEnabled, true)
    XCTAssertEqual(viewController.shouldRoundTopCorners, false)
    XCTAssertEqual(viewController.showDragIndicator, false)
    XCTAssertEqual(viewController.shouldDismissWhenLongForm, false)
    XCTAssertEqual(viewController.cornerRadius, 8.0)
    XCTAssertEqual(viewController.transitionDuration, PanModalAnimator.Constants.defaultTransitionDuration)
    XCTAssertEqual(
      viewController.transitionAnimationOptions,
      [.curveEaseInOut, .allowUserInteraction, .beginFromCurrentState]
    )
  }

  func testPresentableYValues() {

    let controller = ContainedPresentationController(presentedViewController: viewController, presenting: nil)
    controller.container.mockedInsets.bottom = 44
    viewController.panModalController = controller

    XCTAssertEqual(viewController.topLayoutOffset, 20)
    XCTAssertEqual(viewController.bottomLayoutOffset, 44)

    XCTAssertEqual(viewController.topMargin(from: .maxHeight), 0)
    XCTAssertEqual(viewController.topMargin(from: .maxHeightWithTopInset(40)), 40)
    // container height (667) - verticalOffset (20 + 21) - content height, with & without the bottom inset
    XCTAssertEqual(viewController.topMargin(from: .contentHeight(200)), 382)
    XCTAssertEqual(viewController.topMargin(from: .contentHeightIgnoringSafeArea(200)), 426)

    // the offset cancels out: 667 - 300 - 44
    XCTAssertEqual(viewController.shortFormPosition, 323)
    XCTAssertEqual(viewController.longFormPosition, 91)
    XCTAssertEqual(viewController.bottomYPos, 626)
  }

  func testPresentableXValues() {

    let viewController = HorizontalViewController()
    let controller = ContainedPresentationController(presentedViewController: viewController, presenting: nil)
    viewController.panModalController = controller

    // container width (375) - horizontalOffset (10) - content width; no right inset
    XCTAssertEqual(viewController.trailingMargin(from: .contentHeight(200)), 165)
    XCTAssertEqual(viewController.trailingMargin(from: .contentHeightIgnoringSafeArea(200)), 165)
    XCTAssertEqual(viewController.trailingMargin(from: .intrinsicHeight), 245)
    XCTAssertEqual(viewController.trailingMargin(from: .intrinsicHeightIgnoringSafeArea), 245)

    // the offset cancels out: the modal is exactly as wide as its content
    XCTAssertEqual(viewController.longFormPosition, 255)
  }

  func testPresentedViewQueriedDuringViewDidLoadIsReused() {

    let viewController = PresentedViewQueryingViewController()
    let controller = PanModalPresentationController(presentedViewController: viewController, presenting: nil)
    viewController.panModalController = controller

    let presentedView = controller.presentedView

    XCTAssertNotNil(viewController.presentedViewDuringLoad)
    XCTAssertTrue(viewController.presentedViewDuringLoad === presentedView)
    XCTAssertTrue(controller.presentedView === presentedView)
    XCTAssertTrue(viewController.view.superview === presentedView)
  }

  func testContainerUsesBackgroundColorSetAfterItsCreation() {

    let viewController = PresentedViewQueryingViewController()
    let controller = ContainedPresentationController(presentedViewController: viewController, presenting: nil)
    viewController.panModalController = controller

    controller.presentationTransitionWillBegin()

    XCTAssertTrue(viewController.presentedViewDuringLoad === controller.presentedView)
    XCTAssertEqual(controller.presentedView.backgroundColor, .red)
  }

  func testLayoutUpdateMovesPresentedViewToNewPosition() {

    let viewController = ResizableViewController()
    let controller = ContainedPresentationController(presentedViewController: viewController, presenting: nil)

    controller.presentationTransitionWillBegin()
    XCTAssertEqual(controller.presentedView.frame.minY, 400, accuracy: 0.5)

    viewController.topInset = 200
    controller.setNeedsLayoutUpdate()

    XCTAssertEqual(controller.presentedView.frame.minY, 200, accuracy: 0.5)
    XCTAssertEqual(controller.presentedView.frame.maxY, 667, accuracy: 0.5)
  }

  func testHorizontalModalIsAttachedToTheRightEdge() {

    let viewController = HorizontalViewController()
    let controller = ContainedPresentationController(presentedViewController: viewController, presenting: nil)
    viewController.panModalController = controller

    controller.presentationTransitionWillBegin()

    XCTAssertEqual(controller.presentedView.frame.minX, 255, accuracy: 0.5)
    XCTAssertEqual(controller.presentedView.frame.maxX, 375, accuracy: 0.5)
    XCTAssertEqual(controller.presentedView.frame.midY, 333.5, accuracy: 0.5)
    XCTAssertEqual(controller.presentedView.frame.height, 667 - viewController.verticalOffset, accuracy: 0.5)
    XCTAssertEqual(viewController.view.frame, controller.presentedView.bounds)
  }

  func testWidthIsOnlyLimitedInRegularWidth() {

    let controller = SizeClassPresentationController(presentedViewController: viewController, presenting: nil)
    XCTAssertNil(controller.maximumWidth)

    controller.horizontalSizeClass = .compact
    XCTAssertNil(controller.maximumWidth)

    controller.horizontalSizeClass = .regular
    XCTAssertEqual(controller.maximumWidth, 600)
  }

  func testLimitedWidthIsCentredAndFitsNarrowContainers() {

    let viewController = ResizableViewController()
    let controller = LimitedWidthPresentationController(presentedViewController: viewController, presenting: nil)
    controller.container.frame.size = CGSize(width: 1024, height: 768)

    controller.presentationTransitionWillBegin()
    XCTAssertEqual(controller.presentedView.frame.minX, 212)
    XCTAssertEqual(controller.presentedView.frame.width, 600)

    controller.container.frame.size.width = 507
    controller.setNeedsLayoutUpdate()
    XCTAssertEqual(controller.presentedView.frame.minX, 0)
    XCTAssertEqual(controller.presentedView.frame.width, 507)
  }

  func testIntrinsicHeightIsMeasuredAtLimitedWidth() {

    let viewController = AspectRatioViewController()
    let controller = LimitedWidthPresentationController(presentedViewController: viewController, presenting: nil)
    viewController.panModalController = controller
    controller.container.frame.size = CGSize(width: 1024, height: 768)

    // container height (768) - half of the limited width (300)
    XCTAssertEqual(viewController.topMargin(from: .intrinsicHeightIgnoringSafeArea), 468, accuracy: 0.5)
  }
}
#endif
