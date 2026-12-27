# canvas_renderer_flutter

Use `CanvasRenderer` to paint a preview on a Flutter `Canvas` and
`FlutterCanvasPngRenderer` to export a PNG. The
[runnable preview](example/README.md) shows how a `CustomPainter` shares
text measurement and painting.

## Installation

```sh
flutter pub add canvas_core canvas_renderer_flutter
```

```dart
import 'package:canvas_core/canvas_core.dart';
import 'package:canvas_renderer_flutter/canvas_renderer_flutter.dart';
```

## Paint a preview

Use one `FlutterTextPipeline` for layout and painting. This example creates
a pipeline for a single paint operation.

```dart
final text = FlutterTextPipeline(fallbackFontFamilies: const ['Noto Sans']);
try {
  final services = CoreServices(textMeasurer: text);
  final evaluation = evaluateScene(document, services);
  CanvasRenderer(text: text).paintScene(canvas, evaluation);
} finally {
  text.dispose();
}
```

For a long-lived surface, reuse the pipeline, call `clearCache()` when font
availability changes and dispose it at teardown. `CanvasRenderer` borrows
the pipeline and decoded images. It paints in computed draw order and maps
crop coordinates from saved asset dimensions into decoded pixels.

## Fonts

Register application fonts before layout. For bundled assets, list the
font files in your app's `pubspec.yaml` and configure the loader.

```dart
final fonts = BundledFlutterFontLoader(
  fonts: const [
    BundledFlutterFont(
      family: 'Inter',
      assetPaths: [
        'assets/fonts/Inter-Regular.ttf',
        'assets/fonts/Inter-Bold.ttf',
      ],
    ),
  ],
  fallbackFontFamilies: const ['Inter'],
);
```

`BundledFlutterFontLoader` validates families, shares pending registrations,
caches successes and allows retries. Implement `FlutterFontLoader` to load
fonts from a remote service or local cache.

## Image resources

For interactive previews, pass the pool's live image map to the renderer
and listen to `revision` for repaints.

```dart
final textPipeline = FlutterTextPipeline();
final imagePool = FlutterImagePool(resolver: appImageResolver);
final renderer = CanvasRenderer(text: textPipeline, images: imagePool.images);
final failures = await imagePool.preloadScene(
  document,
  targetW: 2048,
  targetH: 2048,
);
```

- **Identity.** Key resolver results by the exact logical `sourceRef`.
  The pool shares decoded images and pending requests by reference and
  decode size. It resolves only missing resources. Rotating URLs can change
  without changing the logical reference.
- **Invalidation.** If the bytes behind a reference change, call
  `imagePool.invalidateSources([sourceRef])` before the next preload. Supply
  a versioned renderable source if the Flutter provider caches the content.
- **Layout.** Save natural dimensions during import or upgrade using
  `resolveIntrinsicSizes()`. The pool uses them to choose decode sizes.
  Loading pixels changes painting without invalidating layout.
- **Retention.** If preparation hides nodes, pass the original document as
  `authoredScene` to retain their decoded images. The pool loads hidden
  resources only when needed for painting.
- **Disposal.** Dispose the pool and text pipeline at teardown. The pool
  releases its own handles, including stale and late-arriving images.

### Replacing a displayed scene

Use `prepareFrame()` to keep painting the previous frame until a replacement
is ready.

```dart
final candidate = imagePool.prepareFrame(
  evaluation,
  authoredScene: document,
  targetW: 2048,
  targetH: 2048,
);
```

The result is a `FutureOr<FlutterSceneFrame?>`. Cached resources can yield
a frame synchronously. Missing resources load asynchronously. A superseded
request returns null. Check the frame's `failures` before replacing the
displayed frame.

```dart
renderer.paintFrame(canvas, displayedFrame);
```

A frame pairs its evaluation with independent image handles that share
decoded pixels. It stays valid after the pool releases its handles.
Dispose abandoned candidates immediately. After a swap, dispose the old
frame once all painters have finished with it. Dispose the displayed frame
at teardown.

### Image-loading results

`preloadScene()` returns an immutable list of `FlutterImageLoadFailure` for
that operation. Success, supersession and disposal can all yield an empty
list. Check that the request is still current before using its result.
Retry by starting another operation.

Failures distinguish resolution from decoding errors. `failure.toString()`
summarizes the phase, reason and cause type. Redact `sourceRef`, `cause` and
`stackTrace` before logging them. They can contain inline data, local paths
or signed URLs.

## PNG export

Pass a resolved, **unprepared** scene to `FlutterCanvasPngRenderer`.

```dart
final pngRenderer = FlutterCanvasPngRenderer(
  fonts: fonts,
  icons: appIcons,
  images: appImageResolver,
);

final bytes = await pngRenderer.renderPng(
  input: ResolvedScene(document, preparer: prepareScene),
  spec: const CanvasPngSpec(
    widthPx: 1080,
    heightPx: 1080,
    pixelRatio: 2,
    transparent: true,
  ),
);
```

Use `ResolvedScene(document)` for a scene that needs no preparation. Each
export carries its own callback, so concurrent requests can share a renderer.

Omit `spec` to match the prepared artboard. The longer side is 2048 units
at 2× density (4096 pixels). The shorter side rounds to at least one unit.
A missing background or zero background opacity leaves the backing transparent.
Otherwise the renderer paints over white. Pass an explicit `CanvasPngSpec`
to control the output dimensions, crop and backing yourself.

The renderer checks scene integrity, resolves icons and loads fonts before
calling the optional `ScenePreparer` once. Preparation can drop dependencies
or reuse existing resources under new node and asset IDs. It cannot introduce
new font families, icon references or active image sources.

Preview placeholders are unavailable for final output. The renderer verifies
required images before painting and encoding. Each export disposes its own
text pipeline and image pool before the future completes. The host can reuse
the font loader.

A missing required image raises `CanvasImageRenderException`, a subtype of
`StateError`. It exposes the missing `nodeIds` and relevant `failures`,
including original causes when available. Formatted errors omit raw sources and
original exception text. Intentionally empty frames are valid.
Scene-integrity failures throw `ArgumentError`. Font-loader and preparer
exceptions propagate directly.

## Optional ImageProvider helpers

```dart
import 'package:canvas_renderer_flutter/canvas_renderer_flutter_image_providers.dart';
```

`sourceToProvider()` accepts Flutter assets, data URIs, web URLs and
platform-supported blob or file references. Resolve application-specific
references such as `media:abc123` through `CanvasImageAssetResolver` first.

For files, pass `CanvasFileAssetRef.raw`. The native adapter converts file
URIs using platform rules and passes raw paths through without home-directory
expansion. Conversion errors propagate. Platforms without file access reject
these sources.

`toUiImage()` propagates provider, stream and clone errors. Direct callers
must dispose every successfully returned image. `FlutterImagePool` converts
these errors into operation-specific failures for interactive loading.

## License

Licensed under the Apache License, Version 2.0. See [LICENSE](LICENSE).

Copyright 2026 Nijify.
