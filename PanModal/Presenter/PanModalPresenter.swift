//
//  PanModalPresenter.swift
//  PanModal
//
//  Copyright © 2019 Tiny Speck, Inc. All rights reserved.
//

#if os(iOS)
import UIKit

/**
 A protocol for objects that will present a view controller as a PanModal

 - Usage:
 ```
 viewController.presentPanModal(viewControllerToPresent)
 ```
 */
protocol PanModalPresenter: AnyObject {

  // The analyzer does not see the uses through the UIViewController conformance

  /**
   A flag that returns true if the current presented view controller
   is using the PanModalPresentationDelegate
   */
  var isPanModalPresented: Bool { get } // swiftlint:disable:this unused_declaration

  /**
   Presents a view controller that conforms to the PanModalPresentable protocol
   */
  func presentPanModal( // swiftlint:disable:this unused_declaration
    _ viewControllerToPresent: PanModalPresentable.LayoutType,
    sourceView: UIView?,
    sourceRect: CGRect,
    completion: (() -> Void)?
  )

}
#endif
