# Changelog

Changes made in this fork, newest version first. The fork is based on [slackhq/PanModal@b2f5bd7](https://github.com/slackhq/PanModal/commit/b2f5bd7), which is 1.2.7 plus one commit. Changes from the original repository aren't listed.

## 1.3.0 (2026-12-25)

### Breaking

- Requires iOS 15, up from iOS 10, and Swift tools 5.5 when used with Swift Package Manager. ([#19])
- `DimmedView` and its `DimState` are no longer public, and `PanModalPresentationDelegate.default` can't be replaced. ([#23])

### Added

- Mac Catalyst 15 is declared as a supported platform. It compiles, but hasn't been tested on a Mac. ([#19])
- Dragging a fully expanded modal further now stretches it with increasing resistance, and it springs back on release. This can't be turned off. ([#24])

### Changed

- **Modal sizes:** vertical modals that use `.contentHeight` or `.intrinsicHeight` add the bottom safe area again, instead of the top one as in 1.2.8.4. This includes the default long form of modals with a `panScrollable`. For example, they are 25 pt shorter on a Dynamic Island iPhone in portrait, unless they already have the maximum height. ([#18])
- **Width:** vertical modals are at most 600 pt wide, and centred, where the horizontal size class is regular. That is most iPad windows, and Plus and Max iPhones in landscape. ([#20], [#22])
- **Scroll view insets:** the bottom safe area is added to the `contentInset.bottom` of `panScrollable`, instead of replacing it. If your inset already includes the safe area, remove it from there. ([#23])
- `shouldUseAppearanceTransitions == true` now also leaves the parent's appearance methods alone during the dismissal. ([#23])
- `willTransition(to: .longForm)` is called once when a drag reaches the long form, instead of on every drag event. ([#23])
- The modal is laid out with constraints instead of frames. `panModalSetNeedsLayoutUpdate()` now lays out the whole container view. ([#20])

### Fixed

Presentation and layout:

- Modals that could open blank, end up off-screen or stop responding to drags. ([#18])
- Rotating the device or resizing the window keeps the modal in its current form. ([#18])
- An interrupted animation no longer reports the presentation or dismissal as cancelled. ([#18])
- A navigation bar no longer ends up behind the status bar or the Dynamic Island when a modal expands from short form to the top of the screen. ([#26])
- On iOS 27, a navigation bar no longer ends up behind the status bar or the Dynamic Island when a modal opens at the top of the screen. ([#28])
- Horizontal modals use `horizontalOffset` for their position, the right safe area for their size, and the width of their content for the intrinsic heights. ([#18])
- Intrinsic heights are measured at the real width of the modal. ([#20], [#23])
- The drag indicator and the rounded corners follow changes to `orientation`, `cornerRadius`, `shouldRoundTopCorners` and `showDragIndicator`. ([#23])
- Safe areas are read from the modal's own window, which matters with several windows open. ([#19], [#23])
- Crash when a presentation controller was deallocated before its pan gesture had been created. ([#23])

Dragging and dismissal:

- `shouldDismissWhenLongForm` works when flicking down from long form, and `allowsDragToDismiss == false` always prevents the dismissal. ([#23])
- Slow and exactly diagonal drags can move the modal. ([#23])
- The background fades out in step with the distance left to the edge of the screen. ([#23])
- `fromGestureRecognizer` is no longer still `true` in a later dismissal from code. ([#23])

Scroll views:

- Content that grows after the presentation, for example once it has loaded, can be scrolled in long form without overriding `allowsExtendedPanScrolling`. ([#27])
- Crash when a table was reloaded while the modal held it in place, for example with fewer rows. ([#29])
- Touches on a list that was scrolled away from the top could neither scroll it nor drag the modal in short form. ([#18])
- Scroll views nested inside other views are detected at their real position. ([#23])
- Holding the scroll view in place keeps its horizontal offset. ([#23])
- A new `panScrollable` no longer jumps to the offset of the previous one. ([#23])
- The modal keeps following the scroll view after `panModalPerformUpdates(_:)`. ([#23])

## 1.2.8.4 (2025-06-03)

### Added

- `PanModalHeight.intrinsicHeightIgnoringSafeArea`. ([#14])

### Changed

- `.contentHeight` and `.intrinsicHeight` add the top safe area instead of the bottom one in vertical modals. This is reverted in 1.3.0. ([#14])
- The default `springDamping` is 1.0 instead of 0.8, so modals no longer bounce when they settle. ([#16])
- The default `horizontalOffset` of vertical modals is 0, so they fill the width of the screen instead of leaving a margin on both sides. ([#16])
- The modal can't be dragged while it is snapping to a form. ([#16])

### Fixed

- The drag indicator follows the modal while it is presented, dragged and dismissed. ([#16])
- The container behind the modal uses the modal's background colour instead of red. ([#16])

## 1.2.8.3 (2025-04-24)

### Fixed

- Compilation with Xcode 16. ([#13])

## 1.2.8.2 (2024-09-25)

### Fixed

- The source view controller is used as the presenting one when UIKit doesn't provide it. ([#12])

## 1.2.8.1 (2024-09-25)

No change in behaviour. This was a first attempt at the fix in 1.2.8.2. ([#11])

## 1.2.8 (2024-09-25)

First version of this fork.

### Breaking

- Renamed in `PanModalPresentable` ([#8]):

  | Before | Now |
  | --- | --- |
  | `topOffset` | `verticalOffset` |
  | `shortFormHeight` | `shortForm` |
  | `longFormHeight` | `longForm` |

- `panModalWillDismiss()` and `panModalDidDismiss()` are now `panModalWillDismiss(fromGestureRecognizer:)` and `panModalDidDismiss(fromGestureRecognizer:)`. They tell whether the user dismissed the modal by dragging it. The old methods still compile, but are no longer called. ([#7])
- On iPad, modals are presented as sheets instead of popovers, and `sourceView` and `sourceRect` are ignored. ([#8])

### Added

- Horizontal modals, which slide in from the right: set `orientation` to `.horizontal`, and `horizontalOffset` for the space next to them. ([#8])
- `shouldDismissWhenLongForm`, to dismiss from long form without stopping in short form. ([#5])
- `shouldUseAppearanceTransitions`, to present over the current context without calling the parent's appearance methods. ([#6])

### Changed

- Rounded corners use the layer's corner radius instead of a mask, which avoids offscreen rendering. The drag indicator is now outside of the modal's container. ([#1])

### Fixed

- Scroll views with a top `contentInset`. ([#2])
- Modals presented with an empty size on iOS 17. ([#10])
- Layout after rotating the device. ([#8])

[#1]: https://github.com/ppamorim/PanModal/pull/1
[#2]: https://github.com/ppamorim/PanModal/pull/2
[#5]: https://github.com/ppamorim/PanModal/pull/5
[#6]: https://github.com/ppamorim/PanModal/pull/6
[#7]: https://github.com/ppamorim/PanModal/pull/7
[#8]: https://github.com/ppamorim/PanModal/pull/8
[#10]: https://github.com/ppamorim/PanModal/pull/10
[#11]: https://github.com/ppamorim/PanModal/pull/11
[#12]: https://github.com/ppamorim/PanModal/pull/12
[#13]: https://github.com/ppamorim/PanModal/pull/13
[#14]: https://github.com/ppamorim/PanModal/pull/14
[#16]: https://github.com/ppamorim/PanModal/pull/16
[#18]: https://github.com/ppamorim/PanModal/pull/18
[#19]: https://github.com/ppamorim/PanModal/pull/19
[#20]: https://github.com/ppamorim/PanModal/pull/20
[#22]: https://github.com/ppamorim/PanModal/pull/22
[#23]: https://github.com/ppamorim/PanModal/pull/23
[#24]: https://github.com/ppamorim/PanModal/pull/24
[#26]: https://github.com/ppamorim/PanModal/pull/26
[#27]: https://github.com/ppamorim/PanModal/pull/27
[#28]: https://github.com/ppamorim/PanModal/pull/28
[#29]: https://github.com/ppamorim/PanModal/pull/29
