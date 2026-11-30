# Building TiZoomTransition

From the repository root, build and package the iOS module with an explicit project directory and Titanium SDK:

```sh
ti build -p ios \
  --build-only \
  --target simulator \
  --project-dir ios \
  --sdk 13.4.1.GA \
  --no-prompt \
  --no-banner
```

The packaged module is written to `ios/dist/ti.zoomtransition-iphone-1.3.2.zip`.
