# Alloy example

This standalone iOS Alloy project mirrors the Ti.ZoomTransition screen in AlloyTestApp. It uses Titanium SDK 14.0.0.GA and Alloy 3.0.1.

Download the module ZIP from the GitHub release and extract it into this directory so its `modules/` tree sits next to `tiapp.xml`. With Titanium and Alloy installed, run:

```sh
alloy compile --config platform=ios
ti build -p ios -T simulator
```

Tap **Backdrop** in the navigation bar to choose **Dimming** or **Blur**. The selection applies to the next full-screen flip (Window or NavigationWindow) and both floating overlay styles. UIKit controls the backdrop for native full-screen Zoom.

Each destination contains a table. Scroll to the top and pull down to try interactive dismissal. Release a short pull to cancel, or use **Done** to close. Floating overlays also close when you tap the backdrop.
