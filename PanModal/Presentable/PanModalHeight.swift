//
//  PanModalHeight.swift
//  PanModal
//
//  Copyright © 2019 Tiny Speck, Inc. All rights reserved.
//  Copyright 2026 Corkscrews
//

#if os(iOS)
import CoreFoundation

/**
 An enum that defines the possible states of the height of a pan modal container view
 for a given presentation state (shortForm, longForm)
 */
public enum PanModalHeight: Equatable {

  /**
   Sets the height to be the maximum height (+ topOffset)
   */
  case maxHeight

  /**
   Sets the height to be the max height with a specified top inset.
   - Note: A value of 0 is equivalent to .maxHeight
   */
  case maxHeightWithTopInset(CGFloat)

  /**
   Sets the height to be the specified content height
   - Note: The bottom safe area inset is added to it (the right one in horizontal orientation)
   */
  case contentHeight(CGFloat)

  /**
   Sets the height to be the specified content height
   & also ignores the bottomSafeAreaInset
   */
  case contentHeightIgnoringSafeArea(CGFloat)

  /**
   Sets the height to be the intrinsic content height
   - Note: The bottom safe area inset is added to it (the right one in horizontal orientation),
   so pin the content to the view's edge & not to its safeAreaLayoutGuide, or the inset can count twice
   */
  case intrinsicHeight

  /**
   Sets the height to be the intrinsic content height
   & also ignores the bottomSafeAreaInset
   */
  case intrinsicHeightIgnoringSafeArea
}
#endif
