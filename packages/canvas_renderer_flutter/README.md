# canvas_renderer_flutter

`canvas_renderer_flutter` is the Flutter rendering adapter for `canvas_core`. It provides direct scene painting, Flutter text measurement/painting, decoded image ownership, font loading, and the canonical final PNG rendering boundary.

## Features

- `CanvasRenderer` for painting a `SceneEvaluation` or a retained `FlutterSceneFrame` onto a Flutter `Canvas`.
- `FlutterTextPipeline` for Flutter text measurement, painting, caching, and lifecycle ownership.
- `FlutterImagePool` for decoded raster ownership, repaint notifications, stale-request protection, and image disposal.
- `FlutterFontLoader` for host-controlled font availability, with `BundledFlutterFontLoader` for bundled assets.
- `CanvasPngRenderer` / `FlutterCanvasPngRenderer` for authoritative final PNG output from a canonical runtime scene.
- Core-to-Flutter value mappers and optional `ImageProvider` helpers.

## Installation

```bash
flutter pub add canvas_renderer_flutter canvas_core
```

## Imports

```dart
import 'package:canvas_core/canvas_core_runtime.dart';
import 'package:canvas_renderer_flutter/canvas_renderer_flutter.dart';
```

Do not import files under `package:canvas_renderer_flutter/src/`.

See the [runnable renderer example](example/README.md) for a complete Flutter
preview that owns its text pipeline, evaluates a scene, and paints it with
`CanvasRenderer`.

Optional image-provider helpers live behind:

```dart
import 'package:canvas_renderer_flutter/canvas_renderer_flutter_image_providers.dart';
```

## Low-level rendering

`CanvasRenderer` paints the prepared scene using computed draw order and geometry. It borrows text and decoded images; it does not own or dispose them. Fit and crop use saved asset dimensions, with crop coordinates mapped into each decoded raster's pixel dimensions.

Use one `FlutterTextPipeline` for both core measurement and Flutter text painting:

```dart
final textPipeline = FlutterTextPipeline(
  fallbackFontFamilies: const ['Noto Sans'],
);

final services = CoreServices(textMeasurer: textPipeline);
final evaluation = evaluateScene(document, services);

final renderer = CanvasRenderer(
  text: textPipeline,
);

renderer.paintScene(canvas, evaluation);
```

The creator owns `FlutterTextPipeline` and must dispose it. Long-lived editor/preview surfaces may reuse one pipeline and clear its cache when Flutter font availability changes.

## Fonts

Final rendering should use an explicit `FlutterFontLoader` so logical canvas font families are available before layout and preparation.

For bundled application assets:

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

`BundledFlutterFontLoader` validates requested families, shares in-flight registrations, caches successful loads, and leaves failed loads retryable. Hosts may implement `FlutterFontLoader` differently for remote fonts, local caches, or other font sources.

## Image resources

`FlutterImagePool` accepts the core-owned `CanvasImageAssetResolver` contract:

```dart
final imagePool = FlutterImagePool(
  resolver: appImageResolver,
);

await imagePool.preloadScene(
  document,
  targetW: 2048,
  targetH: 2048,
);
```

`CanvasImageAssetResolver` receives opaque logical `sourceRef` values from the canvas document. Resolver maps are keyed by the exact input refs.

Logical source references identify stable content until invalidated. `FlutterImagePool` shares decoded images by logical source and decode dimensions, and resolves only missing resources. Temporary or rotating access URLs are used to acquire pixels. Equivalent resource requests share an in-flight acquisition.

When content changes under an existing logical reference, call `imagePool.invalidateSources([sourceRef])` before the next preload. Supply a versioned renderable source when Flutter's image provider caches that content.

Every `CanvasImageAsset` already contains finite positive natural dimensions. The pool uses them to select decode sizes without querying metadata. Hosts use `resolveIntrinsicSizes()` during import or explicit historical upgrades before constructing a scene asset.

`revision` reports paint-only decoded raster changes. Image loading does not invalidate layout.

The asset registry determines which decoded resources remain owned by a surface. If a prepared scene omits hidden content, pass the authored scene as `authoredScene` to retain its decoded resources. Hidden resources are acquired only when required for painting.

Dispose a pool when its rendering surface or render operation ends. The pool owns and disposes decoded `ui.Image` handles retained by it, including unowned, stale, and late-arriving images.

### Replacing a displayed scene

For a preview that keeps painting its current scene while preparing a replacement, use `prepareFrame()`:

```dart
final candidate = imagePool.prepareFrame(
  evaluation,
  authoredScene: document,
  targetW: 2048,
  targetH: 2048,
);
```

The result is a `FutureOr<FlutterSceneFrame?>`. Ready resources produce a frame synchronously. Missing resources are acquired asynchronously, and superseded requests return null. Resource failures accompany the frame, so the caller may retain the previous frame when preparation fails.

Each frame owns image handles that share the pool's decoded pixel data. It pairs those handles with its evaluation. A renderer can paint the frame directly:

```dart
renderer.paintFrame(canvas, displayedFrame);
```

Publish the replacement as one frame and dispose the previous frame once no painter can use it again. Dispose abandoned frames and the current frame at surface teardown. A retained frame remains valid even when the pool changes or releases its own handles.

For interactive surfaces that publish document changes immediately and repaint as images arrive, continue using the live `images` map and `revision`.

### Image-loading results

`preloadScene()` returns immutable
`List<FlutterImageLoadFailure>` values. Each result describes only that loading
operation; the pool retains no diagnostic history. Successful operations return
an empty list. Superseded or disposed operations also return an empty list, so
it is not a readiness signal for an obsolete request.

```dart
final failures = await imagePool.preloadScene(document);
for (final failure in failures) {
  // Safe library-generated summary: phase, reason, and cause type.
  debugPrint(failure.toString());
}
```

Failures distinguish source resolution and raster decoding,
including missing/empty results and thrown errors. `sourceRef` identifies the
logical resource; `cause` and `stackTrace` retain the original exception and
available stack trace. These structured fields may contain inline data, private
paths, or signed-URL credentials; redact them before logging or transmitting.

Interactive callers may await this method and ignore the returned failures.
Use a new
operation to retry; no diagnostic reset is needed. Retained earlier results are
historical operation results, not a view of the current pool state.

## Canonical PNG rendering

Use `FlutterCanvasPngRenderer` for authoritative final output:

```dart
final pngRenderer = FlutterCanvasPngRenderer(
  fonts: fonts,
  icons: appIcons,
  images: appImageResolver,
  scenePreparer: scenePreparer,
);

final bytes = await pngRenderer.renderPng(
  scene: resolvedCanonicalScene,
  spec: const CanvasPngSpec(
    widthPx: 1080,
    heightPx: 1080,
    pixelRatio: 2,
    transparent: true,
  ),
);
```

The supplied scene should already be the host/adapter-resolved canonical runtime scene, but it must be **unprepared**. `FlutterCanvasPngRenderer` owns final-output preparation.

Its render operation performs, in order:

1. canonical scene integrity before resource work;
2. canonical font, icon, and logical image dependency discovery;
3. canonical font loading and icon validation;
4. `ScenePreparer` exactly once, when configured;
5. integrity of preparer output, when configured, and resource-preservation checks;
6. raster preload and strict required-image verification;
7. layout, scene painting, PNG encoding, and operation-scoped cleanup.

Preparation may remove dependencies or introduce new element/asset IDs that reuse already-approved logical resources. It may not introduce new font families, icon refs, or active image `sourceRef` dependencies.

`CanvasPngSpec` intentionally does not expose low-level missing-resource renderer options. Final output is strict; tolerant placeholder behavior remains available to interactive/preview surfaces through low-level `CanvasRenderer` configuration.

Required-image failures throw `CanvasImageRenderException`, a `StateError`
subtype. It exposes the missing `nodeIds` and relevant operation `failures`,
including original causes when available. Formatted errors omit raw sources and
original exception text. Intentionally empty frames are valid.
Scene-integrity failures throw `ArgumentError`. Font-loader and preparer
exceptions propagate directly.

## Optional ImageProvider helpers

### Image-provider behavior

`toUiImage()` propagates provider, image-stream, and clone errors. Direct callers
should handle exceptions and dispose each successfully returned image.
`FlutterImagePool` catches these errors and returns operation-local failures,
preserving best-effort interactive loading.

`sourceToProvider()` accepts the unconverted file reference. On native targets,
its IO adapter converts file URIs using the executing platform's path rules;
conversion errors propagate. Raw paths are passed through unchanged, without
home-directory expansion. Unsupported targets reject file-backed loading.
Pass `CanvasFileAssetRef.raw` to the helper.

The optional helpers convert common renderable refs to Flutter `ImageProvider` values:

```text
asset:assets/samples/image.png
assets/samples/image.png
data:image/png;base64,...
https://example.com/image.png
blob:https://example.com/...
file:///tmp/image.png
```

Support for `blob:` and `file:` depends on the Flutter target platform. App-specific logical refs such as `media:abc123` should be resolved by the host through `CanvasImageAssetResolver` before provider conversion.

## Package boundaries

- `canvas_renderer_flutter` depends on `canvas_core` and does not depend on editor UI.
- `canvas_core` owns logical scene/resource contracts; this package owns Flutter resource implementations and drawing.
- Hosts own storage, authentication, networking, signed-URL refresh, media IDs, persistence, and product concepts.
- `CanvasRenderer` is a direct scene renderer.
- `FlutterCanvasPngRenderer` is the high-level authoritative final PNG boundary.
- `FlutterTextPipeline` and `FlutterImagePool` own their respective Flutter resources and must be disposed by their creators, except when created internally by `FlutterCanvasPngRenderer`.

## License

Licensed under the Apache License, Version 2.0. See [LICENSE](LICENSE).

Copyright 2026 Nijify.
