// Path: packages/canvas_editor_flutter/lib/src/interaction/snapping/keylines.dart
import 'package:canvas_core/canvas_core_runtime.dart' show Rect2D, Size2D;
import 'package:canvas_editor_flutter/src/interaction/snapping/snap_types.dart';

List<SnapCandidate> artboardKeylines(Size2D size) => [
  (axis: SnapAxis.x, pos: size.w * 0.5),
  (axis: SnapAxis.y, pos: size.h * 0.5),
];

List<SnapCandidate> rectKeylines(Rect2D rect) => [
  (axis: SnapAxis.x, pos: (rect.left + rect.right) * 0.5),
  (axis: SnapAxis.y, pos: (rect.top + rect.bottom) * 0.5),
  (axis: SnapAxis.x, pos: rect.left),
  (axis: SnapAxis.x, pos: rect.right),
  (axis: SnapAxis.y, pos: rect.top),
  (axis: SnapAxis.y, pos: rect.bottom),
];
