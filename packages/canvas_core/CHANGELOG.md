## Unreleased

- Add `ResolvedScene` to keep a document and its preparation callback together
  while rendering resources load. Scene JSON stays at v7.

## 1.0.0

- First stable release of the scene model, geometry, evaluation and JSON APIs.
  Both `canvas_core.dart` and `canvas_core_runtime.dart` remain supported.
- Scene JSON stays at v7. Existing output from `encodeCanvasScene` needs no
  migration.
- **Breaking:** `decodeCanvasScene` rejects `"assets": null`. Omit the field
  or use an empty object when a scene has no image assets.
- **Breaking:** the public libraries no longer export the generated
  `CanvasSceneDocumentPatterns`, `CanvasImageAssetPatterns`,
  `$CanvasSceneDocumentCopyWith` and `$CanvasImageAssetCopyWith` names.
  Use model fields or Dart patterns in place of generated `when` and `map`
  helpers. Call `copyWith` directly on the model.

## 0.20.0

- Add a runnable pure-Dart scene example and enforce the Dart core lint set in
  package analysis. Fix multiline control-flow braces and broken dartdoc links.
- Add the conventional `canvas_core.dart` entry point exporting the runtime API.
  Existing `canvas_core_runtime.dart` imports remain supported.
- **Breaking:** adopt scene v7 ordinary layers. Remove `hidden`, `role`, and
  `GroupBehaviorRef` from nodes. Require explicit artboard dimensions in scene
  JSON and omit empty asset maps. Upgrade older JSON explicitly through the
  optional, Git/workspace-only `canvas_scene_upgrade` package; current loading
  accepts v7 only.
- **Breaking:** require finite positive `CanvasImageAsset.intrinsicSize`.
  Compute image fit and crop from saved asset dimensions; remove
  `ImageIntrinsics` and `CoreServices.images`.
- Prune unused image asset records at JSON load/save boundaries with the pure
  `pruneUnusedImageAssets` helper. Preserve shared references and leave input
  scenes unchanged.

## 0.19.0

- **Breaking:** scene v6 stores authored fields directly on nodes and uses
  `type` as the discriminator. Path geometry is now `PathNode.geometry`.
  Replace the four node data wrappers with direct constructor and `copyWith`
  fields. The optional `canvas_scene_upgrade` package handles older documents.
- Omit null node fields and default appearance and image options in JSON.

## 0.18.0

- **Breaking:** move `upgradeCanvasScene` to the optional `canvas_scene_upgrade`
  package. Replace direct `convertCanvasSceneV3ToV4` calls with that package's
  `upgradeCanvasScene`. Core no longer exports or contains historical upgrades.
- **Breaking:** scene v5 replaces Transform2D, origin, and persisted pivots with immutable Affine2D matrices; JSON xf uses six numbers and omits identity.
- Compute hierarchy transforms independently of bounds/resources in one traversal; expose explicit transform spaces and reparent preservation.
- Reject nonfinite derived geometry and expose reliable inversion failure. Evaluation snapshots are core-created and computed collections immutable.

## 0.17.0

- **Breaking:** adopt scene format v4 with seven SVG-aligned geometry sources.
  Rectangles use explicit x/y/width/height and optional rx/ry; circles and ellipses
  expose centers. Line, polyline, polygon, and general path share M/L/C/Z PathIR.
- General paths persist as SVG d; polygon/polyline points persist as SVG numeric
  strings. Export shared parseSvgPathData/writeSvgPathData and points codecs.
- **Breaking:** remove custom rounded-rectangle, pill, underline, star, regular
  polygon, structured-command sources, and quadratic runtime commands.
- ResolvedIcon now accepts validated immutable PathIR via pathIR; scene evaluation
  reuses geometry by identity. Hosts parse resource paths before synchronous lookup.
- Add convertCanvasSceneV3ToV4 and retain explicit older JSON upgrade chains.
  Ordinary decoding accepts v4 only. Historical transforms and appearance remain
  authored; quadratic-to-cubic conversion can change control-hull bounds and pivots.
- Zero dimensions/radii disable basic-shape rendering. Zero-length line segments
  remain geometry, distinct from move-only paths. No transform model changes.

## 0.16.0

- **Breaking:** require `PathData.source` and use `CanvasAppearance` for path
  fill/stroke. Paths default to no foreground or configured stroke.
- **Breaking:** `PolylineSource` and `CanvasStroke` snapshot caller-supplied
  lists and are no longer `const`. Stroke copies preserve owned dash values.
- **Breaking:** use geometry-only path layout, independent paint bounds, and
  conservative stroke caps/joins. Pivots and content fitting may change from
  earlier stroke-expanded layout; invisible paint contributes no bounds.
- **Breaking:** persist scene format v3. Use `upgradeCanvasScene()` for v2, v1,
  and explicitly identified unversioned 0.10.x inputs, retaining existing icon
  resolution requirements. Preserve contour breaks and inactive stroke/dash data.
- **Breaking:** replace `validateCanvasSceneDocument`, its issue type/enum, and
  `CanvasSceneFormatException` with fail-fast `requireCanvasSceneIntegrity` and
  ordinary errors. Diagnostic codes, paths, and ordering are no longer contracts.
- **Breaking:** remove `LinearGradientSpecConverter` and stop exporting internal
  `CanvasFillConverter`, `PathSourceConverter`, and `estimatePathPaintBounds`.
  Geometry converter annotations remain public.
- Add `CanvasFields.pathStroke` and `fillContributesToPaint`.

## 0.15.0

- **Breaking:** replace `ResolvedIconText` and `ResolvedIconPath` with one
  filled-vector `ResolvedIcon`, requiring normalized `CommandPathSource`
  geometry, viewBox, and fill rule. Hosts prepare vector resources before
  synchronous lookup and remove icon-only font registration. Instance
  `CanvasAppearance` supplies foreground paint and shadows.
- **Breaking:** replace `ComputedScene.iconTextById` and `iconPathIRById` with
  `iconById`. Each `ComputedIcon` exposes source-space `pathIR`, the centered
  uniform viewBox fit in `sourceToLocal`, and `fillRule`.
- **Breaking:** remove `PathStyle`, `PathIR.style`, and style-bearing
  compilation. Use `PathIR(commands)`; `localBounds()` has no `includeStroke`
  argument and describes geometry only. Ordinary-path paint, fill rule, and
  stroke properties remain on `PathData`; evaluated bounds remain in the
  computed scene.
- **Breaking:** remove the `icons` argument from `collectSceneFontFamilies()`;
  it discovers text and supplied fallback families. Icons contribute no fonts.
- **Breaking:** remove `SvgPathSource`, whose compilation was unimplemented.
  Raw `kind: "svg"` sources now fail during decoding. Normalize SVG paths to a
  supported command source before loading.
- Scene JSON compatibility does not promise compatibility with retired icon
  resources or unchanged artwork, padding, and pixels. Hosts replace font/glyph
  and styled-path icon resources with the new vector definitions.
- Add immutable, geometry-only `CommandPathSource` with strict JSON decoding
  and direct compilation of absolute move/line/quadratic/cubic/close commands.
- Reject nonfinite or nonpositive icon sizes before layout and resource lookup,
  including when an icon resolver is absent or the reference is unresolved.
- **Breaking:** `PathIR` now snapshots its commands and exposes an unmodifiable
  list. Its constructor is no longer `const`.

## 0.14.0

- **Breaking:** replace `CanvasRenderPipeline`, `RenderSnapshot`, and the renderer-neutral `PaintOp` pipeline with `evaluateScene(preparedScene, services)` returning `SceneEvaluation`. The evaluated scene and `ComputedScene` geometry are now the inputs to rendering; `PathIR` remains available for computed path geometry.
- **Breaking:** adopt persisted scene format v2 and replace angle/width linear gradients with explicit target-local start/end points and ordered color stops. `decodeCanvasScene()` reads the current v2 format; use `upgradeCanvasScene()` to migrate supported v1 and identified 0.10.x unversioned scenes while preserving their previous gradient appearance.
- Share current linear-gradient semantic checks between strict v2 decoding and in-memory scene validation, including finite and distinct endpoints, stop counts, offset range/order, and ARGB colors. Equal stop offsets remain valid for hard transitions; historical migration rules are unchanged.

## 0.13.0

- **Breaking:** remove `CanvasFileAssetRef.path`. File references now expose the
  trimmed `raw` value and an optional unconverted `uri`; native path conversion
  belongs to the executing host.
- **Breaking:** file-reference `canonicalKey` now equals `raw`. A file URI and
  its converted native path no longer share an implicit cache key. Stored scene
  `sourceRef` values and the scene format are unchanged.
- **Breaking:** remove `CanvasFit` and `CanvasViewportPlanner`. `computeViewport()` now accepts one caller-selected `Rect2D sourceBounds` and returns a uniform `CanvasViewportTransform` with `scale` and translation only.
- Keep optional uniform scale clamping with recentering and `snapTranslation()`; callers now own artboard/content selection, padding, output sizing, and other viewport policy.

## 0.12.0

- **Breaking:** version persisted Canvas scene JSON with
  `sceneFormatVersion: 1`. `encodeCanvasScene()` now emits the current scene
  format version, while `decodeCanvasScene()` rejects missing, malformed, and
  unsupported versions.
- Add `upgradeCanvasScene()` for explicitly identified `canvas_core 0.10.x`
  unversioned scene JSON.
- Migrate legacy text and icon `fill` / `shadowOffset` data to
  `CanvasAppearance`, remove persisted node `locked` values, and preserve
  historical glyph-versus-path icon shadow behavior through caller-supplied
  icon rendering knowledge.
- Reject unsupported older image `sourcePath` payloads instead of allowing the
  current image decoder to silently discard their source.
- Keep `sceneFormatVersion` as persistence metadata outside the runtime
  `CanvasSceneDocument` model.

## 0.11.0

- **Breaking:** remove the optional `idGen` parameter from
  `SceneTreeOps.duplicateSubtree()` and remove `createdIds` from its result.
  Subtree duplication now generates deterministic copy-style node IDs while
  skipping IDs already used by the document or the new copy.
- Reject blank, duplicate, or colliding node IDs when adding subtrees, and
  guard structural `replaceById()` operations against invalid replacement IDs
  while preserving ordinary property updates and subtree moves.
- **Breaking:** remove persisted canvas-object locking from all `Node` variants
  and remove `NodeEditingX.withLocked()`. Encoded scenes no longer emit a
  `locked` field.
- **Breaking:** remove the built-in lock veto from scene-tree transform
  operations. Replace-transform, translate, rotate, and uniform scale now
  operate on any existing node.
- **Breaking:** replace `ComputedScene.localBoundsById` and
  `ComputedScene.visualBoundsWorldById` with explicit
  `layoutBoundsLocalById`, `paintBoundsLocalById`, and
  `paintBoundsWorldById` maps.
- **Breaking:** remove `ComputedScene.inverseWorldById`. Editor-owned inverse
  transforms and world layout bounds now live in `canvas_editor_flutter`.
- Separate stable layout geometry from paint-bound estimates so effects and
  content fitting can expand paint bounds without changing transform pivots,
  selection, snapping, or manipulation geometry.
- **Breaking:** replace `TextData.fill`, `TextData.shadowOffset`,
  `CanvasIconData.fill`, and `CanvasIconData.shadowOffset` with the shared
  `CanvasAppearance` model.
- Add ordered `CanvasSourceUnderlay` values with stable serialization and
  validation, including configurable shadow effects.
- Add `CanvasFields.textUnderlays` and `CanvasFields.iconUnderlays` as
  aggregate field identities for editing authored text and icon source
  underlays.
- Allow text and icons to use `CanvasFill.none()` as their foreground while
  retaining their source silhouette for underlay rendering.
- **Breaking:** remove `canvas_core_editor.dart`; editor-owned history, picking,
  path hit testing, and snapping now live in `canvas_editor_flutter`.
- **Breaking:** remove selection geometry and editor-only world interaction
  geometry from the core runtime API.
- Keep `canvas_core` focused on document/runtime semantics, document and render
  geometry, scene computation, serialization, and paint-plan construction.

## 0.10.0

- **Breaking:** replace the `NodeId` alias with the shared `ElementId` identity type.
- **Breaking:** make `TextMeasurer` and `ImageIntrinsics` interface-only runtime contracts and remove image-intrinsic change notifications from core.
- **Breaking:** rename `CoreServices.tm` to `textMeasurer` and remove the forwarding text-measurement extension.
- Add `CanvasImageAssetResolver` for batch resolution of logical image `sourceRef` values into host-renderable sources and stable intrinsic metadata.
- Add `collectSceneFontFamilies` for renderer/resource preflight across nested and hidden text and font-backed icon nodes.
- Keep renderer-neutral scene preparation outside `CanvasRenderPipeline`; the pipeline continues to own deterministic scene computation and paint-op construction only.

## 0.9.0

- **Breaking:** normalize image backing sources into the document-local
  `CanvasSceneDocument.assets` registry.
- **Breaking:** replace `ImageData.sourcePath` with nullable `assetId` and make
  `ImageData.size` a required editable frame size.
- Add `CanvasImageAsset` with an opaque `sourceRef` and optional persisted
  intrinsic dimensions.
- Validate image asset records and image-to-asset references.

## 0.8.2

- Add `encodeCanvasScene` and `decodeCanvasScene` as the canonical external
  JSON boundary for `CanvasSceneDocument` values.
- Keep scene decoding separate from semantic document validation.

## 0.8.1

- Add deterministic, domain-neutral `CanvasSceneDocument` validation with
  stable machine-readable issue codes and JSON Pointer paths.
- Validate generic scene integrity including finite numeric values, established
  ranges, globally unique node IDs, neutral group-behavior envelopes, and
  recursively JSON-safe behavior data.
- Keep unknown group behavior types and versions valid so optional extension
  packages remain responsible for component semantics.
- Make the existing 80-character node-name limit Unicode-safe in both
  validation and `NodeEditingX` normalization.

## 0.8.0

- **Breaking:** replace the exported `NodeMutations` extension with
  `NodeEditingX`.
- **Breaking:** remove the public `withId()` and `withChildren()` node
  extension helpers. Structural identity and tree changes remain owned by
  scene-tree and rewrite operations.
- Keep `withName()`, `withXf()`, `withHidden()`, and `withLocked()` as the
  public immutable node-editing convenience API.

## 0.7.0

- **Breaking:** require explicit `version` and `data` values when constructing
  or deserializing `GroupBehaviorRef`.
- Remove implicit version `1` and empty-data defaults from behavior envelopes.

## 0.6.0

- **Breaking:** remove `SceneRenderBuilder` and
  `defaultSceneRenderBuilder`. Use a `ScenePreparer` for synchronous
  renderer-neutral scene transformation before calling
  `CanvasRenderPipeline.build()`, or call `build()` directly when no
  preparation is required.
- **Breaking:** expose one stable `CanvasRenderPipeline.services` bundle and
  remove `CanvasRenderPipeline.createServices()`. Preparation and final
  layout can now use the exact same `CoreServices` instance.
- Keep scene computation, paint-operation construction, content-bounds
  calculation, and `RenderSnapshot` creation exclusively in
  `CanvasRenderPipeline.build()`.
- **Breaking:** remove the unused `CanvasViewportPolicy` and
  `CanvasViewportSource` APIs. Use `CanvasViewportPlanner` and select the
  bounds to fit explicitly.
- **Breaking:** make `CanvasViewportPlanner.plan()` return
  `CanvasViewportTransform` directly and remove `CanvasViewportPlanResult`.
- **Breaking:** remove `computeViewportWithPadding`. Use
  `CanvasViewportPlanner.plan()` with `paddingPx`, or call
  `computeViewport` directly for low-level viewport math.

## 0.5.0

- **Breaking:** remove `TextMeasureCache` and the `textMeasureCache`
  parameters from `CoreServices`, `SceneRenderBuilder`,
  `defaultSceneRenderBuilder`, `CanvasRenderPipeline.createServices()`, and
  `CanvasRenderPipeline.build()`.
- **Breaking:** remove the deprecated
  `CanvasRenderPipeline.buildCanonical()` compatibility helper.
- Delegate text measurement directly to the host-provided `TextMeasurer`.
  Platform implementations are now responsible for their own caching strategy.

## 0.4.0

- **Breaking:** change `TextData.letterSpacing` and
  `TextMeasurer.measure` from `int` to `double`.
- Replace synthetic hair-space expansion with native logical-unit letter
  spacing while preserving the original text.
- Add `letterSpacing` to `DrawTextOp`.
- Remove `spacedText`, `measureSpaced`, and `measureSpacedText`.
- Existing non-zero spacing values now use the new native semantics.

## 0.3.0

- **Breaking:** remove the unused `label` named parameter from
  `History.reduce`.
- **Breaking:** remove the unused `label` named parameter from
  `History.withPresent`.
- History behavior and stored state are unchanged; labels were previously
  accepted but ignored.

## 0.2.2

- Add `CanvasFields.iconRef` as the shared field identity for an icon's
  reference value.

## 0.2.1

- Add `CanvasFieldKey`, `CanvasFields`, and `CanvasFieldKeyConverter` as a
  shared runtime field identity API.

## 0.2.0

- **Breaking:** replace the scene background color model with `CanvasFill` via
  `backgroundFill`.
- Support no-fill, solid, and gradient canvas backgrounds.
- Add package licensing details for the public release.

## 0.1.1

- Fix internal layout imports to avoid resolving duplicate canvas_core types.
- Move image/icon layout payload types into a shared internal layout payload
  file.

## 0.1.0

- Initial open-source release of canvas_core.
