//
//  PanModalPresentable+LayoutHelpers.swift
//  PanModal
//
//  Copyright © 2018 Tiny Speck, Inc. All rights reserved.
//  Copyright 2026 Corkscrews
//

#if os(iOS)
import UIKit

/**
 ⚠️ [Internal Only] ⚠️
 Helper extensions that handle layout in the PanModalPresentationController
 */
extension PanModalPresentable where Self: UIViewController {

  /**
   Cast the presentation controller to PanModalPresentationController
   so we can access PanModalPresentationController properties and methods
   */
  var presentedVC: PanModalPresentationController? {
    presentationController as? PanModalPresentationController
  }

  /**
   Safe area inset from the left, the edge that horizontal modals are dragged from.
   */
  var leadingLayoutOffset: CGFloat {
    containerSafeAreaInsets.left
  }

  /**
   Length of the top layout guide of the presenting view controller.
   Gives us the safe area inset from the top.
   */
  var topLayoutOffset: CGFloat {
    containerSafeAreaInsets.top
  }

  /**
   Length of the bottom layout guide of the presenting view controller.
   Gives us the safe area inset from the bottom.
   */
  var bottomLayoutOffset: CGFloat {
    containerSafeAreaInsets.bottom
  }

  /**
   Safe area inset from the right, the edge that horizontal modals are attached to.
   */
  var trailingLayoutOffset: CGFloat {
    containerSafeAreaInsets.right
  }

  /**
   Returns the short form Y position

   - Note: If voiceover is on, the `longFormYPos` is returned.
   We do not support short form when voiceover is on as it would make it difficult for user to navigate.
   */
  var shortFormPosition: CGFloat {
    guard !UIAccessibility.isVoiceOverRunning else {
      return longFormPosition
    }
    if self.orientation == .vertical {
      let shortFormPosition = topMargin(from: shortForm) + verticalOffset
      // shortForm shouldn't exceed longForm
      return max(shortFormPosition, longFormPosition)
    }
    let shortFormPosition = trailingMargin(from: shortForm) + horizontalOffset
    // shortForm shouldn't exceed longForm
    return max(shortFormPosition, longFormPosition)
  }

  /**
   Returns the long form Y position

   - Note: We cap this value to the max possible height
   to ensure content is not rendered outside of the view bounds
   */
  var longFormPosition: CGFloat {
    if self.orientation == .vertical {
      return max(topMargin(from: longForm), topMargin(from: .maxHeight)) + verticalOffset
    }
    return max(trailingMargin(from: longForm), trailingMargin(from: .maxHeight)) + horizontalOffset
  }

  /**
   Use the container view for relative positioning as this view's frame
   is adjusted in PanModalPresentationController
   */
  var bottomYPos: CGFloat {
    containerBounds.height - verticalOffset
  }

  /**
   Use the container view for relative positioning as this view's frame
   is adjusted in PanModalPresentationController
   */
  var bottomXPos: CGFloat {
    containerBounds.width - horizontalOffset
  }

  /**
   Converts a given pan modal height value into a y position value
   calculated from top of view
   */
  func topMargin(from: PanModalHeight) -> CGFloat {
    switch from {
    case .maxHeight:
      return 0.0
    case .maxHeightWithTopInset(let inset):
      return inset
    case .contentHeight(let height):
      return bottomYPos - (height + bottomLayoutOffset)
    case .contentHeightIgnoringSafeArea(let height):
      return bottomYPos - height
    case .intrinsicHeight:
      return bottomYPos - (intrinsicHeight + bottomLayoutOffset)
    case .intrinsicHeightIgnoringSafeArea:
      return bottomYPos - intrinsicHeight
    }
  }

  /**
   Converts a given pan modal height value into an x position value
   calculated from the left of the view
   */
  func trailingMargin(from: PanModalHeight) -> CGFloat {
    switch from {
    case .maxHeight:
      return 0.0
    case .maxHeightWithTopInset(let inset):
      return inset
    case .contentHeight(let width):
      return bottomXPos - (width + trailingLayoutOffset)
    case .contentHeightIgnoringSafeArea(let width):
      return bottomXPos - width
    case .intrinsicHeight:
      return bottomXPos - (intrinsicWidth + trailingLayoutOffset)
    case .intrinsicHeightIgnoringSafeArea:
      return bottomXPos - intrinsicWidth
    }
  }

  /**
   Height that fits the content at the width of the pan modal
   */
  private var intrinsicHeight: CGFloat {
    view.layoutIfNeeded()
    // Required, as wide content would otherwise be measured wider than the pan modal
    return view.systemLayoutSizeFitting(
      CGSize(
        width: max(min(containerBounds.width - horizontalOffset, presentedVC?.maximumWidth ?? .infinity), 0),
        height: UIView.layoutFittingCompressedSize.height
      ),
      withHorizontalFittingPriority: .required,
      verticalFittingPriority: .fittingSizeLevel
    ).height
  }

  /**
   Width that fits the content at the height of the pan modal
   */
  private var intrinsicWidth: CGFloat {
    view.layoutIfNeeded()
    return view.systemLayoutSizeFitting(
      CGSize(
        width: UIView.layoutFittingCompressedSize.width,
        height: max(containerBounds.height - verticalOffset, 0)
      ),
      withHorizontalFittingPriority: .fittingSizeLevel,
      verticalFittingPriority: .required
    ).width
  }

  private var containerBounds: CGRect {
    (presentedVC?.containerView ?? view).bounds
  }

  /**
   Safe area of the container view, or of the key window before the presentation
   */
  private var containerSafeAreaInsets: UIEdgeInsets {
    if let container = presentedVC?.containerView, container.window != nil {
      return container.safeAreaInsets
    }
    // UIApplication.shared is unavailable in app extensions
    guard let application = UIApplication.value(forKeyPath: #keyPath(UIApplication.shared)) as? UIApplication else {
      return .zero
    }
    let window = application.connectedScenes
      .compactMap { $0 as? UIWindowScene }
      .flatMap { $0.windows }
      .first { $0.isKeyWindow }
    return window?.rootViewController?.view.safeAreaInsets ?? .zero
  }

}
#endif
