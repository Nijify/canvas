// Path: packages/canvas_core/lib/src/runtime/render/scene_evaluation.dart
import 'package:canvas_core/src/algorithms/export/content_bounds.dart'
    show computePaddedContentBounds;
import 'package:canvas_core/src/algorithms/export/content_bounds_policy.dart'
    show ContentBoundsSpec;
import 'package:canvas_core/src/algorithms/layout/computed_scene.dart'
    show ComputedScene, computeScene;
import 'package:canvas_core/src/foundation/geometry/geometry.dart' show Rect2D;
import 'package:canvas_core/src/runtime/model/scene_document.dart'
    show CanvasSceneDocument;
import 'package:canvas_core/src/runtime/resources/scene_image_assets.dart'
    show pruneUnusedImageAssets;
import 'package:canvas_core/src/services/services_context.dart'
    show CoreServices;

/// An already-prepared scene and its derived geometry for painting and export.
final class SceneEvaluation {
  const SceneEvaluation._({
    required this.scene,
    required this.computed,
    required this.contentBounds,
  });

  final CanvasSceneDocument scene;
  final ComputedScene computed;
  final Rect2D? contentBounds;
}

/// Pure, synchronous transformation from one runtime scene to another.
typedef ScenePreparer =
    CanvasSceneDocument Function(
      CanvasSceneDocument scene,
      CoreServices services,
    );

/// A resolved scene and the preparation to run once resources are ready.
///
/// Capture the inputs for this snapshot in the callback when resolving the
/// document. Reading live editor state later could apply a subsequent edit
/// to an export that is still waiting for fonts.
final class ResolvedScene {
  const ResolvedScene(this.scene, {ScenePreparer? preparer})
    : _preparer = preparer;

  /// The scene to inspect for resource dependencies before preparation.
  final CanvasSceneDocument scene;
  final ScenePreparer? _preparer;

  /// Retain the preparation callback when trimming the output asset registry.
  ResolvedScene withoutUnusedImageAssets() {
    final trimmed = pruneUnusedImageAssets(scene);
    return identical(trimmed, scene)
        ? this
        : ResolvedScene(trimmed, preparer: _preparer);
  }

  /// Each call starts from [scene] and uses the caller's rendering services.
  /// Without a preparer this returns [scene] unchanged.
  CanvasSceneDocument prepare(CoreServices services) =>
      _preparer?.call(scene, services) ?? scene;
}

/// Evaluate the prepared scene using the caller's stable service bundle.
///
/// The same [services] instance can be used by a [ScenePreparer] beforehand.
SceneEvaluation evaluateScene(
  CanvasSceneDocument preparedScene,
  CoreServices services, {
  ContentBoundsSpec? contentBounds,
}) {
  final computed = computeScene(preparedScene, services);
  final spec = contentBounds;
  final bounds = spec == null
      ? null
      : computePaddedContentBounds(
          scene: preparedScene,
          computed: computed,
          policy: spec.policy,
          paddingPx: spec.paddingPx,
        );

  return SceneEvaluation._(
    scene: preparedScene,
    computed: computed,
    contentBounds: bounds,
  );
}
