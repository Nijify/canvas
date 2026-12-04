// Path: lib/src/runtime/editor_asset_coordinator.dart

import 'dart:async';

import 'package:canvas_core/canvas_core_runtime.dart' as rt;
import 'package:canvas_renderer_flutter/canvas_renderer_flutter.dart';

import 'package:canvas_editor_flutter/src/canvas_runtime_resources.dart';

class EditorAssetCoordinator {
  EditorAssetCoordinator({
    required this.assets,
    required this.pool,
    this.targetW = 1536,
    this.targetH = 1536,
  });

  final CanvasRuntimeResources assets;
  final FlutterImagePool pool;

  final int targetW;
  final int targetH;

  bool _disposed = false;

  void dispose() {
    if (_disposed) return;

    _disposed = true;
  }

  /// Ensures runtime resources needed by [scene].
  ///
  /// Returns true when at least one requested font family became available
  /// during this call.
  Future<bool> ensureForScene(
    rt.CanvasSceneDocument scene, {
    rt.CanvasSceneDocument? authoredScene,
  }) async {
    if (_disposed) {
      return false;
    }

    final families = rt.collectSceneFontFamilies(
      scene,
      fallbackFontFamilies: assets.fonts.fallbackFontFamilies,
    );

    // Images and fonts have independent lifecycles. Start the image request
    // immediately so the pool can reconcile sources even while fonts load.
    final (fontsChanged, _) = await (
      assets.fonts.ensureLoaded(families),
      pool.preloadScene(
        scene,
        authoredScene: authoredScene,
        targetW: targetW,
        targetH: targetH,
      ),
    ).wait;

    return fontsChanged;
  }
}
