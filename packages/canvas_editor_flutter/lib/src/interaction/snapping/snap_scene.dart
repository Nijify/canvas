// Path: packages/canvas_editor_flutter/lib/src/interaction/snapping/snap_scene.dart
import 'dart:math' as math;

import 'package:canvas_core/canvas_core_runtime.dart'
    show ComputedScene, ElementId, Rect2D, Size2D, Vec2;
import 'package:canvas_editor_flutter/src/interaction/geometry/editor_geometry_index.dart'
    show EditorGeometryIndex;
import 'package:canvas_editor_flutter/src/interaction/snapping/keylines.dart';
import 'package:canvas_editor_flutter/src/interaction/snapping/snap_index_scene.dart';
import 'package:canvas_editor_flutter/src/interaction/snapping/snap_types.dart';

typedef _AxisSnap = ({double delta, double score, double pos});

const _tolerancePx = 6.0;
const _dualAxisTolerancePx = _tolerancePx * 0.4;

/// Show both nearby guides, but only move along the nearest axis unless
/// both alignments are within the tighter screen-space tolerance.
SnapResult snapScene({
  required Size2D artboard,
  required ComputedScene computed,
  required EditorGeometryIndex geometry,
  required Rect2D probeWorld,
  required double zoom,
  required Set<ElementId> ignoreIds,
}) {
  final candidates = artboardKeylines(artboard)
    ..addAll(
      sceneObjectKeylines(computed, geometry: geometry, ignoreIds: ignoreIds),
    );
  final tolerance = _tolerancePx / math.max(zoom, 1e-6);

  _AxisSnap? nearest(SnapAxis axis, double start, double end) {
    _AxisSnap? best;
    for (final anchor in [start, (start + end) * 0.5, end]) {
      for (final candidate in candidates) {
        if (candidate.axis != axis) continue;
        final delta = candidate.pos - anchor;
        if (delta.abs() > tolerance) continue;
        final score = delta.abs() * zoom;
        // Keep the first candidate on ties, including artboard centers.
        if (score < (best?.score ?? double.infinity)) {
          best = (delta: delta, score: score, pos: candidate.pos);
        }
      }
    }
    return best;
  }

  final x = nearest(SnapAxis.x, probeWorld.left, probeWorld.right);
  final y = nearest(SnapAxis.y, probeWorld.top, probeWorld.bottom);
  final scoreX = x?.score ?? double.infinity;
  final scoreY = y?.score ?? double.infinity;
  final both = scoreX <= _dualAxisTolerancePx && scoreY <= _dualAxisTolerancePx;

  return (
    deltaWorld: Vec2(
      x != null && (both || scoreX <= scoreY) ? x.delta : 0,
      y != null && (both || scoreY < scoreX) ? y.delta : 0,
    ),
    guides: [
      if (x != null) Rect2D(x.pos, 0, x.pos, artboard.h),
      if (y != null) Rect2D(0, y.pos, artboard.w, y.pos),
    ],
  );
}
