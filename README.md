# Canvas for Dart and Flutter

[![canvas_core](https://img.shields.io/pub/v/canvas_core.svg?label=canvas_core)](https://pub.dev/packages/canvas_core)
[![canvas_renderer_flutter](https://img.shields.io/pub/v/canvas_renderer_flutter.svg?label=canvas_renderer_flutter)](https://pub.dev/packages/canvas_renderer_flutter)
[![canvas_editor_flutter](https://img.shields.io/pub/v/canvas_editor_flutter.svg?label=canvas_editor_flutter)](https://pub.dev/packages/canvas_editor_flutter)

Create and save 2D scenes in Dart. Use Flutter to draw them, export PNGs or
embed an editor with layers, snapping, undo and redo.

**[Try the editor in your browser](https://nijify.github.io/canvas/)**

## Get started

| Guide | Install | Example |
| --- | --- | --- |
| [Scene documents](packages/canvas_core/README.md) | `dart pub add canvas_core` | [Create and save a scene](packages/canvas_core/example/canvas_core_example.dart) |
| [Flutter renderer](packages/canvas_renderer_flutter/README.md) | `flutter pub add canvas_core canvas_renderer_flutter` | [Paint a preview](packages/canvas_renderer_flutter/example/README.md) |
| [Flutter editor](packages/canvas_editor_flutter/README.md) | `flutter pub add canvas_core canvas_renderer_flutter canvas_editor_flutter material_ui` | [Run the editor](packages/canvas_editor_flutter/example/README.md) |

## Save and load a scene

```dart
import 'package:canvas_core/canvas_core.dart';

void main() {
  const scene = CanvasSceneDocument(
    artboardSize: Size2D(640, 480),
    backgroundFill: CanvasFill.solid(0xFFFFFFFF),
    backgroundOpacity: 1,
  );

  final json = encodeCanvasScene(scene);
  final restored = decodeCanvasScene(json);
  assert(restored == scene);
}
```

## Optional packages

These packages are available from the Git workspace.

- [Scene upgrade](packages/canvas_scene_upgrade/README.md) converts supported
  historical JSON to the current scene format.
- [SVG export](packages/canvas_svg_export/README.md) exports a limited set of paths
  and reports unsupported content.
- [Background removal](packages/canvas_background_removal/README.md) connects
  the editor to [Android ML Kit](packages/canvas_background_removal_mlkit/README.md)
  or [experimental ISNet](packages/canvas_background_removal_isnet/README.md).
  See the [ISNet tooling guide](tools/models/isnet/README.md) for model conversion.

## Contributing

The [contributor guide](CONTRIBUTING.md) covers workspace setup, tests and pull requests.
For compatibility and release guidance, see [Versioning](VERSIONING.md).

## License

Canvas is licensed under the [Apache License, Version 2.0](LICENSE).
Third-party assets retain their own licenses, including the
[font license](packages/canvas_editor_flutter/example/assets/fonts/noto_sans_symbols/OFL.txt)
for Noto Sans Symbols in the editor example.

Copyright 2026 Nijify.
