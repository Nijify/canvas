# Canvas for Dart and Flutter

[![canvas_core](https://img.shields.io/pub/v/canvas_core.svg?label=canvas_core)](https://pub.dev/packages/canvas_core)
[![canvas_renderer_flutter](https://img.shields.io/pub/v/canvas_renderer_flutter.svg?label=canvas_renderer_flutter)](https://pub.dev/packages/canvas_renderer_flutter)
[![canvas_editor_flutter](https://img.shields.io/pub/v/canvas_editor_flutter.svg?label=canvas_editor_flutter)](https://pub.dev/packages/canvas_editor_flutter)

A modular toolkit for building serializable 2D canvas documents, Flutter renderers, and visual editing experiences.

Use the complete stack or depend only on the packages your application needs.

## Packages

| Package | Purpose | Runtime |
|---|---|---|
| [`canvas_core`](packages/canvas_core/README.md) | Scene documents, document/render geometry, layout, serialization, logical resource contracts, and computed scene geometry | Pure Dart |
| [`canvas_renderer_flutter`](packages/canvas_renderer_flutter/README.md) | Flutter drawing, text/font resources, image management, and canonical PNG output | Flutter |
| [`canvas_editor_flutter`](packages/canvas_editor_flutter/README.md) | Turnkey and composable visual editor UI | Flutter |
| [`canvas_scene_upgrade`](packages/canvas_scene_upgrade/README.md) | Upgrade historical scene JSON to the current format | Pure Dart |
| [`canvas_svg_export`](packages/canvas_svg_export/README.md) | Strict SVG export for prepared path scenes (experimental) | Pure Dart |

The optional [background-removal package](packages/canvas_background_removal/README.md)
connects the editor to an [Android ML Kit provider](packages/canvas_background_removal_mlkit/README.md)
or an [experimental ISNet provider](packages/canvas_background_removal_isnet/README.md).
See the [ISNet tooling guide](tools/models/isnet/README.md) for model conversion
and verification.

The published packages have the following dependencies.

```text
canvas_editor_flutter
  -> canvas_renderer_flutter
      -> canvas_core
  -> canvas_core
```

`canvas_core` is independent of Flutter. The renderer implements Flutter-specific drawing/resource behavior, while the editor uses both packages to provide a complete editing experience.

`canvas_scene_upgrade` uses the public core API to upgrade historical documents
before loading. Core has no dependency on the upgrade package.

`canvas_svg_export` depends only on core within this workspace.

## Installation

For document modeling and renderer-independent canvas logic:

```bash
dart pub add canvas_core
```

For Flutter rendering:

```bash
flutter pub add canvas_core canvas_renderer_flutter
```

For the complete Flutter editor:

```bash
flutter pub add canvas_core canvas_renderer_flutter canvas_editor_flutter
```

## Create a canvas document

```dart
import 'package:canvas_core/canvas_core_runtime.dart';

final document = CanvasSceneDocument(
  artboardSize: const Size2D(1080, 1080),
  backgroundFill: const CanvasFill.none(),
  backgroundOpacity: 1,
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
```

Canvas documents support JSON round-tripping:

```dart
final json = encodeCanvasScene(document);
final restored = decodeCanvasScene(json);
```

See the [`canvas_core` README](packages/canvas_core/README.md) for scene computation, serialization, geometry, and resource contracts.

## Render with Flutter

Use the same `FlutterTextPipeline` for core text measurement and low-level Flutter painting:

```dart
import 'package:canvas_core/canvas_core_runtime.dart';
import 'package:canvas_renderer_flutter/canvas_renderer_flutter.dart';

final textPipeline = FlutterTextPipeline();

try {
  final services = CoreServices(textMeasurer: textPipeline);
  final evaluation = evaluateScene(document, services);

  CanvasRenderer(
    text: textPipeline,
  ).paintScene(canvas, evaluation);
} finally {
  textPipeline.dispose();
}
```

The creator owns and disposes `FlutterTextPipeline` for low-level/interactive rendering surfaces.

For authoritative PNG output, use `FlutterCanvasPngRenderer`. It accepts an adapter/host-resolved but unprepared `CanvasSceneDocument`, performs strict resource preflight, invokes an optional `ScenePreparer` exactly once, and owns operation-scoped text/image resources through PNG encoding.

See the [`canvas_renderer_flutter` README](packages/canvas_renderer_flutter/README.md) for image loading, font/resource ownership, low-level painting, and canonical PNG rendering.

## Use the Flutter editor

Provide a scene and application-owned runtime resources:

```dart
import 'package:canvas_core/canvas_core_runtime.dart';
import 'package:canvas_editor_flutter/canvas_editor_flutter.dart';

CanvasSceneEditor(
  initialScene: document,
  resources: resources,
  onSceneChanged: (updatedDocument) {
    persistDocument(updatedDocument);
  },
)
```

The editor includes selection, transforms, viewport controls, layers, inspector UI, history, shortcuts, and extensible asset and export capabilities.

Interactive editor rendering may use a prepared runtime scene. Final PNG actions instead resolve the current source document without preparation and pass that canonical output scene to the host `PngExportPort`, where an authoritative PNG renderer owns final preparation/rendering.

See the [`canvas_editor_flutter` README](packages/canvas_editor_flutter/README.md) for runtime resources, editor lifecycle, extensions, image import, asset libraries, and export configuration.

## Contributing

The [contributor guide](CONTRIBUTING.md) covers workspace setup, tests and pull requests.
For compatibility and release guidance, see [Versioning](VERSIONING.md).

## License

Canvas is licensed under the [Apache License, Version 2.0](LICENSE).
Third-party assets retain their own licenses, including the
[font license](packages/canvas_editor_flutter/example/assets/fonts/noto_sans_symbols/OFL.txt)
for Noto Sans Symbols in the editor example.

Copyright 2026 Nijify.
