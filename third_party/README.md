# Vendored packages

## flutter_ocr_native

[flutter_ocr_native](https://pub.dev/packages/flutter_ocr_native) 0.3.8 (MIT,
see its `LICENSE`), copied without its example, docs and tests and run through `dart format`
(the analyzer skips `third_party/`), with one fix
in `windows/ocr_plugin.cpp` and one in `android/build.gradle` (the removed
`kotlinOptions` block is now `kotlin { compilerOptions }`).

The plugin's constructor called `winrt::init_apartment()`, which asks for a
multi-threaded COM apartment. Flutter's Windows runner has already set up a
single-threaded one on that thread, so the call throws `RPC_E_CHANGED_MODE`
while plugins register, and the app aborts before its window opens
(`ucrtbase.dll`, 0xc0000409). The patched constructor joins the existing
single-threaded apartment and never throws.

Go back to the pub.dev package once a release fixes this upstream.
