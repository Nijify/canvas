# canvas_core

Build, edit and serialize 2D scenes in pure Dart. A `CanvasSceneDocument` stores
the artboard, image assets and a tree of text, image, icon, path and group nodes.
You can compute layout and bounds without Flutter or `dart:ui`.

## Get started

Run `dart pub add canvas_core` or `flutter pub add canvas_core`.

```dart
import 'package:canvas_core/canvas_core.dart';

final document = CanvasSceneDocument(
  artboardSize: const Size2D(1080, 1080),
  backgroundFill: const CanvasFill.none(),
  backgroundOpacity: 1.0,
  children: <Node>[
    Node.text(
      id: 'headline',
      xf: Affine2D.translation(540, 540),
      text: 'Hello canvas',
      fontFamily: 'Inter',
      fontWeight: 700,
      fontSize: 72,
    ),
  ],
);

final json = encodeCanvasScene(document);
final restored = decodeCanvasScene(json);
```

The `canvas_core_runtime.dart` import exposes the same API.
Use either public library and avoid imports from `lib/src/`.

Run the [complete example](example/canvas_core_example.dart) with
`dart run example/canvas_core_example.dart` from this package directory.

## Editing nodes

Use `NodeEditingX` to change a node while keeping its ID and tree structure.

```dart
final node = document.children.first;
final moved = node.withName('Title').withXf(Affine2D.translation(100, 80));
final updated = replaceById(document, node.id, moved);
```

`replaceById` also finds nested nodes. Use `SceneTreeOps` to insert, delete,
duplicate or move nodes.

## JSON round-trip

Use `encodeCanvasScene` and `decodeCanvasScene` for storage and sync. The
generated model methods `toJson()` and `fromJson()` bypass the scene version
and wire format checks.

- **Scene v7** requires explicit artboard dimensions. The encoder omits
  identity transforms and optional defaults, and preserves configured strokes
  and disabled effects.
- **Image assets** are keyed by asset ID. Omit `assets` or use `{}` for an
  empty registry. An explicit `"assets": null` throws `FormatException`.
  Both codecs prune unreferenced assets. `pruneUnusedImageAssets` applies
  the same rule without deleting media or changing earlier snapshots.
- **Validation** reports malformed JSON structure with `FormatException` and
  invalid runtime values with `ArgumentError`. Use `requireCanvasSceneIntegrity`
  to check a scene before working with it.
- **Older scenes** need an explicit `upgradeCanvasScene()` call from
  [canvas_scene_upgrade](../canvas_scene_upgrade/README.md) before decoding.

Each node has a `type` and carries its own fields. This path uses a circle
with an explicit transform.

```json
{
  "type": "path",
  "id": "shape1",
  "xf": [1, 0, 0, 1, 120, 70],
  "geometry": {"kind": "circle", "r": 50},
  "appearance": {"foreground": {"type": "none"}}
}
```

## Evaluating a scene

Supply a `TextMeasurer` for your fonts. A Flutter app can use
`FlutterTextPipeline` from [canvas_renderer_flutter](../canvas_renderer_flutter/README.md).
A CLI or server can implement `TextMeasurer` directly.

```dart
final services = CoreServices(textMeasurer: myTextMeasurer);
final evaluation = evaluateScene(document, services);
final computed = evaluation.computed;
```

Use `computed` for draw order, transforms, layout and paint bounds.

If preparation depends on settings that can change while resources load,
capture those settings when you resolve the scene. For example, two exports
of the same document can each keep their own background opacity.

```dart
ResolvedScene resolve(CanvasSceneDocument document, double opacity) {
  return ResolvedScene(
    document,
    preparer: (scene, _) => scene.copyWith(backgroundOpacity: opacity),
  );
}

final input = resolve(document, 0.5);
// Load resources for input.scene before preparing it.
final prepared = input.prepare(services);
final evaluation = evaluateScene(prepared, services);
```

Use the same `CoreServices` for preparation and evaluation. Only the scene
document is serialized. The callback stays in memory.

## Resources

`collectSceneFontFamilies(document, fallbackFontFamilies: fallbacks)` finds
fonts in nested text and includes the supplied fallbacks. The host loads them.

For icons, pass an `IconResolver` as `CoreServices.icons`. Each `ResolvedIcon`
has immutable path geometry, a positive view box and a fill rule. The icon
fits uniformly inside its `sizePx` square, preserving margins. The square
does not clip the artwork. Use a finite positive size even for unresolved icons.

For images, store the natural dimensions in `CanvasImageAsset.intrinsicSize`.
Layout uses them with `ImageNode.size` to calculate fit and crop before any
pixels load.

### File references

`parseCanvasAssetRef()` classifies a reference without accessing the filesystem.
A `CanvasFileAssetRef` keeps the trimmed input as `raw` and `canonicalKey`.
A file URI and its decoded native path therefore have distinct identities.

```dart
final ref = parseCanvasAssetRef('file:///tmp/a%20b.png') as CanvasFileAssetRef;
assert(ref.canonicalKey == ref.raw);
assert(ref.uri == Uri.parse('file:///tmp/a%20b.png'));
```

For native paths, `uri` is null. Convert file URIs using the target platform's
rules and handle conversion errors. Flutter hosts can pass `ref.raw` to
`sourceToProvider()` from `canvas_renderer_flutter_image_providers.dart`.
On platforms without file access, resolve the reference to a supported source.

## Paths and SVG

`PathNode` uses one of `RectSource`, `CircleSource`, `EllipseSource`, `LineSource`,
`PolylineSource`, `PolygonSource`, or `GeneralPathSource`. Rectangles use local
coordinates and optional corner radii. Circle and ellipse centers default to
the origin. Shape dimensions and radii must be nonnegative. A zero width,
height or required radius disables the shape.

```dart
final rectangle = RectSource(x: -80, y: -50, width: 160, height: 100, rx: 12);
final arbitrary = GeneralPathSource.fromSvg('M0 0Q30 60 60 0Z');
final resource = ResolvedIcon(
  pathIR: parseSvgPathData('M0 0L24 0L12 24Z'),
  viewBox: const Rect2D(0, 0, 24, 24),
  fillRule: FillRule.nonZero,
);
```

`parseSvgPathData` reads SVG path data. For full SVG documents, CSS or
percentage lengths, resolve those features before creating geometry.
`writeSvgPathData` preserves local coordinates and writes a deterministic
path string. Arc approximation and floating-point conversion can change
decimal values and spelling. Explicit input exponents range from −37 to 38.

Use [canvas_svg_export](../canvas_svg_export/README.md) for one-way export
of supported path scenes. Keep scene JSON for editing.

## Affine transforms

Each node stores a local-to-parent `Affine2D` as `xf: [a,b,c,d,e,f]`.
Omitting `xf` means identity. In `A * B`, B acts first. Compose transforms
with `Affine2D.translation`, `.rotation`, `.scale` or `.shear`.
`affineAround(anchor, delta)` applies a temporary pivot for an edit.

`SceneTreeOps` accepts deltas in local, parent or world space. When reparenting,
choose `TransformPreservation.local` or `TransformPreservation.world`.
Operations that require a parent inverse fail for a singular or poorly
conditioned matrix. Check `tryInverse()` before applying such changes.

See [Architecture](doc/architecture.md) for implementation details and
[Versioning](../../VERSIONING.md) for compatibility guarantees.

## License

Licensed under the Apache License, Version 2.0. See [LICENSE](LICENSE).

Copyright 2026 Nijify.
