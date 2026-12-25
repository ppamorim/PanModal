//
//  PanModalTests.swift
//  PanModalTests
//
//  Created by Tosin Afolabi on 2/26/19.
//  Copyright © 2019 PanModal. All rights reserved.
//  Copyright 2026 Corkscrews
//

import XCTest
@testable import PanModal

/**
 ⚠️ Run tests on iPhone 8 iOS (12.1) Sim
 */

class PanModalTests: XCTestCase {

  class MockViewController: UIViewController, PanModalPresentable {
    var panScrollable: UIScrollView? { return nil }
  }

  class AdjustedMockViewController: UITableViewController, PanModalPresentable {
    var panScrollable: UIScrollView? { return tableView }
    var shortForm: PanModalHeight { return .contentHeight(300) }
    var longForm: PanModalHeight { return .maxHeightWithTopInset(50) }
    // for testing purposes - to mimic safe area insets
    var topLayoutOffset: CGFloat { return 20 }
    var bottomLayoutOffset: CGFloat { return 44 }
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

  class ContainedPresentationController: PanModalPresentationController {
    let container = UIView(frame: CGRect(x: 0, y: 0, width: 375, height: 667))
    override var containerView: UIView? { return container }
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

  private var vc: AdjustedMockViewController!

  override func setUp() {
    super.setUp()
    vc = AdjustedMockViewController()
  }

  override func tearDown() {
    super.tearDown()
    vc = nil
  }

  func testPresentableDefaults() {

    let vc = MockViewController()

    XCTAssertEqual(vc.verticalOffset, 41.0)
    XCTAssertEqual(vc.shortForm, PanModalHeight.maxHeight)
    XCTAssertEqual(vc.longForm, PanModalHeight.maxHeight)
    XCTAssertEqual(vc.springDamping, 1.0)
    XCTAssertEqual(vc.panModalBackgroundColor, UIColor.black.withAlphaComponent(0.7))
    XCTAssertEqual(vc.dragIndicatorBackgroundColor, UIColor.lightGray)
    XCTAssertEqual(vc.scrollIndicatorInsets, .zero)
    XCTAssertEqual(vc.anchorModalToLongForm, true)
    XCTAssertEqual(vc.allowsExtendedPanScrolling, false)
    XCTAssertEqual(vc.allowsDragToDismiss, true)
    XCTAssertEqual(vc.allowsTapToDismiss, true)
    XCTAssertEqual(vc.isUserInteractionEnabled, true)
    XCTAssertEqual(vc.isHapticFeedbackEnabled, true)
    XCTAssertEqual(vc.shouldRoundTopCorners, false)
    XCTAssertEqual(vc.showDragIndicator, false)
    XCTAssertEqual(vc.shouldDismissWhenLongForm, false)
    XCTAssertEqual(vc.shouldRoundTopCorners, false)
    XCTAssertEqual(vc.cornerRadius, 8.0)
    XCTAssertEqual(vc.transitionDuration, PanModalAnimator.Constants.defaultTransitionDuration)
    XCTAssertEqual(vc.transitionAnimationOptions, [.curveEaseInOut, .allowUserInteraction, .beginFromCurrentState])
  }

  func testPresentableYValues() {

    XCTAssertEqual(vc.topLayoutOffset, 20)
    XCTAssertEqual(vc.bottomLayoutOffset, 44)

    XCTAssertEqual(vc.topMargin(from: .maxHeight), 0)
    XCTAssertEqual(vc.topMargin(from: .maxHeightWithTopInset(40)), 40)
    XCTAssertEqual(vc.topMargin(from: .contentHeight(200)), 447)
    XCTAssertEqual(vc.topMargin(from: .contentHeightIgnoringSafeArea(200)), 447)

    XCTAssertEqual(vc.shortFormPosition, 388)
    XCTAssertEqual(vc.longFormPosition, 91)
    XCTAssertEqual(vc.bottomYPos, vc.view.frame.height)

    XCTAssertEqual(vc.view.frame.height, UIScreen.main.bounds.size.height - 20)
  }

  func testPresentableXValues() {

    let vc = HorizontalViewController()
    let controller = ContainedPresentationController(presentedViewController: vc, presenting: nil)
    vc.panModalController = controller

    // container width (375) - horizontalOffset (10) - content width; no right inset on iPhone 8
    XCTAssertEqual(vc.trailingMargin(from: .contentHeight(200)), 165)
    XCTAssertEqual(vc.trailingMargin(from: .contentHeightIgnoringSafeArea(200)), 165)
    XCTAssertEqual(vc.trailingMargin(from: .intrinsicHeight), 245)
    XCTAssertEqual(vc.trailingMargin(from: .intrinsicHeightIgnoringSafeArea), 245)

    // the offset cancels out: the modal is exactly as wide as its content
    XCTAssertEqual(vc.longFormPosition, 255)
  }

  func testPresentedViewQueriedDuringViewDidLoadIsReused() {

    let vc = PresentedViewQueryingViewController()
    let controller = PanModalPresentationController(presentedViewController: vc, presenting: nil)
    vc.panModalController = controller

    let presentedView = controller.presentedView

    XCTAssertNotNil(vc.presentedViewDuringLoad)
    XCTAssertTrue(vc.presentedViewDuringLoad === presentedView)
    XCTAssertTrue(controller.presentedView === presentedView)
    XCTAssertTrue(vc.view.superview === presentedView)
  }

  func testContainerUsesBackgroundColorSetAfterItsCreation() {

    let vc = PresentedViewQueryingViewController()
    let controller = ContainedPresentationController(presentedViewController: vc, presenting: nil)
    vc.panModalController = controller

    controller.presentationTransitionWillBegin()

    XCTAssertTrue(vc.presentedViewDuringLoad === controller.presentedView)
    XCTAssertEqual(controller.presentedView.backgroundColor, .red)
  }

  func testLayoutUpdateMovesPresentedViewToNewPosition() {

    let vc = ResizableViewController()
    let controller = ContainedPresentationController(presentedViewController: vc, presenting: nil)

    controller.presentationTransitionWillBegin()
    XCTAssertEqual(controller.presentedView.frame.minY, 400, accuracy: 0.5)

    vc.topInset = 200
    controller.setNeedsLayoutUpdate()

    XCTAssertEqual(controller.presentedView.frame.minY, 200, accuracy: 0.5)
    XCTAssertEqual(controller.presentedView.frame.maxY, 667, accuracy: 0.5)
  }

  func testHorizontalModalIsAttachedToTheRightEdge() {

    let vc = HorizontalViewController()
    let controller = ContainedPresentationController(presentedViewController: vc, presenting: nil)
    vc.panModalController = controller

    controller.presentationTransitionWillBegin()

    XCTAssertEqual(controller.presentedView.frame.minX, 255, accuracy: 0.5)
    XCTAssertEqual(controller.presentedView.frame.maxX, 375, accuracy: 0.5)
    XCTAssertEqual(controller.presentedView.frame.midY, 333.5, accuracy: 0.5)
    XCTAssertEqual(controller.presentedView.frame.height, 667 - vc.verticalOffset, accuracy: 0.5)
    XCTAssertEqual(vc.view.frame, controller.presentedView.bounds)
  }

  func testWidthIsOnlyLimitedInRegularWidth() {

    let controller = SizeClassPresentationController(presentedViewController: vc, presenting: nil)
    XCTAssertNil(controller.maximumWidth)

    controller.horizontalSizeClass = .compact
    XCTAssertNil(controller.maximumWidth)

    controller.horizontalSizeClass = .regular
    XCTAssertEqual(controller.maximumWidth, 600)
  }

  func testLimitedWidthIsCentredAndFitsNarrowContainers() {

    let vc = ResizableViewController()
    let controller = LimitedWidthPresentationController(presentedViewController: vc, presenting: nil)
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

    let vc = AspectRatioViewController()
    let controller = LimitedWidthPresentationController(presentedViewController: vc, presenting: nil)
    vc.panModalController = controller
    controller.container.frame.size = CGSize(width: 1024, height: 768)

    // container height (768) - half of the limited width (300)
    XCTAssertEqual(vc.topMargin(from: .intrinsicHeightIgnoringSafeArea), 468, accuracy: 0.5)
  }
}
