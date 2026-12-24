// Path: packages/canvas_scene_upgrade/lib/src/formats/scene_v4.dart
import 'legacy_scene_wire.dart';

void validateSceneV4Json(Map<String, Object?> json) =>
    validateLegacySceneWire(json, version: 4);
