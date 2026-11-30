# TiZoomTransition 1.3.2

Native iOS 18+ fluid zoom for Titanium windows and navigation pushes, plus floating view overlays.

## Methods

### `isSupported()`

Returns whether the current iOS version supports `UIViewController.Transition.zoom`.

### `prepareWindow(window, options)`

Applies the native zoom transition to a destination window. `options.sourceView` is required. `options.alignmentView` may reference a view inside the destination that the source should align with during the zoom. Its first valid alignment rectangle is cached so elastic table/list movement cannot shift the zoom target during interactive dismissal. `options.scrollView` may reference a `Ti.UI.ScrollView`, `Ti.UI.TableView`, or `Ti.UI.ListView` to gate downward interactive dismissal at its adjusted top edge.

Optional properties are `alignmentView`, `interactiveDismiss` (`true`), `onlyWhenScrollAtTop` (`true`), `preferDismissAtTop` (`true`), `scrollTopTolerance` (`1` point), and `fullScreen` (`false`).

When `preferDismissAtTop` is enabled, a downward pull at the adjusted top edge is given to the zoom transition before the supplied scroll view or any nested scrolling control begins scrolling. Set it to `false` when top-edge bounce or pull-to-refresh should take priority. Upward scrolling, horizontal paging, and bottom-edge bounce remain unchanged.

For a table or list whose resting offset varies slightly because of elastic scrolling or adjusted insets, a `scrollTopTolerance` around `8` points can make the pull-to-dismiss handoff more reliable.

The module does not change the supplied scroll view's bounce configuration. Properties such as `disableBounce` remain under application control.

Specify `style: 'flip'` for a full-screen modal Window or NavigationWindow. Open with `{ modal: true, animated: true }` and leave `modalStyle` unset. Flip uses the window's full bounds and supports finger-driven pull-down dismissal with scroll handoff, runtime `setInteractiveDismiss`, and optional `dimmingOpacity` (default 0). Set `blurBackdrop: true` to opt into UIKit blur. `blurBackdropStyle` defaults to `system-thin-material` and accepts `regular`, `extra-light`, `light`, `dark`, `prominent`, `system-ultra-thin-material`, `system-thin-material`, `system-material`, `system-thick-material`, and `system-chrome-material`. The blur follows the drag after scroll handoff and returns to full intensity on cancellation. The default style is `'zoom'`, which also supports navigation pushes and destination alignment.

### `setSourceView(window, sourceView)`

Updates the visible source to use for the reverse zoom of an already prepared window.

### `setAlignmentView(window, alignmentView)`

Updates the destination alignment target and replaces its cached rectangle. Call this after a newly selected photo view is attached when each page uses a different Titanium view proxy.

### `setInteractiveDismiss(window, enabled)`

Enables or disables interactive Zoom dismissal for an already prepared or currently presented window. The value is read when the next dismissal gesture begins and does not cancel a gesture already in progress. Passing `false` leaves animated programmatic close or navigation pop available.

### `refreshAlignmentRect(window)`

Invalidates and recaptures the alignment rectangle after a completed layout or orientation change. Do not call it continuously during scrolling or interactive dismissal.

### `clearWindow(window)`

Removes the prepared transition from the destination controller.

See the repository README, `example/app.js`, and `example/alloy/` for Classic and Alloy usage.

### `presentOverlay(options)`

Presents a floating card with `sourceView` (an attached, visible view) and `contentView` (an unparented regular view). Pass `style: 'zoom'` (default) or `'flip'`. Other options are `interactiveDismiss` (true), `dismissOnBackdropTap` (true), `dimmingOpacity` (0.42, clamped to 0–1), `blurBackdrop` (false), `blurBackdropStyle` (`system-thin-material`), `keyboardAvoidance` (true), and `animated` (true). The available blur styles are `regular`, `extra-light`, `light`, `dark`, `prominent`, `system-ultra-thin-material`, `system-thin-material`, `system-material`, `system-thick-material`, and `system-chrome-material`. Blur intensity follows opening, interactive dragging, cancellation, and dismissal. Returns whether presentation was accepted.

### `dismissOverlay(options?)`

Dismisses the active card. Pass `{ animated: false }` for immediate teardown. Returns whether dismissal was accepted. The module emits `overlayclose` with a `reason` after cleanup.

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
