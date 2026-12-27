## 2.0.0

- **Breaking:** Replace `renderPng(scene: document, spec: spec)` with
  `renderPng(input: ResolvedScene(document), spec: spec)`. Move any
  `FlutterCanvasPngRenderer` constructor `scenePreparer` to the request
  using `ResolvedScene(document, preparer: prepareScene)`.
- **Breaking:** Implementations of `renderPng` now accept an optional
  `CanvasPngSpec? spec`. When omitted, use `CanvasPngSpec.forArtboard` on
  the prepared scene. Explicit dimensions and backing options still win.
- Requires `canvas_core` ^1.1.0. Each export prepares its own input after
  font loading, even when multiple exports share the renderer.

## 1.0.0

- First stable release of the Flutter renderer, text and image resources,
  image provider adapters and PNG export APIs.
- Requires `canvas_core` ^1.0.0. Rendering and resource ownership are unchanged
  from 0.20.0.

## 0.20.0

- **Breaking:** decoded images are reused by logical source reference and decode
  size. Resolvers are called only for missing resources. When content changes
  under an existing reference, use `FlutterImagePool.invalidateSources()` and
  provide a versioned renderable source when the provider caches content.
- Share decoded images across elements and equivalent pending acquisitions.
  Retain authored image resources across visibility changes using the
  `authoredScene` argument to `preloadScene()`.
- Preserve usable same-source rasters during failed decode-size changes while
  reporting acquisition failures.
- Add `FlutterSceneFrame`, `FlutterImagePool.prepareFrame()` and
  `CanvasRenderer.paintFrame()` for resource-safe frame replacement.
  Ready resources produce frames synchronously. Retained frames own independent
  image handles and must be disposed when released.

## 0.19.0

- Add a runnable Flutter renderer example with shared text measurement/painting
  and explicit text-pipeline disposal.
- **Breaking:** require `canvas_core ^0.20.0` and render v7 scene nodes without
  visibility filters in image-loading APIs.
- **Breaking:** use saved asset dimensions for decode sizing and crop mapping.
  Remove `CanvasRenderer.intrinsics`, `FlutterImagePool.resolveSceneIntrinsics`,
  `intrinsicSize`, `onIntrinsicUpdated`, and the intrinsic-metadata failure phase. Image loading
  resolves sources and decoded rasters only; PNG rendering no longer performs
  metadata-resolution passes.

## 0.18.0

- Read authored paint and image properties directly from v6 nodes.

## 0.17.0

- **Breaking:** consume v5 affine scenes and derive framework matrix buffers only at paint boundaries.

## 0.16.0

- **Breaking:** require canvas_core 0.17.x and render its four-command geometry.
- Keep existing fill/stroke/resource behavior; prepared icons reuse PathIR directly.

## 0.15.0

- **Breaking:** require `canvas_core 0.16.x` and read path fill/stroke from
  `PathData.appearance`.
- **Breaking:** PNG scene-integrity failures propagate `ArgumentError`. Check
  input before resource work and output after a configured preparer runs.
- Reuse one path for fill/stroke; skip invisible foregrounds while retaining
  independent source underlays.

## 0.14.0

- **Breaking:** require `canvas_core 0.15.x` and render vector-only icons from
  `ComputedIcon`. Remove font-backed icon painting.
- Fill fitted compound icon geometry once with the authored foreground and
  derive independent shadows from that filled silhouette. Keep gradients and
  shadow parameters in node-local coordinates.

## 0.13.0

- **Breaking:** require `canvas_core 0.14.x`.
- **Breaking:** paint prepared scenes directly through `CanvasRenderer.paintScene(canvas, SceneEvaluation)` instead of replaying core `PaintOp` snapshots. Flutter now draws scene content and underlays using computed order, geometry, and transforms.
- Render linear gradients from authored target-local endpoints and ordered color stops, with clamp behavior and existing opacity handling. Keep authored path fills authoritative rather than relying on compiled path fill style.
- Retain strict PNG resource preflight and interactive missing-image behavior during the direct-rendering transition.

## 0.12.0

- **Breaking:** `toUiImage()` now propagates provider, image-stream, and clone
  errors with their available original stack traces instead of returning null.
  Direct callers must handle these failures.
- **Breaking:** change `resolveSceneIntrinsics()` and `preloadScene()` from
  `Future<void>` to `Future<List<FlutterImageLoadFailure>>`, returning immutable
  operation-local failures. Interactive consumers may ignore results;
  superseded or disposed operations return an empty list.
- Add `CanvasImageRenderException`, a `StateError` subtype retaining missing
  node IDs and relevant image-loading failures for strict PNG output. Formatted
  errors omit source values and original exception text; structured causes and
  references require host-controlled redaction.
- Convert file URIs only in the native image-provider adapter, propagating
  unsupported or invalid conversions instead of treating URIs as filenames.
- Prevent obsolete intrinsic-resolution results from populating the active
  metadata cache. Preserve independent metadata/raster loading, retry behavior,
  stale image disposal, and the existing strict PNG requirements.
- **Breaking:** remove `CanvasPngSpec.fit` and `CanvasPngSpec.bleedPx`; canonical PNG output now uses contain fitting without an export-space bleed option.
- Move content/artboard source selection and tight crop output sizing into the PNG renderer while preserving content padding, transparency, pixel-ratio clamping, and final raster rounding.

## 0.11.0

- **Breaking:** require `canvas_core 0.12.x`.
- No rendering behavior changes.

## 0.10.0

- **Breaking:** require `canvas_core 0.11.x`.
- Render ordered `CanvasSourceUnderlay` values for text and icons.
- Support configurable shadow underlays, including enablement, offset, blur,
  color, and back-to-front ordering.
- Support effect-only text and icons whose foreground is `CanvasFill.none()`.
- Keep source-underlay expansion confined to paint bounds so effects do not
  change layout geometry or transform pivots.
- Include expanded effect paint bounds in content fitting and final-output
  cropping.

## 0.9.0

- **Breaking:** require `canvas_core 0.10.x`.
- **Breaking:** replace `CanvasDocumentExporter` and `CanvasExportSpec` with the canonical `CanvasPngRenderer` / `CanvasPngSpec` boundary.
- Add `FlutterCanvasPngRenderer`, which owns strict final-output validation, resource preflight, optional scene preparation, layout, paint replay, PNG encoding, and operation-scoped resource disposal.
- Add `FlutterFontLoader`, `BundledFlutterFont`, and `BundledFlutterFontLoader` for explicit renderer-owned font availability.
- **Breaking:** replace the four image resolver callbacks on `FlutterImagePool` with `CanvasImageAssetResolver` from `canvas_core`.
- Resolve renderable image sources per preload operation so temporary or rotating URLs are never treated as persistent identity.
- Keep stable intrinsic metadata cached by logical source reference while preserving stale-request and decoded-image ownership guarantees.
- Enforce final-output resource preservation across preparation: prepared font families, icon refs, and active logical image source refs must be subsets of canonical dependencies.

## 0.8.1

- Start raster decoding without waiting for optional intrinsic metadata.
- Contain bulk metadata resolver failures and fall back to isolated per-source
  resolution when available.

## 0.8.0

- **Breaking:** require `canvas_core 0.9.x`.
- Resolve image sources through the document-local image asset registry.
- Prefer persisted image intrinsic dimensions before falling back to host
  metadata resolution.

## 0.7.0

- **Breaking:** require `canvas_core 0.8.x`.
- No rendering behavior changes.

## 0.6.0

- **Breaking:** require `canvas_core 0.7.x`.
- Support the explicit component behavior `version` and `data` envelope introduced by `canvas_core 0.7.0`.

## 0.5.0

- **Breaking:** require `canvas_core 0.6.x`.
- **Breaking:** stop re-exporting `CanvasFit` and `ContentBoundsPolicy`.
  Import these core-owned types from `canvas_core_runtime.dart`.
- **Breaking:** require one typed `CanvasSceneDocument` in
  `CanvasDocumentExporter.exportPng()` and remove the `documentJson` input.
- **Breaking:** remove exporter-level `renderBuilder` support. Callers that
  use scene preparation must supply the already-prepared runtime scene.
- Render the supplied scene directly through `CanvasRenderPipeline.build()`.
- Consume the `CanvasViewportTransform` returned directly by
  `CanvasViewportPlanner.plan()`.

## 0.4.0

- **Breaking:** make `FlutterTextPipeline` implement the core `TextMeasurer`
  contract directly.
- **Breaking:** remove `FlutterTextMeasurer`, `TextMetrics`, and the previous
  `FlutterTextPipeline.measure(TextSpec)` API.
- **Breaking:** require a caller-owned `FlutterTextPipeline` when constructing
  `CanvasRenderer` and `CanvasDocumentExporter`.
- **Breaking:** remove `fallbackFontFamilies` from
  `CanvasDocumentExporter`; fallback fonts are configured on the supplied text
  pipeline instead.
- Dispose cached `TextPainter` instances during LRU eviction, cache clearing,
  and pipeline disposal.
- Dispose operation-scoped shadow, solid-color, and gradient text painters
  after painting.
- Add reusable `clearCache()` and idempotent terminal `dispose()` lifecycle
  behavior.
- Throw `StateError` when measurement or painting is attempted after pipeline
  disposal.
- Reject non-positive text-layout cache limits with `ArgumentError` in all
    build modes.

## 0.3.1

- Make PNG output image cleanup exception-safe.
- Document that export input images remain caller-owned.

## 0.3.0

- **Breaking:** make `FlutterImagePool` the sole owner of decoded images and
  stable intrinsic image metadata.
- Remove `FlutterImageIntrinsics` and the separate `intrinsics` method
  parameters.
- Expose decoded images through a live, read-only map.
- Add injectable image decoding with explicit ownership transfer.
- Dispose replaced, removed, stale, late, and retained image handles.
- Prevent older intrinsic and raster requests from overwriting newer state.

## 0.2.0

- **Breaking:** require `canvas_core 0.4.x`.
- Replace pre-expanded text with native `double` letter spacing.
- Forward letter spacing through measurement, caching, and painting.

## 0.1.1

- Expand the supported `canvas_core` range to include `0.3.x`.
- No renderer behavior or API changes.

## 0.1.0

- Initial open-source release of canvas_renderer_flutter.
- Provides Flutter rendering, text measurement, decoded image caching, image intrinsic helpers, and PNG export support for canvas_core scenes.
- Includes optional ImageProvider helpers behind a separate import for apps that want to resolve common image refs across mobile and web.
