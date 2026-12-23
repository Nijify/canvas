import 'dart:math' as math;

// Path: packages/canvas_editor_flutter/test/canvas_editor_interactions_test.dart

import 'package:canvas_core/canvas_core_runtime.dart';
import 'package:canvas_editor_flutter/canvas_editor_flutter.dart';
import 'package:canvas_editor_flutter/src/presentation/viewport/editor_camera_controller.dart';
import 'package:canvas_editor_flutter/src/presentation/viewport/editor_camera_state.dart'
    show kEditorCameraMaxScale, kEditorCameraMinScale;
import 'package:canvas_editor_flutter/src/editor_api.dart';
import 'package:canvas_editor_flutter/src/editor_edits.dart';
import 'package:canvas_editor_flutter/src/editor_extensions.dart';
import 'package:canvas_editor_flutter/src/editor_surface_features.dart';
import 'package:canvas_editor_flutter/src/interaction/canvas_viewport_behavior.dart';
import 'package:canvas_editor_flutter/src/interaction/selection_controllers.dart';
import 'package:canvas_editor_flutter/src/interaction/geometry/editor_geometry_index.dart'
    show EditorGeometryIndex;
import 'package:canvas_editor_flutter/src/presentation/inspector/controls.dart'
    show InspectorTextField;
import 'package:canvas_editor_flutter/src/presentation/widgets/canvas_viewport.dart';
import 'package:canvas_editor_flutter/src/presentation/widgets/canvas_viewport_surface.dart';
import 'package:canvas_editor_flutter/src/presentation/widgets/editor_app_bar.dart';

import 'package:material_ui/material_ui.dart';
import 'package:flutter/foundation.dart'
    show TargetPlatform, defaultTargetPlatform;
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';

import 'editor_runtime_fakes.dart';

CanvasSceneDocument _fixtureScene() {
  return CanvasSceneDocument(
    artboardSize: const Size2D(300, 200),
    backgroundFill: const CanvasFill.none(),
    backgroundOpacity: 1.0,
    children: <Node>[
      Node.path(
        id: 'shape-1',
        xf: Affine2D.translation(40, 40),
        geometry: const RectSource(x: -40, y: -30, width: 80, height: 60),
        appearance: CanvasAppearance(
          foreground: const CanvasFill.solid(0xFF22C55E),
          stroke: CanvasStroke(color: 0xFF111111, width: 2),
        ),
      ),
    ],
  );
}

Node _textNode(String id, String text) => Node.text(
  id: id,
  xf: Affine2D.translation(10, 10),
  text: text,
  fontFamily: 'TestFont',
  fontWeight: 400,
  fontSize: 14,
  letterSpacing: 0,
  appearance: const CanvasAppearance(foreground: CanvasFill.solid(0xFF111111)),
);

Future<void> _historyShortcut(WidgetTester tester, {bool redo = false}) async {
  final modifier = defaultTargetPlatform == TargetPlatform.macOS
      ? LogicalKeyboardKey.metaLeft
      : LogicalKeyboardKey.controlLeft;
  await tester.sendKeyDownEvent(modifier);
  if (redo) await tester.sendKeyDownEvent(LogicalKeyboardKey.shiftLeft);
  await tester.sendKeyEvent(LogicalKeyboardKey.keyZ);
  if (redo) await tester.sendKeyUpEvent(LogicalKeyboardKey.shiftLeft);
  await tester.sendKeyUpEvent(modifier);
  await tester.pump();
}

CanvasSceneDocument _twoShapeScene() {
  final base = _fixtureScene();

  return base.copyWith(
    children: <Node>[
      ...base.children,
      Node.path(
        id: 'shape-2',
        xf: Affine2D.translation(180, 100),
        geometry: const RectSource(x: -30, y: -20, width: 60, height: 40),
        appearance: CanvasAppearance(
          foreground: const CanvasFill.solid(0xFF3B82F6),
          stroke: CanvasStroke(color: 0xFF111111, width: 2),
        ),
      ),
    ],
  );
}

CanvasSceneDocument _emptyGroupScene() {
  return const CanvasSceneDocument(
    artboardSize: Size2D(300, 200),
    backgroundFill: CanvasFill.none(),
    backgroundOpacity: 1.0,
    children: <Node>[Node.group(id: 'group-1', children: <Node>[])],
  );
}

final class _ForceShapeMoveBehavior extends CanvasViewportBehavior {
  const _ForceShapeMoveBehavior();

  @override
  CanvasDragStartIntent? resolveDragStartSelection(
    BuildContext context,
    CanvasViewportBehaviorContext ctx,
    CanvasHitTestResult hit,
    ScaleStartDetails details,
  ) {
    if (details.pointerCount != 1) {
      return const CanvasDragStartIntent.noMove();
    }

    return const CanvasDragStartIntent.move('shape-1');
  }
}

final class _ForceTargetMoveBehavior extends CanvasViewportBehavior {
  const _ForceTargetMoveBehavior(this.dragId);

  final ElementId dragId;

  @override
  CanvasDragStartIntent? resolveDragStartSelection(
    BuildContext context,
    CanvasViewportBehaviorContext ctx,
    CanvasHitTestResult hit,
    ScaleStartDetails details,
  ) {
    if (details.pointerCount != 1) {
      return const CanvasDragStartIntent.noMove();
    }

    return CanvasDragStartIntent.move(dragId);
  }
}

Future<
  ({
    EditorController controller,
    EditorCameraController camera,
    SelectionController selection,
  })
>
_pumpEditor(
  WidgetTester tester, {
  ValueChanged<CanvasSceneDocument>? onSceneChanged,
  CanvasSceneDocument? initialScene,
}) async {
  await tester.pumpWidget(
    MaterialApp(
      home: SizedBox.expand(
        child: CanvasSceneEditor(
          initialScene: initialScene ?? _fixtureScene(),
          resources: canvasRuntimeResourcesForTest(),
          onSceneChanged: onSceneChanged,
        ),
      ),
    ),
  );

  await tester.pumpAndSettle();

  final context = tester.element(find.byType(Scaffold).first);

  final viewportSurface = tester.widget<CanvasViewportSurface>(
    find.byType(CanvasViewportSurface).first,
  );

  return (
    controller: context.read<EditorController>(),
    camera: viewportSurface.camera,
    selection: Provider.of<SelectionController>(context, listen: false),
  );
}

Future<
  ({
    EditorController controller,
    EditorCameraController camera,
    SelectionController selection,
  })
>
_pumpResizableEditor(
  WidgetTester tester, {
  required ValueNotifier<Size> hostSize,
  CanvasSceneDocument? initialScene,
  List<EditorExtension<CanvasSceneDocument>> extensions = const [],
}) async {
  final scene = initialScene ?? _fixtureScene();

  await tester.pumpWidget(
    MaterialApp(
      home: Align(
        alignment: Alignment.topLeft,
        child: ValueListenableBuilder<Size>(
          valueListenable: hostSize,
          builder: (context, size, _) {
            return SizedBox(
              width: size.width,
              height: size.height,
              child: CanvasSceneEditor(
                initialScene: scene,
                resources: canvasRuntimeResourcesForTest(),
                extensions: extensions,
              ),
            );
          },
        ),
      ),
    ),
  );

  await tester.pumpAndSettle();

  final context = tester.element(find.byType(Scaffold).first);

  final viewportSurface = tester.widget<CanvasViewportSurface>(
    find.byType(CanvasViewportSurface).first,
  );

  return (
    controller: context.read<EditorController>(),
    camera: viewportSurface.camera,
    selection: Provider.of<SelectionController>(context, listen: false),
  );
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('tap selects an element and empty canvas clears selection', (
    tester,
  ) async {
    final editor = await _pumpEditor(tester);

    editor.camera.setPanZoom(newScale: 1.0, newPan: Offset.zero);

    await tester.pumpAndSettle();

    final render = editor.controller.render.value;

    final geometry = EditorGeometryIndex.fromComputed(render.computed);

    final bounds = geometry.layoutBoundsWorldById['shape-1']!;

    final center = Vec2(
      (bounds.left + bounds.right) / 2,
      (bounds.top + bounds.bottom) / 2,
    );

    final viewportBox = tester.renderObject<RenderBox>(
      find.byType(CanvasViewport),
    );

    final shapeCenterInViewport = Offset(center.x, center.y);

    expect(viewportBox.size.contains(shapeCenterInViewport), isTrue);

    await tester.tapAt(viewportBox.localToGlobal(shapeCenterInViewport));

    await tester.pump();

    expect(editor.selection.value, 'shape-1');

    await tester.tapAt(viewportBox.localToGlobal(const Offset(280, 180)));

    await tester.pump();

    expect(editor.selection.value, isNull);
  });

  testWidgets('Ctrl and Meta clicks replace selection instead of adding', (
    tester,
  ) async {
    final hostSize = ValueNotifier<Size>(const Size(1400, 900));
    addTearDown(hostSize.dispose);

    final editor = await _pumpResizableEditor(
      tester,
      hostSize: hostSize,
      initialScene: _twoShapeScene(),
    );

    editor.camera.setPanZoom(newScale: 1.0, newPan: Offset.zero);
    await tester.pumpAndSettle();

    final render = editor.controller.render.value;
    final geometry = EditorGeometryIndex.fromComputed(render.computed);

    Offset centerOf(ElementId id) {
      final bounds = geometry.layoutBoundsWorldById[id]!;

      return Offset(
        (bounds.left + bounds.right) * 0.5,
        (bounds.top + bounds.bottom) * 0.5,
      );
    }

    final viewportBox = tester.renderObject<RenderBox>(
      find.byType(CanvasViewport).first,
    );

    await tester.tapAt(viewportBox.localToGlobal(centerOf('shape-1')));
    await tester.pump();

    expect(editor.selection.value, 'shape-1');

    await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);

    await tester.tapAt(viewportBox.localToGlobal(centerOf('shape-2')));

    await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
    await tester.pump();

    expect(editor.selection.value, 'shape-2');

    await tester.sendKeyDownEvent(LogicalKeyboardKey.metaLeft);

    await tester.tapAt(viewportBox.localToGlobal(centerOf('shape-1')));

    await tester.sendKeyUpEvent(LogicalKeyboardKey.metaLeft);
    await tester.pump();

    expect(editor.selection.value, 'shape-1');
  });

  testWidgets(
    'explicit drag target remains authoritative when selection changes',
    (tester) async {
      final hostSize = ValueNotifier<Size>(const Size(1400, 900));
      addTearDown(hostSize.dispose);

      final editor = await _pumpResizableEditor(
        tester,
        hostSize: hostSize,
        initialScene: _twoShapeScene(),
        extensions: const <EditorExtension<CanvasSceneDocument>>[
          StaticEditorExtension<CanvasSceneDocument>(
            surfaceFeatures: EditorSurfaceFeatures(
              viewportBehavior: _ForceTargetMoveBehavior('shape-2'),
            ),
          ),
        ],
      );

      editor.camera.setPanZoom(newScale: 1.0, newPan: Offset.zero);

      await tester.pumpAndSettle();

      final shape1Before = findById(
        editor.controller.document.value,
        'shape-1',
      )!.xf.transformPoint(Vec2.zero);

      final shape2Before = findById(
        editor.controller.document.value,
        'shape-2',
      )!.xf.transformPoint(Vec2.zero);

      final geometry = EditorGeometryIndex.fromComputed(
        editor.controller.render.value.computed,
      );

      final shape1Bounds = geometry.layoutBoundsWorldById['shape-1']!;

      final shape1Center = Offset(
        (shape1Bounds.left + shape1Bounds.right) * 0.5,
        (shape1Bounds.top + shape1Bounds.bottom) * 0.5,
      );

      final viewportBox = tester.renderObject<RenderBox>(
        find.byType(CanvasViewport).first,
      );

      final gesture = await tester.startGesture(
        viewportBox.localToGlobal(shape1Center),
      );

      await tester.pump();

      // Let Flutter establish the scale gesture.
      await gesture.moveBy(const Offset(30, 0));
      await tester.pump();

      // Change selection while shape-2 remains the explicit drag target.
      editor.selection.selectItem('shape-1');
      await tester.pump();

      await gesture.moveBy(const Offset(60, 0));
      await tester.pump();

      final shape1After = findById(
        editor.controller.document.value,
        'shape-1',
      )!.xf.transformPoint(Vec2.zero);

      final shape2After = findById(
        editor.controller.document.value,
        'shape-2',
      )!.xf.transformPoint(Vec2.zero);

      expect(editor.selection.value, 'shape-1');

      // Selection must never redirect the active drag.
      expect(shape1After, shape1Before);
      expect(shape2After, isNot(shape2Before));

      await gesture.up();
      await tester.pumpAndSettle();

      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'drag stops when its explicit target disappears without redirecting',
    (tester) async {
      final hostSize = ValueNotifier<Size>(const Size(1400, 900));
      addTearDown(hostSize.dispose);

      final editor = await _pumpResizableEditor(
        tester,
        hostSize: hostSize,
        initialScene: _twoShapeScene(),
        extensions: const <EditorExtension<CanvasSceneDocument>>[
          StaticEditorExtension<CanvasSceneDocument>(
            surfaceFeatures: EditorSurfaceFeatures(
              viewportBehavior: _ForceTargetMoveBehavior('shape-2'),
            ),
          ),
        ],
      );

      editor.camera.setPanZoom(newScale: 1.0, newPan: Offset.zero);

      editor.selection.selectItem('shape-1');

      await tester.pumpAndSettle();

      final shape1Before = findById(
        editor.controller.document.value,
        'shape-1',
      )!.xf.transformPoint(Vec2.zero);

      final geometry = EditorGeometryIndex.fromComputed(
        editor.controller.render.value.computed,
      );

      final shape1Bounds = geometry.layoutBoundsWorldById['shape-1']!;

      final shape1Center = Offset(
        (shape1Bounds.left + shape1Bounds.right) * 0.5,
        (shape1Bounds.top + shape1Bounds.bottom) * 0.5,
      );

      final viewportBox = tester.renderObject<RenderBox>(
        find.byType(CanvasViewport).first,
      );

      final gesture = await tester.startGesture(
        viewportBox.localToGlobal(shape1Center),
      );

      await tester.pump();

      // Establish the gesture with shape-2 as the explicit movement target.
      await gesture.moveBy(const Offset(30, 0));
      await tester.pump();

      editor.controller.applyEdit(EditorEdits.deleteSubtree('shape-2'));

      await tester.pumpAndSettle();

      expect(findById(editor.controller.document.value, 'shape-2'), isNull);

      // A different valid selection still exists.
      expect(editor.selection.value, 'shape-1');

      await gesture.moveBy(const Offset(60, 0));
      await tester.pump();

      final shape1After = findById(
        editor.controller.document.value,
        'shape-1',
      )!.xf.transformPoint(Vec2.zero);

      // Losing the drag target must end movement, not redirect it to selection.
      expect(shape1After, shape1Before);

      await gesture.up();
      await tester.pumpAndSettle();

      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('rejected drag updates clear snap guides', (tester) async {
    final hostSize = ValueNotifier<Size>(const Size(1400, 900));
    addTearDown(hostSize.dispose);
    final scene = _twoShapeScene();
    final editor = await _pumpResizableEditor(
      tester,
      hostSize: hostSize,
      initialScene: scene.copyWith(
        children: [Node.group(id: 'parent', children: scene.children)],
      ),
      extensions: const [
        StaticEditorExtension<CanvasSceneDocument>(
          surfaceFeatures: EditorSurfaceFeatures(
            viewportBehavior: _ForceTargetMoveBehavior('shape-2'),
          ),
        ),
      ],
    );
    editor.camera.setPanZoom(newScale: 1, newPan: Offset.zero);
    await tester.pumpAndSettle();

    final viewport = find.byType(CanvasViewport);
    final guides = find.descendant(
      of: viewport,
      matching: find.byType(CustomPaint),
    ).last;
    final gesture = await tester.startGesture(
      tester.getTopLeft(viewport) + const Offset(180, 100),
    );
    await gesture.moveBy(const Offset(-30, 0));
    await tester.pump();
    await gesture.moveBy(const Offset(-45, 0));
    await tester.pump();

    // The dragged shape is aligned with the horizontal artboard center.
    expect(guides, paints..line());
    final controller = editor.controller;
    final local = findById(controller.document.value, 'shape-2')!.xf;

    // Changing the parent invalidates the gesture's original coordinate frame.
    controller.updateTransform('parent', Affine2D.translation(0, 20));
    await tester.pump();
    await gesture.moveBy(const Offset(-10, 0));
    await tester.pump();
    expect(findById(controller.document.value, 'shape-2')!.xf, local);
    expect(guides, isNot(paints..line()));

    await gesture.up();
    await tester.pumpAndSettle();
  });

  testWidgets('drag uses raw delta when rendered bounds are unavailable', (
    tester,
  ) async {
    final hostSize = ValueNotifier<Size>(const Size(1400, 900));
    addTearDown(hostSize.dispose);

    final editor = await _pumpResizableEditor(
      tester,
      hostSize: hostSize,
      initialScene: _emptyGroupScene(),
      extensions: const <EditorExtension<CanvasSceneDocument>>[
        StaticEditorExtension<CanvasSceneDocument>(
          surfaceFeatures: EditorSurfaceFeatures(
            viewportBehavior: _ForceTargetMoveBehavior('group-1'),
          ),
        ),
      ],
    );

    editor.camera.setPanZoom(newScale: 1.0, newPan: Offset.zero);

    await tester.pumpAndSettle();

    final geometry = EditorGeometryIndex.fromComputed(
      editor.controller.render.value.computed,
    );

    // An empty group has no descendant-derived interaction bounds.
    expect(geometry.layoutBoundsWorldById['group-1'], isNull);

    final before = findById(
      editor.controller.document.value,
      'group-1',
    )!.xf.transformPoint(Vec2.zero);

    final viewportBox = tester.renderObject<RenderBox>(
      find.byType(CanvasViewport).first,
    );

    final gesture = await tester.startGesture(
      viewportBox.localToGlobal(
        Offset(viewportBox.size.width * 0.5, viewportBox.size.height * 0.5),
      ),
    );

    await tester.pump();

    // Establish the gesture.
    await gesture.moveBy(const Offset(30, 0));
    await tester.pump();

    // With no snapping bounds, this must still apply the raw world delta.
    await gesture.moveBy(const Offset(60, 0));
    await tester.pump();

    final after = findById(
      editor.controller.document.value,
      'group-1',
    )!.xf.transformPoint(Vec2.zero);

    expect(after, isNot(before));

    await gesture.up();
    await tester.pumpAndSettle();

    expect(tester.takeException(), isNull);
  });

  testWidgets('arrangement shortcuts act on the current selection', (
    tester,
  ) async {
    final scene = _twoShapeScene();
    final editor = await _pumpEditor(
      tester,
      initialScene: scene.copyWith(
        children: [...scene.children, _textNode('label', 'Label')],
      ),
    );

    Future<void> press(LogicalKeyboardKey key, {bool shift = false}) async {
      await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
      if (shift) await tester.sendKeyDownEvent(LogicalKeyboardKey.shiftLeft);
      await tester.sendKeyEvent(key);
      if (shift) await tester.sendKeyUpEvent(LogicalKeyboardKey.shiftLeft);
      await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
      await tester.pump();
    }

    Iterable<String> order() =>
        editor.controller.document.value.children.map((node) => node.id);

    await press(LogicalKeyboardKey.bracketRight);
    expect(editor.controller.canUndo.value, isFalse);

    editor.selection.selectItem('shape-1');
    await press(LogicalKeyboardKey.bracketRight);
    expect(order(), ['shape-2', 'shape-1', 'label']);
    await press(LogicalKeyboardKey.bracketLeft);
    expect(order(), ['shape-1', 'shape-2', 'label']);

    editor.selection.selectItem('label');
    await press(LogicalKeyboardKey.bracketLeft, shift: true);
    expect(order(), ['label', 'shape-1', 'shape-2']);
    await press(LogicalKeyboardKey.bracketRight, shift: true);
    expect(order(), ['shape-1', 'shape-2', 'label']);
    await _historyShortcut(tester);
    expect(order(), ['label', 'shape-1', 'shape-2']);
  });

  testWidgets('keyboard shortcuts route to undo and redo', (tester) async {
    final editor = await _pumpEditor(tester);
    editor.controller.applyEdit(
      EditorEdits.addNode(_textNode('text-2', 'Undo me')),
    );
    expect(editor.controller.canUndo.value, isTrue);

    await _historyShortcut(tester);
    expect(editor.controller.canRedo.value, isTrue);

    await _historyShortcut(tester, redo: true);
    expect(editor.controller.canUndo.value, isTrue);
  });

  testWidgets(
    'text shortcuts stay local until focus returns to the canvas',
    (tester) async {
      final editor = await _pumpEditor(
        tester,
        initialScene: _fixtureScene().copyWith(
          children: [_textNode('a', 'Original')],
        ),
      );
      editor.selection.selectItem('a');
      await tester.pump();

      final field = find.byType(InspectorTextField);
      String text() {
        final node = editor.controller.document.value.children.single;
        return (node as TextNode).text;
      }

      // Allow Flutter to record the initial value before starting to type.
      await tester.tap(field);
      await tester.pump();
      await tester.pump(const Duration(seconds: 1));
      await tester.enterText(field, 'Draft');
      expect(text(), 'Draft');

      // Undo while the document edit session is still open.
      await _historyShortcut(tester);
      expect(text(), 'Original');
      await tester.pump(const Duration(seconds: 1));
      expect(editor.controller.canUndo.value, isFalse);

      await tester.enterText(field, 'Final');
      await tester.pump(const Duration(seconds: 1));
      await _historyShortcut(tester);
      expect(text(), 'Original');
      expect(editor.controller.canRedo.value, isFalse);
      await _historyShortcut(tester, redo: true);
      expect(text(), 'Final');

      Focus.of(tester.element(find.byType(Scaffold).first)).requestFocus();
      await tester.pump();
      await _historyShortcut(tester);
      expect(text(), 'Original');
      expect(editor.controller.canRedo.value, isTrue);
    },
    variant: TargetPlatformVariant.desktop(),
  );

  testWidgets('switching text elements starts a fresh local history', (
    tester,
  ) async {
    final editor = await _pumpEditor(
      tester,
      initialScene: _fixtureScene().copyWith(
        children: [_textNode('a', 'First'), _textNode('b', 'Second')],
      ),
    );
    final field = find.byType(InspectorTextField);
    editor.selection.selectItem('a');
    await tester.pump();
    await tester.enterText(field, 'Edited');
    expect(editor.controller.canUndo.value, isFalse);

    // Replacing a focused field must close its pending edit during this frame.
    editor.selection.selectItem('b');
    await tester.pump();
    expect(editor.controller.canUndo.value, isTrue);
    await tester.showKeyboard(field);
    expect(
      find.descendant(of: field, matching: find.text('Second')),
      findsOneWidget,
    );
    await tester.pump(const Duration(seconds: 1));
    await _historyShortcut(tester);

    final scene = editor.controller.document.value;
    expect((findById(scene, 'a') as TextNode).text, 'Edited');
    expect((findById(scene, 'b') as TextNode).text, 'Second');
    expect(editor.controller.canUndo.value, isTrue);
  });

  for (final rotate in [true, false]) {
    final action = rotate ? 'rotation' : 'corner scaling';
    testWidgets('$action preserves affine placement under a sheared parent', (
      tester,
    ) async {
      const id = 'affine-shape';
      final parent = Affine2D(1.2, 0.2, 0.35, 0.9, 130, 105);
      final local = Affine2D(-1, 0.15, 0.3, 1, 0, 0);
      final initialWorld = parent * local;
      final editor = await _pumpEditor(
        tester,
        initialScene: _fixtureScene().copyWith(
          children: [
            Node.group(
              id: 'parent',
              xf: parent,
              children: [
                Node.path(
                  id: id,
                  xf: local,
                  geometry: const RectSource(
                    x: -30,
                    y: -20,
                    width: 60,
                    height: 40,
                  ),
                  appearance: const CanvasAppearance(),
                ),
              ],
            ),
          ],
        ),
      );
      editor.camera.setPanZoom(newScale: 1, newPan: Offset.zero);
      editor.selection.selectItem(id);
      await tester.pumpAndSettle();

      final handle = find.byKey(
        ValueKey(rotate ? 'canvas-rotate-handle' : 'canvas-scale-handle-0'),
      );
      final start = tester.getCenter(handle);
      final viewport = tester.renderObject<RenderBox>(
        find.byType(CanvasViewport),
      );
      final anchor = initialWorld.transformPoint(
        rotate ? Vec2.zero : const Vec2(30, 20),
      );
      final screenAnchor = viewport.localToGlobal(Offset(anchor.x, anchor.y));
      final radius = start - screenAnchor;
      final end =
          screenAnchor +
          (rotate ? Offset(-radius.dy, radius.dx) : radius * 1.5);

      final gesture = await tester.startGesture(start);
      await gesture.moveTo(Offset.lerp(start, end, 0.5)!);
      await tester.pump();
      await gesture.moveTo(end);
      await tester.pump();
      await gesture.up();
      await tester.pumpAndSettle();

      final delta = rotate
          ? Affine2D.rotation(math.pi / 2)
          : Affine2D.scale(1.5);
      final expected = affineAround(anchor, delta) * initialWorld;
      final actual = editor.controller.render.value.computed.worldById[id]!;
      for (final (index, value) in actual.toJson().indexed) {
        expect(value, closeTo(expected.toJson()[index], 1e-8));
      }

      editor.controller.undo();
      await tester.pumpAndSettle();
      expect(findById(editor.controller.document.value, id)!.xf, local);
      expect(editor.controller.canUndo.value, isFalse);
      editor.controller.redo();
      await tester.pumpAndSettle();
      expect(editor.controller.render.value.computed.worldById[id], actual);
    });
  }

  testWidgets('resize updates rendered element bounds', (tester) async {
    final editor = await _pumpEditor(tester);

    final renderBefore = editor.controller.render.value;

    final geometryBefore = EditorGeometryIndex.fromComputed(
      renderBefore.computed,
    );

    final boundsBefore = geometryBefore.layoutBoundsWorldById['shape-1']!;

    final nodeBefore = findById(editor.controller.document.value, 'shape-1')!;

    final endSession = editor.controller.beginEditSession();

    try {
      editor.controller.updateTransform(
        'shape-1',
        affineAround(
              nodeBefore.xf.transformPoint(Vec2.zero),
              Affine2D.scale(1.25),
            ) *
            findById(editor.controller.document.value, 'shape-1')!.xf,
      );
    } finally {
      endSession();
    }

    await tester.pumpAndSettle();

    final renderAfter = editor.controller.render.value;

    final geometryAfter = EditorGeometryIndex.fromComputed(
      renderAfter.computed,
    );

    final boundsAfter = geometryAfter.layoutBoundsWorldById['shape-1']!;

    expect(boundsAfter.width, greaterThan(boundsBefore.width));
  });

  testWidgets('canvas viewport fills its measured layout slot', (tester) async {
    final hostSize = ValueNotifier<Size>(const Size(1400, 900));
    addTearDown(hostSize.dispose);

    final editor = await _pumpResizableEditor(tester, hostSize: hostSize);

    final viewportFinder = find.byType(CanvasViewport).first;

    final viewport = tester.widget<CanvasViewport>(viewportFinder);
    final renderBox = tester.renderObject<RenderBox>(viewportFinder);

    // Camera planning and the actual interactive viewport must use the same
    // rectangle.
    expect(renderBox.size.width, closeTo(viewport.viewportPx.width, 0.001));
    expect(renderBox.size.height, closeTo(viewport.viewportPx.height, 0.001));

    // Initial fitting must center the artboard within the real viewport.
    final camera = editor.camera.value;
    final artboard = editor.controller.render.value.scene.artboardSize;

    final artboardCenterOnScreen = Offset(
      artboard.w * 0.5 * camera.scale + camera.pan.dx,
      artboard.h * 0.5 * camera.scale + camera.pan.dy,
    );

    final actualViewportCenter = Offset(
      renderBox.size.width * 0.5,
      renderBox.size.height * 0.5,
    );

    _expectOffsetCloseTo(artboardCenterOnScreen, actualViewportCenter);
  });

  testWidgets('viewport resize refits before camera interaction', (
    tester,
  ) async {
    final hostSize = ValueNotifier<Size>(const Size(1400, 900));
    addTearDown(hostSize.dispose);

    final editor = await _pumpResizableEditor(tester, hostSize: hostSize);

    expect(editor.camera.value.userInteracted, isFalse);

    hostSize.value = const Size(1300, 820);
    await tester.pumpAndSettle();

    final viewport = tester.widget<CanvasViewport>(
      find.byType(CanvasViewport).first,
    );

    final expected = _expectedPaddedArtboardFit(
      viewportPx: viewport.viewportPx,
      artboard: _fixtureScene().artboardSize,
    );

    expect(editor.camera.value.userInteracted, isFalse);
    expect(editor.camera.value.scale, closeTo(expected.scale, 0.0000001));
    _expectOffsetCloseTo(editor.camera.value.pan, expected.pan);

    expect(editor.camera.value.viewportW, viewport.viewportPx.width);
    expect(editor.camera.value.viewportH, viewport.viewportPx.height);
  });

  testWidgets(
    'viewport resize preserves viewed center after camera interaction',
    (tester) async {
      final hostSize = ValueNotifier<Size>(const Size(1400, 900));
      addTearDown(hostSize.dispose);

      final editor = await _pumpResizableEditor(tester, hostSize: hostSize);

      final initialViewport = tester.widget<CanvasViewport>(
        find.byType(CanvasViewport).first,
      );

      const userScale = 1.25;
      const userPan = Offset(-110, 75);

      editor.camera.setPanZoom(newScale: userScale, newPan: userPan);

      await tester.pump();

      final oldCenter = Offset(
        initialViewport.viewportPx.width / 2,
        initialViewport.viewportPx.height / 2,
      );

      final worldAtOldCenter = (oldCenter - userPan) / userScale;

      hostSize.value = const Size(1300, 820);
      await tester.pumpAndSettle();

      final resizedViewport = tester.widget<CanvasViewport>(
        find.byType(CanvasViewport).first,
      );

      final newCenter = Offset(
        resizedViewport.viewportPx.width / 2,
        resizedViewport.viewportPx.height / 2,
      );

      final expectedPan = newCenter - worldAtOldCenter * userScale;

      expect(editor.camera.value.userInteracted, isTrue);
      expect(editor.camera.value.scale, userScale);

      _expectOffsetCloseTo(editor.camera.value.pan, expectedPan);
    },
  );

  testWidgets(
    'artboard size change resynchronizes camera without viewport resize',
    (tester) async {
      final hostSize = ValueNotifier<Size>(const Size(1400, 900));
      addTearDown(hostSize.dispose);

      final editor = await _pumpResizableEditor(tester, hostSize: hostSize);

      const nextArtboard = Size2D(600, 400);

      editor.controller.applyEdit(
        (scene) =>
            EditorEditResult(scene: scene.copyWith(artboardSize: nextArtboard)),
      );

      await tester.pumpAndSettle();

      final viewport = tester.widget<CanvasViewport>(
        find.byType(CanvasViewport).first,
      );

      final expected = _expectedPaddedArtboardFit(
        viewportPx: viewport.viewportPx,
        artboard: nextArtboard,
      );

      expect(editor.camera.value.artboardW, nextArtboard.w);
      expect(editor.camera.value.artboardH, nextArtboard.h);

      expect(editor.camera.value.scale, closeTo(expected.scale, 0.0000001));

      _expectOffsetCloseTo(editor.camera.value.pan, expected.pan);
    },
  );

  testWidgets('local editor width controls toolbar and docked layout', (
    tester,
  ) async {
    tester.view.devicePixelRatio = 1.0;
    tester.view.physicalSize = const Size(1600, 1000);

    addTearDown(() {
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
    });

    final hostSize = ValueNotifier<Size>(const Size(480, 700));
    addTearDown(hostSize.dispose);

    await _pumpResizableEditor(tester, hostSize: hostSize);

    // The outer browser/test view is wide, but the editor itself is narrow.
    var appBar = tester.widget<EditorAppBar>(find.byType(EditorAppBar));

    expect(appBar.state.compact, isTrue);

    var viewport = tester.widget<CanvasViewport>(
      find.byType(CanvasViewport).first,
    );

    // Narrow layout gives the canvas the full editor width.
    expect(viewport.viewportPx.width, closeTo(480.0, 0.001));

    hostSize.value = const Size(1200, 700);
    await tester.pumpAndSettle();

    appBar = tester.widget<EditorAppBar>(find.byType(EditorAppBar));

    expect(appBar.state.compact, isFalse);

    viewport = tester.widget<CanvasViewport>(find.byType(CanvasViewport).first);

    // Wide standalone layout:
    // 1200 - 320 layers - 320 inspector = 560 canvas.
    expect(viewport.viewportPx.width, closeTo(560.0, 0.001));
  });

  testWidgets(
    'viewport resize during object drag does not move the document spuriously',
    (tester) async {
      final hostSize = ValueNotifier<Size>(const Size(1400, 900));
      addTearDown(hostSize.dispose);

      final editor = await _pumpResizableEditor(
        tester,
        hostSize: hostSize,
        extensions: const [
          StaticEditorExtension<CanvasSceneDocument>(
            surfaceFeatures: EditorSurfaceFeatures(
              viewportBehavior: _ForceShapeMoveBehavior(),
            ),
          ),
        ],
      );

      final viewportBox = tester.renderObject<RenderBox>(
        find.byType(CanvasViewport).first,
      );

      final gesture = await tester.startGesture(
        viewportBox.localToGlobal(
          Offset(viewportBox.size.width / 2, viewportBox.size.height / 2),
        ),
      );

      await tester.pump();

      final beforeDrag = findById(
        editor.controller.document.value,
        'shape-1',
      )!.xf.transformPoint(Vec2.zero);

      // First movement lets Flutter's scale recognizer establish the gesture.
      await gesture.moveBy(const Offset(30, 0));
      await tester.pump();

      // This update must run through the active object-move path.
      await gesture.moveBy(const Offset(60, 0));
      await tester.pump();

      final afterFirstMove = findById(
        editor.controller.document.value,
        'shape-1',
      )!.xf.transformPoint(Vec2.zero);

      expect(afterFirstMove, isNot(beforeDrag));

      // Resize while the pointer is still down.
      hostSize.value = const Size(1300, 820);
      await tester.pumpAndSettle();

      final afterResize = findById(
        editor.controller.document.value,
        'shape-1',
      )!.xf.transformPoint(Vec2.zero);

      // Layout/camera synchronization itself must never move the document.
      expect(afterResize, afterFirstMove);

      // Use a tiny post-resize pointer movement. A correctly rebased/screen-space
      // drag should produce only a tiny world-space movement. The old implementation
      // produces a large jump because the camera transform changed underneath the
      // stored canvas-space anchor.
      await gesture.moveBy(const Offset(1, 0));
      await tester.pump();

      final afterFurtherPointerMove = findById(
        editor.controller.document.value,
        'shape-1',
      )!.xf.transformPoint(Vec2.zero);

      final postResizeDelta = afterFurtherPointerMove - afterResize;

      expect(postResizeDelta.x.abs(), lessThan(5.0));
      expect(postResizeDelta.y.abs(), lessThan(5.0));

      await gesture.up();
      await tester.pumpAndSettle();

      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('first CanvasViewport build receives the fitted camera state', (
    tester,
  ) async {
    final scene = _fixtureScene();

    await tester.pumpWidget(
      MaterialApp(
        home: SizedBox.expand(
          child: CanvasSceneEditor(
            initialScene: scene,
            resources: canvasRuntimeResourcesForTest(),
          ),
        ),
      ),
    );

    // Deliberately do not call pumpAndSettle().
    //
    // This checks the first rendered editor frame: LayoutBuilder reports the
    // viewport size, CanvasEditorSurface synchronizes the camera immediately,
    // and CanvasViewport must receive that fitted state in the same frame.
    final viewportSurface = tester.widget<CanvasViewportSurface>(
      find.byType(CanvasViewportSurface).first,
    );

    final camera = viewportSurface.camera;

    final viewport = tester.widget<CanvasViewport>(
      find.byType(CanvasViewport).first,
    );

    final expected = _expectedPaddedArtboardFit(
      viewportPx: viewport.viewportPx,
      artboard: scene.artboardSize,
    );

    expect(camera.value.viewportW, viewport.viewportPx.width);
    expect(camera.value.viewportH, viewport.viewportPx.height);
    expect(camera.value.artboardW, scene.artboardSize.w);
    expect(camera.value.artboardH, scene.artboardSize.h);
    expect(camera.value.userInteracted, isFalse);

    expect(camera.value.scale, closeTo(expected.scale, 0.0000001));
    _expectOffsetCloseTo(camera.value.pan, expected.pan);

    // The actual first CanvasViewport widget must receive precisely the same
    // already-fitted transform as the controller.
    expect(viewport.scale, closeTo(camera.value.scale, 0.0000001));
    _expectOffsetCloseTo(viewport.pan, camera.value.pan);
  });

  testWidgets(
    'CanvasSceneEditor emits the edited base scene as CanvasSceneDocument',
    (tester) async {
      final emittedScenes = <CanvasSceneDocument>[];

      final editor = await _pumpEditor(
        tester,
        onSceneChanged: emittedScenes.add,
      );

      // Ignore any lifecycle work completed while the editor was first pumped.
      // The assertion below is only about the explicit edit made in this test.
      emittedScenes.clear();

      editor.controller.applyEdit(
        EditorEdits.addNode(_textNode('callback-text', 'Callback test')),
      );

      await tester.pumpAndSettle();

      expect(emittedScenes, hasLength(1));

      final emittedScene = emittedScenes.single;
      final currentBaseScene = editor.controller.document.value;

      expect(emittedScene, isA<CanvasSceneDocument>());
      expect(
        emittedScene.children.map((node) => node.id),
        containsAll(<String>['shape-1', 'callback-text']),
      );

      // The callback must emit the editable/base scene, not a render snapshot
      // and not serialized JSON.
      expect(emittedScene, currentBaseScene);
    },
  );
}

({double scale, Offset pan}) _expectedPaddedArtboardFit({
  required Size viewportPx,
  required Size2D artboard,
  double paddingPx = 24.0,
}) {
  final targetW = math.max(1.0, viewportPx.width - paddingPx * 2);
  final targetH = math.max(1.0, viewportPx.height - paddingPx * 2);

  final scale = math
      .min(targetW / artboard.w, targetH / artboard.h)
      .clamp(kEditorCameraMinScale, kEditorCameraMaxScale)
      .toDouble();

  return (
    scale: scale,
    pan: Offset(
      paddingPx + (targetW - artboard.w * scale) / 2,
      paddingPx + (targetH - artboard.h * scale) / 2,
    ),
  );
}

void _expectOffsetCloseTo(
  Offset actual,
  Offset expected, {
  double precision = 0.0000001,
}) {
  expect(actual.dx, closeTo(expected.dx, precision));
  expect(actual.dy, closeTo(expected.dy, precision));
}
