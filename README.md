This fork contains some improvements of the original library, including:

```
- Horizontal modals that slide in from the right. Set `orientation` to `.horizontal`.
- It can close from the max height state now. Use the flag `shouldDismissWhenLongForm`.
- It can detect if the view was either closed by the user or by the `dismiss(_)` function. Use the functions `panModalWillDismiss(fromGestureRecognizer: Bool)` and `panModalDidDismiss(fromGestureRecognizer: Bool)`.
- It can draw over the current context. Use the flag `shouldUseAppearanceTransitions`.
- On iPad, modals are sheets instead of popovers, at most 600 pt wide.
- Rotating the device or resizing the window keeps the modal in its current form.
- Dragging a fully expanded modal further stretches it, and it springs back on release.
- Fixed the bug where `contentInset` was not supported.
- Content that loads after the presentation can be scrolled, and reloading a table no longer crashes.
- Navigation bars no longer end up behind the status bar or the Dynamic Island.
```

It requires iOS 15, and some names differ from the original library: `topOffset` is now `verticalOffset`, `shortFormHeight` is `shortForm`, and `longFormHeight` is `longForm`. See the [changelog](CHANGELOG.md) for all changes.

### PanModal is an elegant and highly customizable presentation API for constructing bottom sheet modals on iOS.

<p align="center">
    <img src="Screenshots/panModal.gif" width="30%" height="30%" alt="Screenshot Preview" />
</p>

<p align="center">
    <img src="https://img.shields.io/badge/Platform-iOS_15+-green.svg" alt="Platform: iOS 15.0+" />
    <a href="https://developer.apple.com/swift" target="_blank"><img src="https://img.shields.io/badge/Language-Swift_5-blueviolet.svg" alt="Language: Swift 5" /></a>
    <a href="#installation"><img src="https://img.shields.io/badge/CocoaPods-compatible-red.svg" alt="CocoaPods compatible" /></a>
    <a href="https://github.com/Carthage/Carthage" target="_blank"><img src="https://img.shields.io/badge/Carthage-compatible-blue.svg" alt="Carthage compatible" /></a>
    <img src="https://img.shields.io/badge/License-MIT-green.svg" alt="License: MIT" />
</p>

<p align="center">
    <a href="#features">Features</a>
  • <a href="#compatibility">Compatibility</a>
  • <a href="#installation">Installation</a>
  • <a href="#usage">Usage</a>
  • <a href="#documentation">Documentation</a>
  • <a href="#contributing">Contributing</a>
  • <a href="#authors">Authors</a>
  • <a href="#license">License</a>
</p>

<p align="center">
Read Slack's <a href="https://slack.engineering/panmodal-better-support-for-thumb-accessibility-on-slack-mobile/" target="_blank">blog post</a> on how they are getting more :thumbsup: with PanModal
</p>

## Features

* Supports any type of `UIViewController`
* Seamless transition between modal and content
* Maintains 60 fps performance

## Compatibility

PanModal requires **iOS 15+** and **Swift 5.5+**. It also compiles for Mac Catalyst 15, but that hasn't been tested on a Mac.

## Installation

* <a href="https://guides.cocoapods.org/using/using-cocoapods.html" target="_blank">CocoaPods</a>:

```ruby
pod 'PanModal', :git => 'https://github.com/ppamorim/PanModal.git', :tag => '1.3.0'
```

* <a href="https://github.com/Carthage/Carthage" target="_blank">Carthage</a>:

```ruby
github "ppamorim/PanModal" == 1.3.0
```

* <a href="https://swift.org/package-manager/" target="_blank">Swift Package Manager</a>:

```swift
dependencies: [
  .package(url: "https://github.com/ppamorim/PanModal.git", .exact("1.3.0")),
],
```

## Usage

PanModal was designed to be used effortlessly. Simply call `presentPanModal` in the same way you would expect to present a `UIViewController`

```swift
presentPanModal(yourViewController)
```

The presented view controller must conform to `PanModalPresentable`. Only `panScrollable` is required, everything else has a default value

```swift
extension YourViewController: PanModalPresentable {

    var panScrollable: UIScrollView? {
        return nil
    }
}
```

### PanScrollable

If the presented view controller has an embedded `UIScrollView` e.g. as is the case with `UITableViewController`, panModal will seamlessly transition pan gestures between the modal and the scroll view

```swift
class TableViewController: UITableViewController, PanModalPresentable {

    var panScrollable: UIScrollView? {
        return tableView
    }
}
```

### Adjusting Heights

Height values of the panModal can be adjusted by overriding `shortForm` or `longForm`

```swift
var shortForm: PanModalHeight {
    return .contentHeight(300)
}

var longForm: PanModalHeight {
    return .maxHeightWithTopInset(40)
}
```

### Updates at Runtime

Values are stored during presentation, so when adjusting at runtime you should call `panModalSetNeedsLayoutUpdate()`

```swift
func contentDidLoad() {
    hasLoaded = true

    panModalSetNeedsLayoutUpdate()
    panModalTransition(to: .shortForm)
}

var shortForm: PanModalHeight {
    if hasLoaded {
        return .contentHeight(200)
    }
    return .maxHeight
}
```

### Sample App

Open `PanModalDemo.xcodeproj` to run the [Sample App](Sample), which has more complex configurations of `PanModalPresentable`, including navigation controllers and stacked modals.

## Documentation
Option + click on any of PanModal's methods or properties for detailed documentation.

<p align="left">
    <img src="Screenshots/documentation.png" width="50%" height="50%" alt="Screenshot Preview" />
</p>

## Contributing

Found a bug or missing a feature? [Open an issue](https://github.com/ppamorim/PanModal/issues) or send a pull request to this repository.

## Authors

[Stephen Sowole](https://github.com/ste57) • [Tosin Afolabi](https://github.com/tosinaf) • [Pedro Paulo de Amorim](https://github.com/ppamorim)

## License

<b>PanModal</b> is released under the MIT License. See the [LICENSE](LICENSE) file for details.
