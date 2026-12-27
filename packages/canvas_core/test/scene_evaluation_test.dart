// Path: packages/canvas_core/test/scene_evaluation_test.dart
import 'package:canvas_core/canvas_core_runtime.dart';
import 'package:test/test.dart';

final class _FakeTextMeasurer implements TextMeasurer {
  @override
  Size2D measure({
    required String text,
    required String fontFamily,
    required int fontWeight,
    required double fontSize,
    required double letterSpacing,
  }) => Size2D(text.length * fontSize * 0.6, fontSize);
}

void main() {
  group('ResolvedScene', () {
    const scene = CanvasSceneDocument(
      backgroundFill: CanvasFill.none(),
      backgroundOpacity: 1,
    );
    final services = CoreServices(textMeasurer: _FakeTextMeasurer());

    test('passes through the original scene without a preparer', () {
      const input = ResolvedScene(scene);
      expect(input.prepare(services), same(scene));
    });

    test('snapshots sharing a scene can be prepared in reverse order', () {
      ResolvedScene resolve(double opacity) => ResolvedScene(
        scene,
        preparer: (source, _) => source.copyWith(backgroundOpacity: opacity),
      );

      final first = resolve(0.25);
      final second = resolve(0.75);
      expect(second.prepare(services).backgroundOpacity, 0.75);
      expect(first.prepare(services).backgroundOpacity, 0.25);
      expect(scene.backgroundOpacity, 1);
    });

    test('uses the original scene and current services once per call', () {
      final calls = <CoreServices>[];
      final input = ResolvedScene(
        scene,
        preparer: (source, current) {
          expect(source, same(scene));
          calls.add(current);
          return source.copyWith(backgroundOpacity: 0.5);
        },
      );
      final other = CoreServices(textMeasurer: _FakeTextMeasurer());

      expect(calls, isEmpty);
      input.prepare(services);
      input.prepare(other);
      expect(calls, [same(services), same(other)]);
    });

    test('pruning preserves preparation and leaves the source intact', () {
      final source = scene.copyWith(
        assets: const {
          'unused': CanvasImageAsset(
            sourceRef: 'asset:unused.png',
            intrinsicSize: Size2D(10, 10),
          ),
        },
      );
      final input = ResolvedScene(
        source,
        preparer: (trimmed, _) {
          expect(trimmed.assets, isEmpty);
          return trimmed.copyWith(backgroundOpacity: 0.5);
        },
      );

      final output = input.withoutUnusedImageAssets();
      expect(output.scene.assets, isEmpty);
      expect(output.prepare(services).backgroundOpacity, 0.5);
      expect(input.scene.assets, contains('unused'));
    });

    test('propagates preparation failures', () {
      final failure = StateError('Preparation failed');
      final input = ResolvedScene(scene, preparer: (_, _) => throw failure);
      expect(() => input.prepare(services), throwsA(same(failure)));
    });
  });

  test('evaluates the exact prepared scene and computes draw order', () {
    final services = CoreServices(textMeasurer: _FakeTextMeasurer());
    const preparedScene = CanvasSceneDocument(
      artboardSize: Size2D(300, 200),
      backgroundFill: CanvasFill.none(),
      backgroundOpacity: 0.75,
      children: <Node>[
        Node.text(
          id: 'label',
          text: 'Hi',
          fontFamily: 'Ahem',
          fontWeight: 400,
          fontSize: 20,
        ),
      ],
    );

    final evaluation = evaluateScene(preparedScene, services);

    expect(identical(evaluation.scene, preparedScene), isTrue);
    expect(evaluation.computed.drawList.map((item) => item.leafId), ['label']);
    expect(evaluation.contentBounds, isNull);
  });
}
