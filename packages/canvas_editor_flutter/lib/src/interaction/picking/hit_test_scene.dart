// Path: packages/canvas_editor_flutter/lib/src/interaction/picking/hit_test_scene.dart

import 'dart:math' as math;

import 'package:canvas_core/canvas_core_runtime.dart'
    show
        Affine2D,
        CanvasStroke,
        ComputedScene,
        DrawItem,
        ElementId,
        GroupNode,
        IconNode,
        ImageNode,
        Node,
        PathNode,
        Rect2D,
        TextNode,
        Vec2,
        strokeContributesToPaint;

import 'package:canvas_editor_flutter/src/interaction/picking/path_hit_test.dart'
    show pathContainsClosedArea, pathHitsOutline;
import 'package:canvas_editor_flutter/src/interaction/geometry/editor_geometry_index.dart'
    show EditorGeometryIndex;
import 'package:canvas_editor_flutter/src/interaction/canvas_viewport_behavior.dart'
    show CanvasHitTestResult;

/// Find the topmost leaf and its nearest group in a single traversal.
/// Ignoring a group excludes its whole subtree.
///
/// Picking semantics:
/// - fill-area hit follows path geometry; open subpaths are treated as
///   implicitly closed for containment
/// - vector picking is selection-oriented and may be more permissive than
///   exact painted output
/// - icons use their nominal square, including holes and unused margins
/// - ordinary paths also use outline proximity
/// - thin strokes get a minimum screen-space hit slop
CanvasHitTestResult pickTopAtScene(
  Vec2 worldPos, {
  required ComputedScene computed,
  required EditorGeometryIndex geometry,
  Set<ElementId> ignoreIds = const {},
  double viewportZoom = 1.0,
  double minPathHitSlopScreenPx = 6.0,
}) {
  final drawList = computed.drawList;

  // Topmost first: drawList is back-to-front paint order.
  for (var i = drawList.length - 1; i >= 0; i--) {
    final item = drawList[i];
    final leafId = item.leafId;

    // Subtree-aware ignore: if any ancestor group is ignored, skip this leaf.
    if (_anyGroupIgnored(item, ignoreIds)) continue;
    if (ignoreIds.contains(leafId)) continue;

    final leaf = computed.nodeById[leafId];
    if (leaf == null) continue;

    if (!_hitLeafAt(
      leafId,
      leaf,
      worldPos,
      computed,
      geometry,
      viewportZoom: viewportZoom,
      minPathHitSlopScreenPx: minPathHitSlopScreenPx,
    )) {
      continue;
    }

    // The subtree filter above already excluded ignored ancestors.
    for (final id in item.groupStack.reversed) {
      final group = computed.nodeById[id];
      if (group is GroupNode) {
        return CanvasHitTestResult(leaf: leaf, node: group);
      }
    }
    return CanvasHitTestResult(leaf: leaf, node: leaf);
  }

  return const CanvasHitTestResult(leaf: null, node: null);
}

bool _anyGroupIgnored(DrawItem item, Set<ElementId> ignoreIds) {
  for (final gid in item.groupStack) {
    if (ignoreIds.contains(gid)) return true;
  }
  return false;
}

// ---------------------------------------------------------------------------
// Internal: geometry hit-test (leaf only)
// ---------------------------------------------------------------------------

bool _hitLeafAt(
  ElementId leafId,
  Node leaf,
  Vec2 worldPos,
  ComputedScene computed,
  EditorGeometryIndex geometry, {
  required double viewportZoom,
  required double minPathHitSlopScreenPx,
}) {
  final inv = geometry.inverseWorldById[leafId];
  if (inv == null) return false;

  // world -> local
  final Vec2 local;
  try {
    local = inv.transformPoint(worldPos);
  } on ArgumentError {
    return false;
  }

  final localRect = computed.layoutBoundsLocalById[leafId];
  if (localRect == null) return false;

  final bool isVectorLeaf = leaf is PathNode;

  final localHitSlop = isVectorLeaf
      ? _localHitSlopForLeaf(
          inv,
          viewportZoom: viewportZoom,
          screenPx: minPathHitSlopScreenPx,
        )
      : 0.0;
  if (!localHitSlop.isFinite) return false;
  final outlineRadius = leaf is PathNode
      ? math.max(_strokeRadiusLocal(leaf.appearance.stroke), localHitSlop)
      : 0.0;

  // Layout is geometry only, so coarse rejection must include both stroke
  // width and the selection tolerance, including for zero-area line bounds.
  if (!_containsWithPadding(localRect, local, outlineRadius)) return false;

  return switch (leaf) {
    TextNode() => true,
    ImageNode() => true,

    IconNode() => true,

    PathNode(:final id, :final fillRule) => () {
      final ir = computed.pathIRById[id];
      if (ir == null) return false;

      // Fill mode must not decide pickability. Closed geometry remains pickable
      // even when fill is CanvasFill.none().
      if (pathContainsClosedArea(ir, local, fillRule: fillRule)) {
        return true;
      }

      // Outline proximity remains interactive, with a minimum hit floor.
      return pathHitsOutline(ir, local, radiusLocal: outlineRadius);
    }(),

    _ => false,
  };
}

double _strokeRadiusLocal(CanvasStroke? stroke) {
  return strokeContributesToPaint(stroke) ? stroke!.width / 2.0 : 0.0;
}

double _localHitSlopForLeaf(
  Affine2D inverseWorld, {
  required double viewportZoom,
  required double screenPx,
}) {
  if (!viewportZoom.isFinite ||
      viewportZoom <= 0 ||
      !screenPx.isFinite ||
      screenPx <= 0) {
    return 0.0;
  }

  final scale = math.max(
    math.max(inverseWorld.a.abs(), inverseWorld.b.abs()),
    math.max(inverseWorld.c.abs(), inverseWorld.d.abs()),
  );
  if (scale == 0) return 0;
  final a = inverseWorld.a / scale, b = inverseWorld.c / scale;
  final c = inverseWorld.b / scale, d = inverseWorld.d / scale;
  // Largest singular value of the inverse linear transform. Unlike column
  // lengths, it preserves the screen-space floor under nested nonuniform
  // scales and rotations, which can compose into shear.
  final sum = math.sqrt((a + d) * (a + d) + (c - b) * (c - b));
  final difference = math.sqrt((a - d) * (a - d) + (c + b) * (c + b));
  return screenPx / viewportZoom * scale * (sum + difference) / 2;
}

bool _containsWithPadding(Rect2D r, Vec2 p, double pad) {
  return p.x >= r.left - pad &&
      p.x <= r.right + pad &&
      p.y >= r.top - pad &&
      p.y <= r.bottom + pad;
}
