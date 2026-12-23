// Path: packages/canvas_renderer_flutter/test/flutter_image_pool_test.dart

import 'dart:async';
import 'dart:ui' as ui;

import 'package:canvas_core/canvas_core_runtime.dart';
import 'package:canvas_renderer_flutter/canvas_renderer_flutter.dart';
import 'package:flutter_test/flutter_test.dart';

const _testImageSize = Size2D(800, 600);

CanvasSceneDocument _sceneWithImages(
  List<String> sourceRefs, {
  List<Size2D>? intrinsicSizes,
}) {
  return CanvasSceneDocument(
    artboardSize: const Size2D(300, 200),
    backgroundFill: const CanvasFill.none(),
    backgroundOpacity: 1.0,
    assets: <CanvasAssetId, CanvasImageAsset>{
      for (var i = 0; i < sourceRefs.length; i++)
        'asset-$i': CanvasImageAsset(
          intrinsicSize: intrinsicSizes?[i] ?? _testImageSize,
          sourceRef: sourceRefs[i],
        ),
    },
    children: [
      for (var i = 0; i < sourceRefs.length; i++)
        Node.image(
          id: 'image-$i',
          assetId: 'asset-$i',
          size: const Size2D(100, 100),
        ),
    ],
  );
}

final class _TestImageAssetResolver implements CanvasImageAssetResolver {
  const _TestImageAssetResolver({this.resolveSourcesCallback});

  final Future<Map<String, String>> Function(List<String> sourceRefs)?
  resolveSourcesCallback;

  @override
  Future<Map<String, String>> resolveSources(List<String> sourceRefs) {
    final callback = resolveSourcesCallback;

    if (callback != null) {
      return callback(sourceRefs);
    }

    // Test default: treat refs as already renderable.
    return Future<Map<String, String>>.value(<String, String>{
      for (final ref in sourceRefs) ref: ref,
    });
  }

  @override
  Future<Map<String, Size2D>> resolveIntrinsicSizes(List<String> sourceRefs) =>
      throw StateError('Raster loading must use saved dimensions.');
}

Future<ui.Image> _createImage({
  int width = 2,
  int height = 2,
  int color = 0xFF336699,
}) async {
  final recorder = ui.PictureRecorder();
  final canvas = ui.Canvas(recorder);

  canvas.drawRect(
    ui.Rect.fromLTWH(0, 0, width.toDouble(), height.toDouble()),
    ui.Paint()..color = ui.Color(color),
  );

  final picture = recorder.endRecording();

  try {
    return await picture.toImage(width, height);
  } finally {
    picture.dispose();
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('FlutterImagePool operation-local failures', () {
    test(
      'preserves source exceptions and reports an immutable result',
      () async {
        final error = StateError('resolver failed');
        final stackTrace = StackTrace.fromString('source-origin');
        final pool = FlutterImagePool(
          resolver: _TestImageAssetResolver(
            resolveSourcesCallback: (_) =>
                Future<Map<String, String>>.error(error, stackTrace),
          ),
        );
        addTearDown(pool.dispose);

        final failures = await pool.preloadScene(
          _sceneWithImages(['media:one']),
        );

        expect(failures, hasLength(1));
        expect(failures.single.sourceRef, 'media:one');
        expect(failures.single.phase, FlutterImageLoadPhase.sourceResolution);
        expect(failures.single.cause, same(error));
        expect(
          failures.single.stackTrace.toString(),
          contains('source-origin'),
        );
        expect(() => failures.clear(), throwsUnsupportedError);
        expect(pool.images, isEmpty);
      },
    );

    test('partial source resolution still decodes usable resources', () async {
      final decoded = await _createImage();
      final pool = FlutterImagePool(
        resolver: _TestImageAssetResolver(
          resolveSourcesCallback: (_) async => {
            'media:good': 'asset:assets/good.png',
            'media:empty': '  ',
          },
        ),
        decoder: (_) async => decoded,
      );
      addTearDown(pool.dispose);

      final failures = await pool.preloadScene(
        _sceneWithImages(['media:good', 'media:empty', 'media:missing']),
      );

      expect(pool.images['image-0'], same(decoded));
      expect(failures.map((failure) => failure.sourceRef), [
        'media:empty',
        'media:missing',
      ]);
      expect(failures.map((failure) => failure.reason), [
        'Resolver returned an empty source.',
        'Resolver returned no source.',
      ]);
      expect(failures.every((failure) => failure.cause == null), isTrue);
    });

    test(
      'decode failure, null result, and successful retry stay independent',
      () async {
        final error = StateError('decode failed');
        final stackTrace = StackTrace.fromString('decode-origin');
        final decoded = await _createImage();
        var calls = 0;
        final pool = FlutterImagePool(
          decoder: (_) {
            switch (calls++) {
              case 0:
                return Future<ui.Image?>.error(error, stackTrace);
              case 1:
                return Future<ui.Image?>.value(null);
              default:
                return Future<ui.Image?>.value(decoded);
            }
          },
        );
        addTearDown(pool.dispose);
        final scene = _sceneWithImages(['asset:assets/test.png']);

        final thrown = await pool.preloadScene(scene);
        expect(thrown.single.phase, FlutterImageLoadPhase.rasterDecode);
        expect(thrown.single.cause, same(error));
        expect(thrown.single.stackTrace.toString(), contains('decode-origin'));

        final absent = await pool.preloadScene(scene);
        expect(absent.single.reason, 'Decoder returned no image.');
        expect(absent.single.cause, isNull);

        expect(await pool.preloadScene(scene), isEmpty);
        expect(pool.images['image-0'], same(decoded));
        expect(thrown.single.cause, same(error));
      },
    );

    test('superseded and disposed source failures are discarded', () async {
      final pending = Completer<Map<String, String>>();
      var calls = 0;
      final pool = FlutterImagePool(
        resolver: _TestImageAssetResolver(
          resolveSourcesCallback: (_) => calls++ == 0
              ? pending.future
              : Future.value(const <String, String>{}),
        ),
      );
      addTearDown(pool.dispose);

      final obsolete = pool.preloadScene(_sceneWithImages(['media:old']));
      expect(await pool.preloadScene(_sceneWithImages(const [])), isEmpty);
      pending.completeError(StateError('obsolete source'));
      expect(await obsolete, isEmpty);

      final late = Completer<Map<String, String>>();
      final disposedPool = FlutterImagePool(
        resolver: _TestImageAssetResolver(
          resolveSourcesCallback: (_) => late.future,
        ),
      );
      final disposed = disposedPool.preloadScene(
        _sceneWithImages(['media:late']),
      );
      disposedPool.dispose();
      late.completeError(StateError('disposed source'));
      expect(await disposed, isEmpty);
    });

    test(
      'superseded decoder failures do not become current failures',
      () async {
        final pending = Completer<ui.Image?>();
        final started = Completer<void>();
        final pool = FlutterImagePool(
          decoder: (_) {
            started.complete();
            return pending.future;
          },
        );
        addTearDown(pool.dispose);

        final obsolete = pool.preloadScene(
          _sceneWithImages(['asset:assets/old.png']),
        );
        await started.future;
        expect(await pool.preloadScene(_sceneWithImages(const [])), isEmpty);
        pending.completeError(StateError('obsolete decoder'));
        expect(await obsolete, isEmpty);
        expect(pool.images, isEmpty);
      },
    );

    test(
      'formatted diagnostics omit inline data and credential-bearing causes',
      () {
        for (final sourceRef in [
          'data:image/png;base64,private-bytes',
          'https://user:secret@example.com/image.png?token=secret',
        ]) {
          final failure = FlutterImageLoadFailure(
            sourceRef: sourceRef,
            phase: FlutterImageLoadPhase.rasterDecode,
            reason: 'Image provider or decoder threw.',
            cause: StateError(sourceRef),
          );

          expect(failure.toString(), isNot(contains(sourceRef)));
          expect(failure.toString(), isNot(contains('secret')));
        }
      },
    );
  });

  group('FlutterImagePool decoded image ownership', () {
    test('images view is live and externally immutable', () async {
      final decoded = await _createImage();

      final pool = FlutterImagePool(decoder: (_) async => decoded);

      final images = pool.images;

      expect(identical(images, pool.images), isTrue);
      expect(images, isEmpty);

      expect(() => images['image-0'] = null, throwsUnsupportedError);

      await pool.preloadScene(_sceneWithImages(['asset:assets/test.png']));

      expect(identical(images['image-0'], decoded), isTrue);

      pool.dispose();

      expect(images, isEmpty);
      expect(decoded.debugDisposed, isTrue);
    });

    test(
      'shares decoded resources until the last element releases them',
      () async {
        const source = 'asset:assets/shared.png';
        final decoded = await _createImage();
        var decoderCalls = 0;
        final pool = FlutterImagePool(
          decoder: (_) async {
            decoderCalls++;
            return decoded;
          },
        );
        addTearDown(pool.dispose);

        await pool.preloadScene(_sceneWithImages([source, source]));
        expect(decoderCalls, 1);
        expect(pool.images['image-0'], same(decoded));
        expect(pool.images['image-1'], same(decoded));

        await pool.preloadScene(_sceneWithImages([source]));
        expect(pool.images, hasLength(1));
        expect(decoded.debugDisposed, isFalse);

        await pool.preloadScene(_sceneWithImages([source, source]));
        expect(decoderCalls, 1);
        expect(pool.images['image-1'], same(decoded));

        await pool.preloadScene(_sceneWithImages(const []));
        expect(pool.images, isEmpty);
        expect(decoded.debugDisposed, isTrue);
      },
    );

    test(
      'changing one element keeps a shared resource for the others',
      () async {
        const sharedSource = 'asset:assets/shared.png';
        const otherSource = 'asset:assets/other.png';
        final shared = await _createImage();
        final other = await _createImage(color: 0xFFFF0000);
        final replacement = Completer<ui.Image?>();
        final replacementStarted = Completer<void>();
        var decoderCalls = 0;
        final pool = FlutterImagePool(
          decoder: (_) {
            if (decoderCalls++ == 0) return Future.value(shared);
            replacementStarted.complete();
            return replacement.future;
          },
        );
        addTearDown(pool.dispose);

        await pool.preloadScene(_sceneWithImages([sharedSource, sharedSource]));

        final pending = pool.preloadScene(
          _sceneWithImages([otherSource, sharedSource]),
        );
        expect(pool.images['image-0'], isNull);
        expect(pool.images['image-1'], same(shared));
        expect(shared.debugDisposed, isFalse);

        await replacementStarted.future;
        replacement.complete(other);
        await pending;
        expect(decoderCalls, 2);
        expect(pool.images['image-0'], same(other));
        expect(pool.images['image-1'], same(shared));

        await pool.preloadScene(_sceneWithImages([otherSource]));
        expect(shared.debugDisposed, isTrue);
        expect(other.debugDisposed, isFalse);
      },
    );

    test('different decode dimensions use separate resources', () async {
      const source = 'asset:assets/shared.png';
      final first = await _createImage();
      final second = await _createImage();
      var decoderCalls = 0;
      final pool = FlutterImagePool(
        decoder: (_) async => decoderCalls++ == 0 ? first : second,
      );
      addTearDown(pool.dispose);

      await pool.preloadScene(
        _sceneWithImages(
          [source, source],
          intrinsicSizes: const [Size2D(800, 600), Size2D(600, 800)],
        ),
        targetW: 128,
      );
      expect(decoderCalls, 2);
      expect(pool.images['image-0'], same(first));
      expect(pool.images['image-1'], same(second));
    });

    test('retains authored images across visibility changes', () async {
      const source = 'asset:assets/shared.png';
      final first = await _createImage();
      final second = await _createImage();
      var calls = 0;
      final pool = FlutterImagePool(
        decoder: (_) async => calls++ == 0 ? first : second,
      );
      addTearDown(pool.dispose);
      final authored = _sceneWithImages([source]);
      final hidden = _sceneWithImages(const []);

      await pool.preloadScene(hidden, authoredScene: authored);
      expect(calls, 0);
      expect(pool.images, isEmpty);

      await pool.preloadScene(authored);
      expect(pool.images['image-0'], same(first));

      await pool.preloadScene(hidden, authoredScene: authored);
      expect(pool.images, isEmpty);
      expect(first.debugDisposed, isFalse);

      final revealed = authored.copyWith(
        children: const [
          Node.image(
            id: 'revealed-image',
            assetId: 'asset-0',
            size: Size2D(100, 100),
          ),
        ],
      );
      await pool.preloadScene(revealed, authoredScene: authored);
      expect(calls, 1);
      expect(pool.images['revealed-image'], same(first));

      await pool.preloadScene(hidden, authoredScene: authored);
      pool.invalidateSources([source]);
      expect(first.debugDisposed, isTrue);
      expect(pool.images, isEmpty);

      await pool.preloadScene(authored);
      expect(calls, 2);
      expect(pool.images['image-0'], same(second));

      await pool.preloadScene(hidden, authoredScene: authored);
      expect(second.debugDisposed, isFalse);
      await pool.preloadScene(hidden);
      expect(second.debugDisposed, isTrue);
    });

    test('disposal releases hidden authored resources', () async {
      final image = await _createImage();
      final pool = FlutterImagePool(decoder: (_) async => image);
      final authored = _sceneWithImages(['asset:assets/hidden.png']);

      await pool.preloadScene(authored);
      await pool.preloadScene(authored.copyWith(children: const []));
      expect(pool.images, isEmpty);
      expect(image.debugDisposed, isFalse);

      pool.dispose();
      expect(image.debugDisposed, isTrue);
    });

    test('raster changes update repaint revision', () async {
      final decoded = await _createImage();

      final pool = FlutterImagePool(decoder: (_) async => decoded);

      expect(pool.revision.value, 0);

      await pool.preloadScene(_sceneWithImages(['asset:assets/test.png']));

      await pumpEventQueue();

      expect(pool.revision.value, 1);
      expect(identical(pool.images['image-0'], decoded), isTrue);

      pool.dispose();

      expect(decoded.debugDisposed, isTrue);
    });

    test('replacing a decoded image disposes the previous handle', () async {
      final first = await _createImage(color: 0xFFFF0000);
      final second = await _createImage(color: 0xFF00FF00);

      var decoderCall = 0;

      final pool = FlutterImagePool(
        decoder: (_) async {
          return decoderCall++ == 0 ? first : second;
        },
      );

      final scene = _sceneWithImages(['asset:assets/test.png']);

      await pool.preloadScene(scene, targetW: 128);

      expect(first.debugDisposed, isFalse);
      expect(pool.revision.value, 1);

      // The different decode target produces a different raster key while the
      // source remains the same, exercising replacement rather than source
      // clearing.
      await pool.preloadScene(scene, targetW: 256);

      expect(first.debugDisposed, isTrue);
      expect(second.debugDisposed, isFalse);
      expect(identical(pool.images['image-0'], second), isTrue);
      expect(pool.revision.value, 2);

      pool.dispose();

      expect(second.debugDisposed, isTrue);
    });

    test('failed size changes preserve the last usable raster', () async {
      const source = 'asset:assets/shared.png';
      final first = await _createImage();
      final upgraded = await _createImage();
      var resolveMissing = false;
      var decoderCalls = 0;
      final pool = FlutterImagePool(
        resolver: _TestImageAssetResolver(
          resolveSourcesCallback: (_) async =>
              resolveMissing ? {} : {source: source},
        ),
        decoder: (_) async {
          switch (decoderCalls++) {
            case 0:
              return first;
            case 1:
              return null;
            case 2:
              throw StateError('decode failed');
            default:
              return upgraded;
          }
        },
      );
      addTearDown(pool.dispose);
      final scene = _sceneWithImages([source]);
      await pool.preloadScene(scene, targetW: 128);
      final revision = pool.revision.value;

      resolveMissing = true;
      final unresolved = await pool.preloadScene(scene, targetW: 256);
      expect(unresolved.single.phase, FlutterImageLoadPhase.sourceResolution);
      expect(pool.images['image-0'], same(first));

      resolveMissing = false;
      final absent = await pool.preloadScene(scene, targetW: 256);
      expect(absent.single.phase, FlutterImageLoadPhase.rasterDecode);
      expect(pool.images['image-0'], same(first));

      final thrown = await pool.preloadScene(scene, targetW: 256);
      expect(thrown.single.cause, isA<StateError>());
      expect(pool.images['image-0'], same(first));
      expect(first.debugDisposed, isFalse);
      expect(pool.revision.value, revision);

      expect(await pool.preloadScene(scene, targetW: 256), isEmpty);
      expect(pool.images['image-0'], same(upgraded));
      expect(first.debugDisposed, isTrue);
    });

    test('source changes clear the previous image immediately', () async {
      final first = await _createImage(color: 0xFFFF0000);
      final second = await _createImage(color: 0xFF0000FF);

      final secondDecode = Completer<ui.Image?>();
      final secondDecodeStarted = Completer<void>();

      var decoderCall = 0;

      final pool = FlutterImagePool(
        decoder: (_) {
          if (decoderCall++ == 0) {
            return Future<ui.Image?>.value(first);
          }

          secondDecodeStarted.complete();
          return secondDecode.future;
        },
      );

      await pool.preloadScene(_sceneWithImages(['asset:assets/first.png']));

      expect(identical(pool.images['image-0'], first), isTrue);

      final secondFuture = pool.preloadScene(
        _sceneWithImages(['asset:assets/second.png']),
      );

      // Reconciliation happens before source resolution or decoder awaits.
      expect(pool.images['image-0'], isNull);
      expect(first.debugDisposed, isTrue);

      await secondDecodeStarted.future;

      secondDecode.complete(second);
      await secondFuture;

      expect(identical(pool.images['image-0'], second), isTrue);
      expect(second.debugDisposed, isFalse);

      pool.dispose();

      expect(second.debugDisposed, isTrue);
    });

    test('removing an element releases its decoded image', () async {
      final decoded = await _createImage();

      final pool = FlutterImagePool(decoder: (_) async => decoded);

      await pool.preloadScene(_sceneWithImages(['asset:assets/test.png']));

      expect(decoded.debugDisposed, isFalse);
      expect(pool.revision.value, 1);

      await pool.preloadScene(_sceneWithImages(const []));

      expect(decoded.debugDisposed, isTrue);
      expect(pool.images, isEmpty);
      expect(pool.revision.value, 2);

      pool.dispose();
    });

    test('latest preload request wins', () async {
      final staleImage = await _createImage(color: 0xFFFF0000);
      final latestImage = await _createImage(color: 0xFF00FF00);

      final staleResult = Completer<ui.Image?>();
      final latestResult = Completer<ui.Image?>();

      final staleStarted = Completer<void>();
      final latestStarted = Completer<void>();

      var decoderCall = 0;

      final pool = FlutterImagePool(
        decoder: (_) {
          switch (decoderCall++) {
            case 0:
              staleStarted.complete();
              return staleResult.future;

            case 1:
              latestStarted.complete();
              return latestResult.future;

            default:
              throw StateError('Unexpected decoder invocation');
          }
        },
      );

      final staleFuture = pool.preloadScene(
        _sceneWithImages(['asset:assets/stale.png']),
      );

      await staleStarted.future;

      final latestFuture = pool.preloadScene(
        _sceneWithImages(['asset:assets/latest.png']),
      );

      await latestStarted.future;

      latestResult.complete(latestImage);
      await latestFuture;

      expect(identical(pool.images['image-0'], latestImage), isTrue);
      expect(latestImage.debugDisposed, isFalse);

      staleResult.complete(staleImage);
      await staleFuture;

      expect(staleImage.debugDisposed, isTrue);
      expect(
        identical(pool.images['image-0'], latestImage),
        isTrue,
        reason: 'The stale completion must not replace the latest image.',
      );

      pool.dispose();

      expect(latestImage.debugDisposed, isTrue);
    });

    test('late decoder result is disposed after pool disposal', () async {
      final lateImage = await _createImage();
      final decoderResult = Completer<ui.Image?>();
      final decoderStarted = Completer<void>();

      final pool = FlutterImagePool(
        decoder: (_) {
          decoderStarted.complete();
          return decoderResult.future;
        },
      );

      final images = pool.images;

      final future = pool.preloadScene(
        _sceneWithImages(['asset:assets/late.png']),
      );

      await decoderStarted.future;

      pool.dispose();

      decoderResult.complete(lateImage);
      await expectLater(future, completes);

      expect(lateImage.debugDisposed, isTrue);
      expect(images, isEmpty);
    });

    test('dispose releases every currently retained image', () async {
      final first = await _createImage(color: 0xFFFF0000);
      final second = await _createImage(color: 0xFF00FF00);

      var decoderCall = 0;

      final pool = FlutterImagePool(
        decoder: (_) async {
          return decoderCall++ == 0 ? first : second;
        },
      );

      await pool.preloadScene(
        _sceneWithImages(['asset:assets/first.png', 'asset:assets/second.png']),
      );

      expect(first.debugDisposed, isFalse);
      expect(second.debugDisposed, isFalse);
      expect(pool.images, hasLength(2));

      pool.dispose();

      expect(first.debugDisposed, isTrue);
      expect(second.debugDisposed, isTrue);
      expect(pool.images, isEmpty);

      // Disposal remains idempotent.
      pool.dispose();
    });
  });

  group('FlutterImagePool prepared frames', () {
    test(
      'a displayed frame keeps its pixels through source replacement',
      () async {
        final first = await _createImage(color: 0xFFFF0000);
        final second = await _createImage(color: 0xFF0000FF);
        final started = Completer<void>();
        final decoded = Completer<ui.Image?>();
        var calls = 0;
        final pool = FlutterImagePool(
          decoder: (_) {
            if (calls++ == 0) return Future.value(first);
            started.complete();
            return decoded.future;
          },
        );
        final text = FlutterTextPipeline();
        addTearDown(pool.dispose);
        addTearDown(text.dispose);
        final renderer = CanvasRenderer(text: text);

        SceneEvaluation evaluation(String source) => evaluateScene(
          _sceneWithImages([source, source]).copyWith(
            children: [
              Node.image(
                id: 'image-0',
                assetId: 'asset-0',
                xf: Affine2D.translation(32, 32),
                size: const Size2D(24, 24),
              ),
              Node.image(
                id: 'image-1',
                assetId: 'asset-1',
                xf: Affine2D.translation(80, 32),
                size: const Size2D(24, 24),
              ),
            ],
          ),
          CoreServices(textMeasurer: text),
        );

        Future<ui.Color> pixel(FlutterSceneFrame frame) async {
          final recorder = ui.PictureRecorder();
          renderer.paintFrame(ui.Canvas(recorder), frame);
          final picture = recorder.endRecording();
          try {
            final image = await picture.toImage(64, 64);
            try {
              final data = (await image.toByteData(
                format: ui.ImageByteFormat.rawRgba,
              ))!;
              final offset = (32 * 64 + 32) * 4;
              return ui.Color.fromARGB(
                data.getUint8(offset + 3),
                data.getUint8(offset),
                data.getUint8(offset + 1),
                data.getUint8(offset + 2),
              );
            } finally {
              image.dispose();
            }
          } finally {
            picture.dispose();
          }
        }

        final old = (await pool.prepareFrame(
          evaluation('asset:assets/old.png'),
        ))!;
        addTearDown(old.dispose);
        final oldImage = old.images['image-0']!;
        expect(old.images['image-1'], same(oldImage));
        expect(() => old.images.clear(), throwsUnsupportedError);
        expect(await pixel(old), const ui.Color(0xFFFF0000));

        final replacement = pool.prepareFrame(
          evaluation('asset:assets/new.png'),
        );
        await started.future;
        expect(first.debugDisposed, isTrue);
        expect(oldImage.debugDisposed, isFalse);
        expect(await pixel(old), const ui.Color(0xFFFF0000));

        decoded.complete(second);
        final next = (await replacement)!;
        addTearDown(next.dispose);
        expect(next.failures, isEmpty);
        expect(await pixel(next), const ui.Color(0xFF0000FF));
        expect(await pixel(old), const ui.Color(0xFFFF0000));

        old.dispose();
        old.dispose();
        expect(oldImage.debugDisposed, isTrue);
        expect(next.images['image-0']!.debugDisposed, isFalse);

        pool.dispose();
        expect(second.debugDisposed, isTrue);
        expect(await pixel(next), const ui.Color(0xFF0000FF));
      },
    );

    test('failed replacement leaves a retained frame valid', () async {
      final image = await _createImage();
      var calls = 0;
      final pool = FlutterImagePool(
        decoder: (_) async => calls++ == 0 ? image : null,
      );
      final text = FlutterTextPipeline();
      addTearDown(pool.dispose);
      addTearDown(text.dispose);
      final services = CoreServices(textMeasurer: text);
      final old = (await pool.prepareFrame(
        evaluateScene(_sceneWithImages(['asset:assets/old.png']), services),
      ))!;
      addTearDown(old.dispose);
      final displayed = old.images['image-0']!;

      final failed = (await pool.prepareFrame(
        evaluateScene(_sceneWithImages(['asset:assets/new.png']), services),
      ))!;
      expect(failed.failures.single.phase, FlutterImageLoadPhase.rasterDecode);
      expect(failed.images, isEmpty);
      expect(image.debugDisposed, isTrue);
      expect(displayed.debugDisposed, isFalse);
      failed.dispose();
      expect(displayed.debugDisposed, isFalse);
    });

    test(
      'invalidated and disposed pending frames release late images',
      () async {
        final stale = await _createImage();
        final late = await _createImage();
        final started = [Completer<void>(), Completer<void>()];
        final pending = [Completer<ui.Image?>(), Completer<ui.Image?>()];
        var calls = 0;
        final pool = FlutterImagePool(
          decoder: (_) {
            final index = calls++;
            started[index].complete();
            return pending[index].future;
          },
        );
        final text = FlutterTextPipeline();
        addTearDown(pool.dispose);
        addTearDown(text.dispose);
        const source = 'asset:assets/shared.png';
        final evaluation = evaluateScene(
          _sceneWithImages([source]),
          CoreServices(textMeasurer: text),
        );

        final obsolete = pool.prepareFrame(evaluation);
        await started[0].future;
        pool.invalidateSources([source]);
        final replacement = pool.prepareFrame(evaluation);
        await started[1].future;

        pending[0].complete(stale);
        expect(await obsolete, isNull);
        expect(stale.debugDisposed, isTrue);

        pool.dispose();
        pending[1].complete(late);
        expect(await replacement, isNull);
        expect(late.debugDisposed, isTrue);
      },
    );

    test(
      'ready frames return synchronously and share decoded pixels',
      () async {
        final decoded = await _createImage();
        var calls = 0;
        final pool = FlutterImagePool(
          decoder: (_) async {
            calls++;
            return decoded;
          },
        );
        final text = FlutterTextPipeline();
        addTearDown(pool.dispose);
        addTearDown(text.dispose);
        final scene = _sceneWithImages(['asset:assets/shared.png']);
        await pool.preloadScene(scene);

        final resized = scene.copyWith(
          children: const [
            Node.image(
              id: 'image-0',
              assetId: 'asset-0',
              size: Size2D(150, 100),
            ),
          ],
        );
        final evaluation = evaluateScene(
          resized,
          CoreServices(textMeasurer: text),
        );
        final result = pool.prepareFrame(evaluation);
        expect(result, isA<FlutterSceneFrame>());
        final frame = result as FlutterSceneFrame;
        addTearDown(frame.dispose);
        expect(frame.evaluation, same(evaluation));
        expect(calls, 1);
        expect(frame.images['image-0'], isNot(same(decoded)));
        frame.dispose();
        expect(decoded.debugDisposed, isFalse);
      },
    );

    test('only the latest frame uses a shared pending acquisition', () async {
      final image = await _createImage();
      final started = Completer<void>();
      final decoded = Completer<ui.Image?>();
      var calls = 0;
      final pool = FlutterImagePool(
        decoder: (_) {
          calls++;
          started.complete();
          return decoded.future;
        },
      );
      final text = FlutterTextPipeline();
      addTearDown(pool.dispose);
      addTearDown(text.dispose);
      final services = CoreServices(textMeasurer: text);
      final scene = _sceneWithImages(['asset:assets/shared.png']);
      final first = pool.prepareFrame(evaluateScene(scene, services));
      await started.future;

      final resized = scene.copyWith(
        children: const [
          Node.image(id: 'image-0', assetId: 'asset-0', size: Size2D(200, 150)),
        ],
      );
      final evaluation = evaluateScene(resized, services);
      final latest = pool.prepareFrame(evaluation);
      decoded.complete(image);

      expect(await first, isNull);
      final frame = (await latest)!;
      addTearDown(frame.dispose);
      expect(frame.evaluation, same(evaluation));
      expect(calls, 1);
    });
  });

  group('FlutterImagePool resolver boundaries', () {
    test('passes original logical source refs to resolver unchanged', () async {
      final requestedBatches = <List<String>>[];

      final pool = FlutterImagePool(
        resolver: _TestImageAssetResolver(
          resolveSourcesCallback: (sourceRefs) async {
            requestedBatches.add(List<String>.from(sourceRefs));

            return const <String, String>{};
          },
        ),
        decoder: (_) {
          throw StateError('Decoder must not run for unresolved opaque refs.');
        },
      );

      await pool.preloadScene(
        _sceneWithImages([
          'media:abc123',
          'asset:assets/samples/sample_image.png',
        ]),
      );

      expect(requestedBatches, hasLength(1));

      expect(
        requestedBatches.single,
        unorderedEquals(<String>[
          'media:abc123',
          'asset:assets/samples/sample_image.png',
        ]),
      );

      expect(pool.images, isEmpty);

      pool.dispose();
    });

    test(
      'authoritative resolver never falls back to unresolved logical ref',
      () async {
        var decoderCalls = 0;

        final pool = FlutterImagePool(
          resolver: _TestImageAssetResolver(
            resolveSourcesCallback: (_) async {
              return const <String, String>{};
            },
          ),
          decoder: (_) async {
            decoderCalls++;
            return null;
          },
        );

        await pool.preloadScene(_sceneWithImages(['media:missing']));

        expect(decoderCalls, 0);
        expect(pool.images, isEmpty);

        pool.dispose();
      },
    );

    test('reuses ready resources without resolving sources again', () async {
      final decoded = await _createImage();

      var sourceCalls = 0;
      var decoderCalls = 0;

      final pool = FlutterImagePool(
        resolver: _TestImageAssetResolver(
          resolveSourcesCallback: (sourceRefs) async {
            sourceCalls++;

            return <String, String>{
              sourceRefs.single: 'https://example.com/image.png?token=same',
            };
          },
        ),
        decoder: (_) async {
          decoderCalls++;
          return decoded;
        },
      );

      final scene = _sceneWithImages(['media:rotating']);

      await pool.preloadScene(scene);
      final resized = scene.copyWith(
        children: const [
          Node.image(id: 'image-0', assetId: 'asset-0', size: Size2D(150, 100)),
        ],
      );
      await pool.preloadScene(resized);

      expect(sourceCalls, 1);

      expect(
        decoderCalls,
        1,
        reason:
            'An unchanged logical source and decode size should reuse the '
            'existing decoded raster.',
      );

      expect(identical(pool.images['image-0'], decoded), isTrue);

      pool.dispose();

      expect(decoded.debugDisposed, isTrue);
    });

    test('only missing resources need source resolution', () async {
      final first = await _createImage();
      final second = await _createImage();
      final batches = <List<String>>[];
      var decoderCalls = 0;
      final pool = FlutterImagePool(
        resolver: _TestImageAssetResolver(
          resolveSourcesCallback: (refs) async {
            batches.add(refs);
            return {for (final ref in refs) ref: 'asset:assets/$ref.png'};
          },
        ),
        decoder: (_) async => decoderCalls++ == 0 ? first : second,
      );
      addTearDown(pool.dispose);

      await pool.preloadScene(_sceneWithImages(['one']));
      await pool.preloadScene(_sceneWithImages(['one', 'two']));
      expect(batches, [
        ['one'],
        ['two'],
      ]);
      expect(pool.images['image-0'], same(first));
      expect(pool.images['image-1'], same(second));

      pool.invalidateSources(['one']);
      expect(first.debugDisposed, isTrue);
      expect(second.debugDisposed, isFalse);
      expect(pool.images['image-0'], isNull);
      expect(pool.images['image-1'], same(second));
    });

    test('explicit source invalidation triggers a new decode', () async {
      final first = await _createImage(color: 0xFFFF0000);

      final second = await _createImage(color: 0xFF00FF00);

      var sourceCalls = 0;
      var decoderCalls = 0;

      final pool = FlutterImagePool(
        resolver: _TestImageAssetResolver(
          resolveSourcesCallback: (sourceRefs) async {
            sourceCalls++;

            final source = sourceCalls == 1
                ? 'https://example.com/image.png?token=one'
                : 'https://example.com/image.png?token=two';

            return <String, String>{sourceRefs.single: source};
          },
        ),
        decoder: (_) async {
          decoderCalls++;

          return decoderCalls == 1 ? first : second;
        },
      );

      final scene = _sceneWithImages(['media:rotating']);

      await pool.preloadScene(scene);

      expect(identical(pool.images['image-0'], first), isTrue);

      await pool.preloadScene(scene);
      expect(sourceCalls, 1);
      expect(decoderCalls, 1);
      expect(pool.images['image-0'], same(first));

      pool.invalidateSources(['media:rotating']);
      expect(first.debugDisposed, isTrue);
      expect(pool.images, isEmpty);

      await pool.preloadScene(scene);
      expect(sourceCalls, 2);
      expect(decoderCalls, 2);

      expect(first.debugDisposed, isTrue);

      expect(identical(pool.images['image-0'], second), isTrue);

      expect(second.debugDisposed, isFalse);

      pool.dispose();

      expect(second.debugDisposed, isTrue);
    });

    test('geometry edits share a pending resource acquisition', () async {
      final image = await _createImage();
      final started = Completer<void>();
      final decoded = Completer<ui.Image?>();
      var sourceCalls = 0;
      var decoderCalls = 0;
      const source = 'asset:assets/shared.png';
      final pool = FlutterImagePool(
        resolver: _TestImageAssetResolver(
          resolveSourcesCallback: (refs) async {
            sourceCalls++;
            return {source: source};
          },
        ),
        decoder: (_) {
          decoderCalls++;
          started.complete();
          return decoded.future;
        },
      );
      addTearDown(pool.dispose);
      final scene = _sceneWithImages([source]);
      final resized = scene.copyWith(
        children: const [
          Node.image(id: 'image-0', assetId: 'asset-0', size: Size2D(150, 100)),
        ],
      );

      final first = pool.preloadScene(scene);
      await started.future;
      final second = pool.preloadScene(resized);
      await pumpEventQueue();
      expect(sourceCalls, 1);
      expect(decoderCalls, 1);

      decoded.complete(image);
      expect(await first, isEmpty);
      expect(await second, isEmpty);
      expect(pool.images['image-0'], same(image));
      expect(image.debugDisposed, isFalse);
    });

    test('invalidation supersedes a pending decode', () async {
      final stale = await _createImage();
      final latest = await _createImage();
      final started = Completer<void>();
      final pending = Completer<ui.Image?>();
      var calls = 0;
      final pool = FlutterImagePool(
        decoder: (_) {
          if (calls++ == 0) {
            started.complete();
            return pending.future;
          }
          return Future.value(latest);
        },
      );
      addTearDown(pool.dispose);
      const source = 'asset:assets/shared.png';
      final scene = _sceneWithImages([source]);

      final obsolete = pool.preloadScene(scene);
      await started.future;
      pool.invalidateSources([source]);
      await pool.preloadScene(scene);

      pending.complete(stale);
      expect(await obsolete, isEmpty);
      expect(stale.debugDisposed, isTrue);
      expect(pool.images['image-0'], same(latest));
      expect(latest.debugDisposed, isFalse);
    });

    test(
      'invalidated source resolution cannot overwrite latest preload',
      () async {
        final firstResult = Completer<Map<String, String>>();

        final secondResult = Completer<Map<String, String>>();

        final firstStarted = Completer<void>();
        final secondStarted = Completer<void>();

        final latestImage = await _createImage(color: 0xFF00FF00);

        var resolverCall = 0;
        var decoderCalls = 0;

        final pool = FlutterImagePool(
          resolver: _TestImageAssetResolver(
            resolveSourcesCallback: (_) {
              switch (resolverCall++) {
                case 0:
                  firstStarted.complete();
                  return firstResult.future;

                case 1:
                  secondStarted.complete();
                  return secondResult.future;

                default:
                  throw StateError('Unexpected source resolver invocation.');
              }
            },
          ),
          decoder: (_) async {
            decoderCalls++;
            return latestImage;
          },
        );

        final scene = _sceneWithImages(['media:rotating']);

        final firstFuture = pool.preloadScene(scene);

        await firstStarted.future;

        pool.invalidateSources(['media:rotating']);
        final secondFuture = pool.preloadScene(scene);

        await secondStarted.future;

        secondResult.complete(const <String, String>{
          'media:rotating': 'https://example.com/image.png?token=latest',
        });

        await secondFuture;

        expect(decoderCalls, 1);

        expect(identical(pool.images['image-0'], latestImage), isTrue);

        firstResult.complete(const <String, String>{
          'media:rotating': 'https://example.com/image.png?token=stale',
        });

        await firstFuture;

        expect(
          decoderCalls,
          1,
          reason:
              'The stale source-resolution completion must be rejected before '
              'it reaches decoding.',
        );

        expect(identical(pool.images['image-0'], latestImage), isTrue);

        pool.dispose();

        expect(latestImage.debugDisposed, isTrue);
      },
    );

    test('preserves exact HTTPS source including query parameters', () async {
      const sourceRef =
          'https://images.unsplash.com/photo-123'
          '?ixid=test-value&auto=format&fit=crop&w=1200&q=80';

      final requestedRefs = <String>[];

      final decoded = await _createImage();

      String? providerDescription;

      final pool = FlutterImagePool(
        resolver: _TestImageAssetResolver(
          resolveSourcesCallback: (sourceRefs) async {
            requestedRefs.addAll(sourceRefs);

            return const <String, String>{sourceRef: sourceRef};
          },
        ),
        decoder: (provider) async {
          providerDescription = provider.toString();
          return decoded;
        },
      );

      await pool.preloadScene(_sceneWithImages([sourceRef]));

      expect(requestedRefs, <String>[sourceRef]);

      expect(providerDescription, contains(sourceRef));

      expect(identical(pool.images['image-0'], decoded), isTrue);

      pool.dispose();

      expect(decoded.debugDisposed, isTrue);
    });

    test(
      'late source resolution completion cannot write after disposal',
      () async {
        final resolver = Completer<Map<String, String>>();

        final pool = FlutterImagePool(
          resolver: _TestImageAssetResolver(
            resolveSourcesCallback: (_) => resolver.future,
          ),
        );

        final images = pool.images;

        final future = pool.preloadScene(_sceneWithImages(['media:late']));

        pool.dispose();

        resolver.complete(const <String, String>{});

        await expectLater(future, completes);

        expect(images, isEmpty);

        // Disposal remains idempotent.
        pool.dispose();
      },
    );
  });
}
