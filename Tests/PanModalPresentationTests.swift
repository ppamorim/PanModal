//
//  PanModalPresentationTests.swift
//  PanModalTests
//
//  Copyright 2026 Corkscrews
//

#if os(iOS)
import XCTest
@testable import PanModal

/**
 Transitions of the animator, by UIKit when there is a host app
 */
class PanModalPresentationTests: XCTestCase {
  class ParentViewController: UIViewController {
    var events: [String] = []
    override func viewWillAppear(_ animated: Bool) {
      super.viewWillAppear(animated)
      events.append("willAppear")
    }
    override func viewDidAppear(_ animated: Bool) {
      super.viewDidAppear(animated)
      events.append("didAppear")
    }
    override func viewWillDisappear(_ animated: Bool) {
      super.viewWillDisappear(animated)
      events.append("willDisappear")
    }
    override func viewDidDisappear(_ animated: Bool) {
      super.viewDidDisappear(animated)
      events.append("didDisappear")
    }
  }

  class ModalViewController: UIViewController, PanModalPresentable {
    var shouldUseAppearanceTransitions = false
    var panScrollable: UIScrollView? { return nil }
    var transitionDuration: Double { return 0.01 }
  }

  class FullScreenNavigationController: UINavigationController, PanModalPresentable {
    var panScrollable: UIScrollView? { return nil }
    var verticalOffset: CGFloat { return 0 }
    var transitionDuration: Double { return 0.01 }
  }

  class ShortFormNavigationController: UINavigationController, PanModalPresentable {
    var shortForm: PanModalHeight { return .contentHeight(300) }
    var longForm: PanModalHeight { return .maxHeight }
    var panScrollable: UIScrollView? { return nil }
    var verticalOffset: CGFloat { return 0 }
    var transitionDuration: Double { return 0.01 }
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

  func testAnimatorCompletesTheTransitionWithoutViewControllers() {
    for style in [PanModalPresentationAnimator.TransitionStyle.presentation, .dismissal] {
      let context = TransitionContext()
      PanModalPresentationAnimator(transitionStyle: style).animateTransition(using: context)
      XCTAssertEqual(context.completions, [false])
    }
  }

  func testParentAppearanceIsBalanced() throws {
    // Not inside of the assertions, which would report a skip as a failure
    let events = try parentEvents(shouldUseAppearanceTransitions: false)
    XCTAssertEqual(events, ["willDisappear", "didDisappear", "willAppear", "didAppear"])

    let overContextEvents = try parentEvents(shouldUseAppearanceTransitions: true)
    XCTAssertEqual(overContextEvents, [])
  }

  func testNavigationBarIsBelowTheTopSafeArea() throws {
    let parent = UIViewController()
    let window = try makeWindow(rootViewController: parent)
    defer { window.isHidden = true }
    XCTAssertGreaterThan(window.safeAreaInsets.top, 0)

    // The first presentation can get an extra layout pass that hides the issue
    for _ in 1...3 {
      let modal = FullScreenNavigationController(rootViewController: UIViewController())
      let presented = expectation(description: "presented")
      parent.presentPanModal(modal) { presented.fulfill() }
      wait(for: [presented], timeout: 5)

      XCTAssertEqual(modal.view.safeAreaInsets.top, window.safeAreaInsets.top)
      XCTAssertEqual(modal.navigationBar.frame.minY, window.safeAreaInsets.top)

      let dismissed = expectation(description: "dismissed")
      modal.dismiss(animated: true) { dismissed.fulfill() }
      wait(for: [dismissed], timeout: 5)
    }
  }

  func testNavigationBarStaysBelowTheTopSafeAreaWhenTheModalMoves() throws {
    let parent = UIViewController()
    let window = try makeWindow(rootViewController: parent)
    defer { window.isHidden = true }
    let topInset = window.safeAreaInsets.top
    let modal = ShortFormNavigationController(rootViewController: UIViewController())
    let presented = expectation(description: "presented")
    parent.presentPanModal(modal) { presented.fulfill() }
    wait(for: [presented], timeout: 5)
    var position: CGFloat { return modal.view.convert(CGPoint.zero, to: nil).y }

    XCTAssertGreaterThan(position, topInset)
    XCTAssertEqual(modal.view.safeAreaInsets.top, 0)
    // Not always 0, as iOS 27 adds a margin above the bar
    XCTAssertLessThan(modal.navigationBar.frame.minY, topInset)

    modal.panModalTransition(to: .longForm)
    XCTAssertEqual(position, 0)
    XCTAssertEqual(modal.navigationBar.frame.minY, topInset)

    modal.panModalTransition(to: .shortForm)
    XCTAssertGreaterThan(position, topInset)
    XCTAssertEqual(modal.view.safeAreaInsets.top, 0)
    // Not always 0, as iOS 27 adds a margin above the bar
    XCTAssertLessThan(modal.navigationBar.frame.minY, topInset)

    // Before the drag ends
    let recognizer = PanModalInteractionTests.MockPanGestureRecognizer()
    recognizer.mockedTranslation.y = 10 - position
    modal.presentedVC?.perform(NSSelectorFromString("didPanOnPresentedView:"), with: recognizer)
    XCTAssertEqual(position, 10, accuracy: 0.5)
    XCTAssertEqual(modal.navigationBar.frame.minY, topInset - 10, accuracy: 0.5)
  }

  private func makeWindow(rootViewController: UIViewController) throws -> UIWindow {
    // UIApplication.shared traps without a host app, for example in the Swift package's test bundle
    let application = UIApplication.value(forKeyPath: #keyPath(UIApplication.shared)) as? UIApplication
    guard let scene = application?.connectedScenes.first as? UIWindowScene else {
      throw XCTSkip("Needs a host app")
    }
    let window = UIWindow(windowScene: scene)
    window.rootViewController = rootViewController
    window.makeKeyAndVisible()
    // Let the window finish its own appearance transition
    RunLoop.main.run(until: Date(timeIntervalSinceNow: 0.1))
    return window
  }

  private func parentEvents(shouldUseAppearanceTransitions: Bool) throws -> [String] {
    let parent = ParentViewController()
    let window = try makeWindow(rootViewController: parent)
    defer { window.isHidden = true }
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
