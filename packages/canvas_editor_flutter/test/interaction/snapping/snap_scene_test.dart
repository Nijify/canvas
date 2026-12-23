// Path: packages/canvas_editor_flutter/test/interaction/snapping/snap_scene_test.dart

import 'package:canvas_core/canvas_core_runtime.dart';
import 'package:canvas_editor_flutter/src/interaction/snapping/snap_scene.dart'
    show snapScene;
import 'package:canvas_editor_flutter/src/interaction/snapping/snap_types.dart';
import 'package:canvas_editor_flutter/src/interaction/geometry/editor_geometry_index.dart';
import 'package:flutter_test/flutter_test.dart';

class _FakeTextMeasurer implements TextMeasurer {
  @override
  Size2D measure({
    required String text,
    required String fontFamily,
    required int fontWeight,
    required double fontSize,
    required double letterSpacing,
  }) {
    return const Size2D(0, 0);
  }
}

SnapResult _snap(
  Rect2D probe, {
  double zoom = 1,
  List<Node> children = const [],
  Set<ElementId> ignoreIds = const {},
}) {
  final scene = CanvasSceneDocument(
    artboardSize: const Size2D(200, 200),
    backgroundFill: const CanvasFill.none(),
    backgroundOpacity: 1,
    children: children,
  );
  final services = CoreServices(textMeasurer: _FakeTextMeasurer());
  final computed = computeScene(scene, services);
  return snapScene(
    artboard: scene.artboardSize,
    computed: computed,
    geometry: EditorGeometryIndex.fromComputed(computed),
    probeWorld: probe,
    zoom: zoom,
    ignoreIds: ignoreIds,
  );
}

void main() {
  test('both close axes move to the artboard center', () {
    final result = _snap(const Rect2D(79, 82, 99, 102));
    expect(result.deltaWorld, const Vec2(1, -2));
    expect(result.guides, const [
      Rect2D(100, 0, 100, 200),
      Rect2D(0, 100, 200, 100),
    ]);
  });

  test('shows both guides but moves just the nearer axis', () {
    final result = _snap(const Rect2D(76, 78, 96, 98));
    expect(result.deltaWorld, const Vec2(0, 2));
    expect(result.guides, hasLength(2));

    final tie = _snap(const Rect2D(76, 76, 96, 96));
    expect(tie.deltaWorld, const Vec2(4, 0));
    expect(tie.guides, orderedEquals(result.guides));
  });

  test('six screen pixels is the inclusive limit at any zoom', () {
    for (final zoom in [0.5, 1.0, 2.0]) {
      final gap = 6 / zoom;
      final near = _snap(Rect2D(30, 20, 100 - gap, 40), zoom: zoom);
      expect(near.deltaWorld, Vec2(gap, 0));
      final far = _snap(Rect2D(30, 20, 99 - gap, 40), zoom: zoom);
      expect(far.deltaWorld, Vec2.zero);
      expect(far.guides, isEmpty);
    }
  });

  test('aligns to object edges and centers and ignores dragged subtrees', () {
    const children = [
      Node.group(
        id: 'group',
        children: [
          Node.path(
            id: 'shape',
            geometry: RectSource(x: 40, y: 30, width: 20, height: 20),
          ),
        ],
      ),
    ];
    const probe = Rect2D(19, 15, 39, 39);
    final result = _snap(probe, children: children);
    expect(result.deltaWorld, const Vec2(1, 1));
    expect(result.guides, const [
      Rect2D(40, 0, 40, 200),
      Rect2D(0, 40, 200, 40),
    ]);

    for (final id in ['group', 'shape']) {
      final ignored = _snap(probe, children: children, ignoreIds: {id});
      expect(ignored.deltaWorld, Vec2.zero);
      expect(ignored.guides, isEmpty);
    }
  });
}
