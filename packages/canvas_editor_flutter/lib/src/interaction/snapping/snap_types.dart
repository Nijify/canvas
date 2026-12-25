// Path: packages/canvas_editor_flutter/lib/src/interaction/snapping/snap_types.dart
import 'package:canvas_core/canvas_core_runtime.dart' show Rect2D, Vec2;

enum SnapAxis { x, y }

/// A world-space coordinate to align against.
typedef SnapCandidate = ({SnapAxis axis, double pos});

/// Each guide spans the artboard from (left, top) to (right, bottom).
typedef SnapResult = ({Vec2 deltaWorld, List<Rect2D> guides});
