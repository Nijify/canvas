// Path: packages/canvas_editor_flutter/lib/src/interaction/snapping/snap_index_scene.dart

import 'package:canvas_core/canvas_core_runtime.dart'
    show ComputedScene, ElementId, Rect2D, Rect2DX;
import 'package:canvas_editor_flutter/src/interaction/snapping/keylines.dart'
    show rectKeylines;
import 'package:canvas_editor_flutter/src/interaction/snapping/snap_types.dart'
    show SnapCandidate;
import 'package:canvas_editor_flutter/src/interaction/geometry/editor_geometry_index.dart'
    show EditorGeometryIndex;

/// Builds object-based snap candidates in world coordinates.
///
/// Ignored subtrees are excluded from candidates.
///
/// Eligible leaves contribute center and edge keylines. Eligible groups
/// contribute keylines derived from the union of their eligible descendants.
List<SnapCandidate> sceneObjectKeylines(
  ComputedScene computed, {
  required EditorGeometryIndex geometry,
  Set<ElementId> ignoreIds = const {},
}) {
  final out = <SnapCandidate>[];

  // Accumulate group bounds from eligible, non-ignored leaves.
  final groupBounds = <ElementId, Rect2D>{};

  // Walk leaves in paint order; use their already-computed world AABBs.
  for (final item in computed.drawList) {
    final leafId = item.leafId;

    // Subtree-aware ignore.
    if (item.groupStack.any(ignoreIds.contains)) continue;
    if (ignoreIds.contains(leafId)) continue;

    final rect = geometry.layoutBoundsWorldById[leafId];
    if (rect == null) continue;

    out.addAll(rectKeylines(rect));

    // Rebuild group bounds without the dragged subtree.
    for (final gid in item.groupStack) {
      final prev = groupBounds[gid];
      groupBounds[gid] = (prev == null) ? rect : Rect2DX.union(prev, rect);
    }
  }

  for (final rect in groupBounds.values) {
    out.addAll(rectKeylines(rect));
  }
  return out;
}
