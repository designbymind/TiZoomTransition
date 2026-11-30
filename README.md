# TiZoomTransition

<p align="center">
  <picture>
    <source media="(prefers-color-scheme: dark)" srcset="assets/ti-zoom-transition-hero-coast-dark.png">
    <source media="(prefers-color-scheme: light)" srcset="assets/ti-zoom-transition-hero-coast-light.png">
    <img src="assets/ti-zoom-transition-hero-coast-light.png" alt="Ti.ZoomTransition demo showing a lighthouse card opening full screen and closing with a swipe" width="640">
  </picture>
</p>

`ti.zoomtransition` exposes Apple's native fluid zoom transition to Titanium on iOS 18 and later. It supports both modal presentation and `Ti.UI.NavigationWindow` pushes.

Window zoom uses UIKit’s system transition. Version 1.2.0 also presents a regular Titanium view as a floating card with either a zoom or a flip.

## Requirements

- iOS 18 or later
- Titanium SDK 13.3.0 or later
- An iOS 18-or-later SDK when building the app

## Installation

Add the module to `tiapp.xml`:

```xml
<ios>
  <min-ios-ver>18.0</min-ios-ver>
</ios>

<modules>
  <module platform="iphone" version="1.3.2">ti.zoomtransition</module>
</modules>
```

## Examples

- [Classic Titanium](example/app.js)
- [Alloy demo app](example/alloy/)

The Alloy demo includes Zoom and Flip for full-screen Windows, NavigationWindows, and floating views. Use the **Backdrop** button to compare Dimming and Blur on flips and floating overlays. The Classic example includes an in-window switch that calls `setInteractiveDismiss()` while the Zoom destination is presented.

## Full-screen modal with scroll handoff

```js
const Zoom = require('ti.zoomtransition');

const sourceView = Ti.UI.createView({
  width: 160,
  height: 160,
  borderRadius: 18,
  backgroundColor: '#6857f5'
});

sourceView.addEventListener('click', () => {
  const detailWindow = Ti.UI.createWindow({
    backgroundColor: '#11131a',
    modal: true,
    modalStyle: Ti.UI.iOS.MODAL_PRESENTATION_FULLSCREEN
  });

  const tableView = Ti.UI.createTableView({
    data: [
      Ti.UI.createTableViewRow({ title: 'Track 1' }),
      Ti.UI.createTableViewRow({ title: 'Track 2' })
    ]
  });

  detailWindow.add(tableView);

  Zoom.prepareWindow(detailWindow, {
    sourceView,
    scrollView: tableView,
    preferDismissAtTop: true,
    fullScreen: true
  });

  detailWindow.open({ animated: true });
});
```

When `scrollView` is supplied, a downward vertical interaction that begins inside that view can start the zoom dismissal only when:

```text
contentOffset.y <= -adjustedContentInset.top + scrollTopTolerance
```

UIKit still owns the gesture and transition physics. Horizontal/direct manipulation continues to use the system zoom-transition rules.

`scrollView` may be a `Ti.UI.ScrollView`, `Ti.UI.TableView`, or `Ti.UI.ListView`. The module resolves the native `UIScrollView` contained by the Titanium view.

By default, `preferDismissAtTop` gives a downward pull at the adjusted top edge to the zoom dismissal before the scroll view or any nested scroll view can begin scrolling. This includes scrolling controls inside table/list headers and rows. Upward pulls, horizontal paging, scrolling away from the top, and bottom-edge bounce remain unchanged. Set it to `false` when top-edge bounce or pull-to-refresh should take priority.

## Full-screen modal flip

Use the same `prepareWindow` method with a Titanium Window or NavigationWindow and choose `style: 'flip'`.

```js
Zoom.prepareWindow(destination, {
  sourceView,
  style: 'flip',
  scrollView: tableView,
  dimmingOpacity: 0.4,
  blurBackdrop: true,
  blurBackdropStyle: 'system-thin-material'
});
destination.open({ modal: true, animated: true });
```

The flip manages the full-screen modal presentation. Leave `modalStyle` unset when opening it. Done can call `destination.close({ animated: true })`. Downward drags hand off from the touched scrolling view at its adjusted top edge and scrub the reverse flip. Use `interactiveDismiss: false` or `setInteractiveDismiss(destination, false)` to turn off the drag. `dimmingOpacity` defaults to 0 and accepts 0–1.

Set `blurBackdrop: true` to blur the presenting screen during the flip. The blur is off by default. During a pull-down, blur intensity follows the same progress as the card after scroll handoff. A canceled pull restores the expanded backdrop.

The default material is `system-thin-material`. The available `blurBackdropStyle` names are `regular`, `extra-light`, `light`, `dark`, `prominent`, `system-ultra-thin-material`, `system-thin-material`, `system-material`, `system-thick-material`, and `system-chrome-material`.

Omit `style` to use the existing native zoom. Navigation stack pushes and `alignmentView` are supported by zoom. A modal flip's NavigationWindow can still push its own child windows normally.

## NavigationWindow push

The same prepared destination can be pushed:

```js
Zoom.prepareWindow(detailWindow, {
  sourceView,
  scrollView: tableView
});

navigationWindow.openWindow(detailWindow, { animated: true });
```

The navigation controller performs the interactive pop and the reverse zoom.

## Floating view overlay

`presentOverlay(options)` displays an unparented Titanium view over the screen that contains a visible source view. It returns `true` when it accepts the presentation. The module supports one active overlay at a time.

```js
const Zoom = require('ti.zoomtransition');
const detail = Ti.UI.createView({ width: Ti.UI.FILL, height: Ti.UI.FILL });
const done = Ti.UI.createButton({ title: 'Done', top: 12 });

detail.add(done);
done.addEventListener('click', () => Zoom.dismissOverlay());
sourceView.addEventListener('click', () => {
  Zoom.presentOverlay({
    sourceView,
    contentView: detail,
    style: 'flip',
    dimmingOpacity: 0,
    blurBackdrop: true,
    blurBackdropStyle: 'system-ultra-thin-material'
  });
});
```

- `sourceView` and `contentView` are required. Size the content to fill the card and give tall content a scroll view.
- `style` accepts `'zoom'` (default) or `'flip'`.
- `interactiveDismiss` and `dismissOnBackdropTap` default to `true`. A downward drag follows the finger once the touched scroll view reaches its adjusted top edge. Release before the threshold to return to the expanded card.
- `dimmingOpacity` accepts 0–1 and defaults to 0.42.
- `blurBackdrop` defaults to `false`. Set it to `true` to place a UIKit material behind the floating card. Its intensity follows the opening animation and interactive drag, including cancellation.
- `blurBackdropStyle` defaults to `system-thin-material` and accepts the same material names as the full-screen flip backdrop.
- `keyboardAvoidance` defaults to `true` and keeps the card above a docked keyboard. Set it to `false` when the content manages its own keyboard spacing.
- `animated` defaults to `true`. A source that goes offscreen during presentation and the system Reduce Motion setting use a fade on dismissal.

`dismissOverlay({ animated: false })` removes the overlay immediately, which is useful during screen cleanup. The optional options object defaults to an animated dismissal. The module emits `overlayclose` after cleanup with a `reason` of `programmatic`, `backdrop`, `swipe`, `escape`, or `host`.

## API

### `isSupported()`

Returns `true` on iOS 18 and later.

### `prepareWindow(window, options)`

Prepares a destination `Ti.UI.Window` before it is opened or pushed.

Options:

- `sourceView` (required): The visible Titanium view from which the destination zooms and to which it returns.
- `alignmentView` (optional): A visible view inside the destination that the source view should align with during the zoom. This is useful when a card or thumbnail should morph into a matching image region instead of the entire window. Its first valid alignment rectangle is cached so table/list bounce cannot move the zoom target during an interactive dismissal.
- `scrollView` (optional): A Titanium scroll, table, or list view inside the destination.
- `interactiveDismiss` (optional, default `true`): Set to `false` to disable interactive zoom dismissal while retaining animated programmatic close/pop.
- `onlyWhenScrollAtTop` (optional, default `true`): When a `scrollView` is supplied, gate downward dismissal at its adjusted top edge.
- `preferDismissAtTop` (optional, default `true`): Give a downward top-edge pull to the zoom transition before the supplied scroll view or its nested scrolling controls begin scrolling. Set to `false` to retain the previous gesture competition or prioritize pull-to-refresh.
- `scrollTopTolerance` (optional, default `1`): Nonnegative point tolerance for the top-edge test. Values around `8` can make the handoff more forgiving for elastic or fractionally positioned table/list content.
- `fullScreen` (optional, default `false`): Set the destination controller's modal presentation style to full screen.

Call this method after creating and populating the destination views, but before opening the window.

### `setSourceView(window, sourceView)`

Changes the return target for a prepared window. Use this before dismissal when the detail screen can move between items and needs to zoom back to a different visible source.

### `setAlignmentView(window, alignmentView)`

Changes the destination alignment target for a prepared window and replaces its cached alignment rectangle. Call this after the new view is attached when paging between distinct photo view proxies.

### `setInteractiveDismiss(window, enabled)`

Enables or disables interactive Zoom dismissal for an already prepared window, including one that is currently presented. The change applies when the next interactive dismissal gesture begins; it does not cancel a gesture already in progress. Passing `false` disables pull-down and side-swipe dismissal while preserving animated programmatic close or navigation pop.

```js
Zoom.setInteractiveDismiss(detailWindow, false);
Zoom.setInteractiveDismiss(detailWindow, true);
```

### `refreshAlignmentRect(window)`

Invalidates and recaptures the prepared window's alignment rectangle. Use this after a rotation or another completed layout change that materially moves or resizes the alignment view. Do not call it continuously while scrolling or during an interactive dismissal.

### `clearWindow(window)`

Removes the prepared transition. This is optional when the destination window is permanently released, and useful when reusing a window without zoom.

## Important behavior

- A real source view is required for a genuine zoom transition. It needs to remain alive and attached to the presenting interface when UIKit asks for it during dismissal.
- UIKit may call the source provider more than once and transitions may be interrupted at any time. Keep `open`, `focus`, `blur`, and `close` handling idempotent.
- A pull that begins while the supplied scroll view is away from its top remains a scroll. Once it is at the top, a new downward drag can begin dismissal.
- The module does not change the supplied scroll view's bounce configuration. With `preferDismissAtTop`, only a downward pull beginning at the top is reserved for dismissal; all other bounce behavior and properties such as `disableBounce` remain under application control.
- The alignment rectangle is stable for the lifetime of the current target. Use `setAlignmentView` when that target proxy changes, or `refreshAlignmentRect` after a completed layout change.
- If the same top-edge pull is reserved for refresh, omit `scrollView` or set `onlyWhenScrollAtTop: false` and let UIKit use its default interaction policy.
- The module does not expose transition progress because Apple's public zoom API owns the interaction internally.

## License

MIT

## Destination appearance observation (1.1.0)

Set `observeAppearance: true` in `prepareWindow()` to observe the destination's
attached native view, independently of Titanium's root-controller theme events.
Listen on the same Window or NavigationWindow proxy passed to `prepareWindow`:

```js
function appearanceChanged(event) {
  // Use event.theme or event.value; Ti.UI.userInterfaceStyle may describe the covered root.
  label.color = event.theme === 'light' ? '#000000' : '#FFFFFF';
}
window.addEventListener('appearancechange', appearanceChanged);
Zoom.prepareWindow(window, { sourceView: source, fullScreen: true, observeAppearance: true });
// On close: remove the listener, then call Zoom.clearWindow(window).
```

`appearancechange` contains `value` (1 = light, 2 = dark) and `theme` (`light` or
`dark`). It reports the initial appearance when attached to a window and subsequent
changes, suppresses duplicates while attached, and ignores unspecified appearance.
Register before preparing/opening. Observation is opt-in and does not alter modal
presentation, containment, scrolling, or interactive zoom dismissal. Repreparing
and `clearWindow()` remove the previous observer. Keep `clearWindow()` after
completed dismissal so the reverse zoom remains active.
