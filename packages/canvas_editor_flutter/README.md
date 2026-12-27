# canvas_editor_flutter

Embed a Flutter editor with layers, selection, snapping, an inspector and
undo/redo. Use `CanvasSceneEditor` for a `CanvasSceneDocument` or
`CanvasEditorSurface<T>` for a custom document model.

[Try the editor](https://nijify.github.io/canvas/) · [Run the example](example/README.md)

## Installation

Requires Flutter 3.50.0 or newer.

```sh
flutter pub add canvas_core canvas_renderer_flutter canvas_editor_flutter material_ui
```

Use `material_ui` for the host's `MaterialApp`, theme and Material 3 types
passed to extensions. Mixing those types with `package:flutter/material.dart`
is unsupported. Set `uses-material-design: true` in the
app's `pubspec.yaml` to include Material icons.

## Create an editor

```dart
import 'package:canvas_core/canvas_core.dart';
import 'package:canvas_editor_flutter/canvas_editor_flutter.dart';
import 'package:material_ui/material_ui.dart';
```

Supply the font loader, icon catalog and image resolver from your application.
The font picker lists the choices users see. The loader makes the actual
fonts available to Flutter.

```dart
final resources = CanvasRuntimeResources(
  fonts: appFontLoader,
  pickerFonts: const [FontPickerItem(family: 'Inter', label: 'Inter')],
  icons: appIcons,
  images: appImageResolver,
);

final editor = CanvasSceneEditor(
  key: ValueKey('design:$designId:$reloadRevision'),
  initialScene: scene,
  resources: resources,
  onSceneChanged: saveDraft,
);
```

`saveDraft` receives the editable scene. Use `encodeCanvasScene` to persist it.
Keep logical image references in the document and refresh temporary access
URLs in the resolver. Import `canvas_renderer_flutter` directly for
`FlutterFontLoader`, `CanvasPngSpec` and `FlutterCanvasPngRenderer`.

### Switching documents

Both editor widgets capture the initial document, resources, adapter and
extensions when the session starts. Rebuilding with the same key preserves
edits, history, selection and caches. Change the key to switch documents,
discard edits or replace session resources. In the example, increment
`reloadRevision` to reload the same design.

## Images and asset libraries

```dart
import 'package:canvas_editor_flutter/image_import.dart';
import 'package:canvas_editor_flutter/image_tools.dart';
```

Pass the optional tools through the editor's `extensions` argument.

```dart
CanvasSceneEditor(
  initialScene: scene,
  resources: resources,
  extensions: [
    imageImportExtension(imageImport: appImageImportPort),
    backgroundRemovalExtension(port: appBackgroundRemovalPort),
  ],
)
```

- **Import and replacement.** The import extension resolves natural dimensions
  before committing. Invalid or timed-out dimensions leave the scene unchanged
  and allow a retry. A new frame preserves the aspect ratio with a longest
  side of 200 scene units.
- **Background removal.** The host reads, processes and saves the image,
  preserving natural dimensions. The editor rechecks the target and field
  before committing the result. The host cleans up unused outputs.
- **Asset library.** Import `package:canvas_editor_flutter/asset_library.dart`
  and pass a catalog and selection presenter to `canvasAssetLibraryExtension`.
  Insertion preserves the aspect ratio, records history and selects the node.

Custom image controls commit a `CanvasImageAsset?` through
`CanvasFields.imageSource`. Set the logical reference and natural dimensions
together. A null value clears the image and keeps the frame.

## Export

Enable only the actions your app supports.

```dart
CanvasSceneEditor(
  initialScene: scene,
  resources: resources,
  pngExport: PngExportCapability(
    port: appPngExport,
    canShare: true,
    canSave: false,
  ),
  jsonExport: JsonExportCapability(
    output: appJsonOutput,
    canCopy: true,
    canSave: false,
  ),
)
```

**JSON** uses the editable base scene. **PNG** uses a `ResolvedScene` captured
when the export starts. Forward the complete input from `PngExportPort` to
[FlutterCanvasPngRenderer](../canvas_renderer_flutter/README.md) with
`renderer.renderPng(input: input)`. The renderer prepares the scene once
after loading fonts and derives the default size and backing from the result.
Pass a `CanvasPngSpec` to the renderer to override those defaults.

## Custom documents and extensions

Import `package:canvas_editor_flutter/extensions.dart` for adapters, surfaces,
extensions, toolbar actions and inspector controls.

```dart
CanvasEditorSurface<MyDocument>(
  initialDocument: project,
  adapter: projectAdapter,
  initialResolveContext: contextData,
  resources: resources,
  extensions: [projectExtension],
)
```

Implement `EditorDocumentAdapter<MyDocument>` to read and replace the base
scene. Return `ResolvedScene(scene)` from `resolve` for direct display, or
bind preparation to the values captured for that document.

```dart
@override
ResolvedScene resolve(MyDocument doc, Object? context) {
  final opacity = doc.opacity;
  return ResolvedScene(
    doc.scene,
    preparer: (scene, _) => scene.copyWith(backgroundOpacity: opacity),
  );
}
```

For plain scenes that need a fixed transformation, use
`CanvasSceneDocumentAdapter(preparer: prepareScene)` with
`CanvasEditorSurface<CanvasSceneDocument>`. An `EditorExtension` can add
field codecs, surface features, actions, providers and inspector content.

See [Architecture](doc/architecture.md) for mutation rules, undo behavior
and extension order.

## Localization

Built-in labels, dialogs and tooltips use fixed English strings. You can
customize the surrounding UI and editor bars.

## License

Licensed under the Apache License, Version 2.0. See [LICENSE](LICENSE).

Copyright 2026 Nijify.
