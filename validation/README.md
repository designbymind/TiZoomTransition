# Native appearance regression checks

Run with a booted simulator and an explicitly selected Xcode:

```sh
DEVELOPER_DIR="$(xcode-select -p)" \
  bash validation/run-native-checks.sh <booted-simulator-UDID>
```

The fixture compiles the production appearance observer into a separate UIKit app.
It presents a NavigationController using native full-screen Zoom, verifies the
presenting root view is removed, switches the window appearance while presented,
and checks initial delivery, repeated changes, duplicate suppression, invalidation,
replacement, detachment and reattachment.

The fixture covers the production UIKit observer. Validate Titanium JavaScript
event delivery and physical-device gestures in a Titanium consumer app.
