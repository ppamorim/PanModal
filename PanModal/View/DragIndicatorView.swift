//
//  DragIndicatorView.swift
//  PanModal
//
//  Copyright © 2025 Pedro Paulo de Amorim, Inc. All rights reserved.
//

#if os(iOS)
import UIKit

/**
 The handle shown next to the edge of the presented view, to hint that it can be dragged
 */
class DragIndicatorView: UIView {

  override init(frame: CGRect) {
    super.init(frame: frame)
    self.layer.cornerCurve = .continuous
  }

  @available(*, unavailable)
  required init?(coder aDecoder: NSCoder) {
    fatalError("init(coder:) has not been implemented")
  }

}

#endif
