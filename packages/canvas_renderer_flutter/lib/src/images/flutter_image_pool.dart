// Path: packages/canvas_renderer_flutter/lib/src/images/flutter_image_pool.dart

import 'dart:async';
import 'dart:collection';
import 'dart:ui' as ui;

import 'package:canvas_core/canvas_core_runtime.dart';
import 'package:canvas_renderer_flutter/src/images/flutter_image_adapters.dart';
import 'package:flutter/foundation.dart'
    show ValueListenable, ValueNotifier, mapEquals, setEquals;
import 'package:flutter/widgets.dart' show ImageProvider, ResizeImage;

/// Decodes an [ImageProvider] into an independently owned image handle.
///
/// A non-null image returned by this function transfers ownership of that
/// handle to [FlutterImagePool]. The pool will dispose it when the resource
/// is no longer owned by the document or needed for painting, or when the
/// pool is disposed.
typedef FlutterImageDecoder =
    Future<ui.Image?> Function(ImageProvider<Object> provider);

/// The loading stage that could not supply an image resource.
enum FlutterImageLoadPhase { sourceResolution, rasterDecode }

/// Failure from one image-loading operation, not retained pool state.
///
/// [sourceRef], [cause], and [stackTrace] are structured diagnostic data and may
/// contain private paths, inline bytes, or URL credentials. Do not log them
/// without host-specific redaction. [toString] deliberately omits those values.
final class FlutterImageLoadFailure {
  const FlutterImageLoadFailure({
    required this.sourceRef,
    required this.phase,
    required this.reason,
    this.cause,
    this.stackTrace,
  });

  final String sourceRef;
  final FlutterImageLoadPhase phase;
  final String reason;
  final Object? cause;
  final StackTrace? stackTrace;

  @override
  String toString() =>
      '${phase.name}: $reason'
      '${cause == null ? '' : ' (${cause.runtimeType})'}';
}

/// An evaluated scene and the decoded images required to paint it.
///
/// Each frame owns independent image handles that share the pool's decoded
/// pixel data. It remains paintable while another scene is loading, even if
/// the pool replaces or releases its own handles. Dispose the frame once no
/// painter will use it again.
final class FlutterSceneFrame {
  FlutterSceneFrame._(
    this.evaluation,
    Map<ElementId, ui.Image?> sourceImages,
    this.failures,
  ) : images = _retainImages(sourceImages);

  final SceneEvaluation evaluation;
  final Map<ElementId, ui.Image?> images;
  final List<FlutterImageLoadFailure> failures;

  bool _disposed = false;

  static Map<ElementId, ui.Image?> _retainImages(
    Map<ElementId, ui.Image?> sourceImages,
  ) {
    final retained = HashMap<ui.Image, ui.Image>.identity();
    try {
      return Map<ElementId, ui.Image?>.unmodifiable({
        for (final entry in sourceImages.entries)
          if (entry.value != null)
            entry.key: retained.putIfAbsent(
              entry.value!,
              () => entry.value!.clone(),
            ),
      });
    } catch (_) {
      for (final image in retained.values) {
        image.dispose();
      }
      rethrow;
    }
  }

  void dispose() {
    if (_disposed) return;
    _disposed = true;

    final retained = HashSet<ui.Image>.identity()
      ..addAll(images.values.whereType<ui.Image>());
    for (final image in retained) {
      image.dispose();
    }
  }
}

typedef _RasterRequest = ({String sourceRef, int? width, int? height});

typedef _ImagePreload = ({
  int generation,
  Future<List<FlutterImageLoadFailure>>? pending,
});

/// Owns all Flutter image state associated with one editor/rendering surface.
///
/// Asset dimensions stay in the scene. The pool shares decoded raster handles
/// across elements with matching source references and decode dimensions.
/// Resources remain available while owned by the authored asset registry.
///
/// One pool must not be shared between unrelated documents because its state is
/// keyed by document-local [ElementId] values.
class FlutterImagePool {
  FlutterImagePool({this.resolver, FlutterImageDecoder decoder = toUiImage})
    : _decoder = decoder;

  final CanvasImageAssetResolver? resolver;

  final FlutterImageDecoder _decoder;

  // Only the images currently needed by the paint scene.
  final Map<ElementId, ui.Image?> _images = <ElementId, ui.Image?>{};

  /// Live, read-only view of the currently decoded images.
  ///
  /// Consumers that retain this map continue to observe later pool updates.
  /// Use [prepareFrame] when a displayed evaluation needs to remain paintable
  /// while a replacement evaluation is prepared.
  late final Map<ElementId, ui.Image?> images =
      UnmodifiableMapView<ElementId, ui.Image?>(_images);

  final _resources = <_RasterRequest, ui.Image>{};

  final ValueNotifier<int> _revision = ValueNotifier<int>(0);

  /// Repaint-only notification.
  ValueListenable<int> get revision => _revision;

  int _preloadGeneration = 0;
  int _frameGeneration = 0;

  ({
    Map<ElementId, _RasterRequest> requests,
    Set<_RasterRequest> owned,
    Future<List<FlutterImageLoadFailure>> future,
  })? _pendingPreload;

  bool _disposed = false;

  bool _isCurrentPreloadRequest(int generation) {
    return !_disposed && generation == _preloadGeneration;
  }

  void _bumpRevision() {
    if (_disposed) return;
    _revision.value++;
  }

  void _pruneResources(Set<_RasterRequest> owned) {
    final painted = HashSet<ui.Image>.identity()
      ..addAll(_images.values.whereType<ui.Image>());
    final removed = HashSet<ui.Image>.identity();

    _resources.removeWhere((request, image) {
      if (owned.contains(request) || painted.contains(image)) return false;
      removed.add(image);
      return true;
    });

    if (removed.isEmpty) return;

    final retained = HashSet<ui.Image>.identity()
      ..addAll(_resources.values);
    for (final image in removed) {
      if (!retained.contains(image)) image.dispose();
    }
  }

  void _replacePaintImages(
    Map<ElementId, ui.Image?> next,
    Set<_RasterRequest> owned,
  ) {
    final changed =
        _images.length != next.length ||
        next.entries.any((entry) => !identical(_images[entry.key], entry.value));

    _images
      ..clear()
      ..addAll(next);
    _pruneResources(owned);
    if (changed) _bumpRevision();
  }

  void _setPaintImages(List<ElementId> ids, ui.Image? image) {
    var changed = false;
    for (final id in ids) {
      if (identical(_images[id], image)) continue;
      if (image == null) {
        _images.remove(id);
      } else {
        _images[id] = image;
      }
      changed = true;
    }
    if (changed) _bumpRevision();
  }

  int? _decodeSide(int? width, int? height) {
    if (width == null && height == null) return null;
    if (width == null) return height;
    if (height == null) return width;

    return width > height ? width : height;
  }

  ({int? width, int? height}) _decodeDims(int? side, Size2D size) {
    if (side == null) {
      return (width: null, height: null);
    }

    final maxSide = size.w > size.h ? size.w : size.h;
    final scale = side / maxSide;

    var width = (size.w * scale).round();
    var height = (size.h * scale).round();

    if (width < 1) width = 1;
    if (height < 1) height = 1;

    return (width: width, height: height);
  }

  Future<Map<String, String>> _resolveRenderableSources(
    Set<String> sourceRefs,
    List<FlutterImageLoadFailure> failures,
  ) async {
    if (_disposed || sourceRefs.isEmpty) {
      return const <String, String>{};
    }

    final imageResolver = resolver;

    // Without a host resolver, logical refs must already be renderable.
    if (imageResolver == null) {
      return <String, String>{
        for (final sourceRef in sourceRefs) sourceRef: sourceRef,
      };
    }

    try {
      final resolvedByRef = await imageResolver.resolveSources(
        sourceRefs.toList(growable: false),
      );

      if (_disposed) return const <String, String>{};

      final result = <String, String>{};

      for (final sourceRef in sourceRefs) {
        final resolved = resolvedByRef[sourceRef]?.trim();

        if (resolved != null && resolved.isNotEmpty) {
          result[sourceRef] = resolved;
        } else {
          failures.add(
            FlutterImageLoadFailure(
              sourceRef: sourceRef,
              phase: FlutterImageLoadPhase.sourceResolution,
              reason: resolved == null
                  ? 'Resolver returned no source.'
                  : 'Resolver returned an empty source.',
            ),
          );
        }
      }

      return result;
    } catch (error, stackTrace) {
      for (final sourceRef in sourceRefs) {
        failures.add(
          FlutterImageLoadFailure(
            sourceRef: sourceRef,
            phase: FlutterImageLoadPhase.sourceResolution,
            reason: 'Source resolver threw.',
            cause: error,
            stackTrace: stackTrace,
          ),
        );
      }

      return const <String, String>{};
    }
  }

  _RasterRequest _requestFor(CanvasImageAsset asset, int? side) {
    final dimensions = _decodeDims(side, asset.intrinsicSize);
    return (
      sourceRef: asset.sourceRef.trim(),
      width: dimensions.width,
      height: dimensions.height,
    );
  }

  void _reconcilePaintImages(
    Map<ElementId, _RasterRequest> requests,
    Set<_RasterRequest> owned,
  ) {
    final requestByImage = HashMap<ui.Image, _RasterRequest>.identity();
    for (final entry in _resources.entries) {
      requestByImage[entry.value] = entry.key;
    }

    final next = <ElementId, ui.Image?>{};
    for (final entry in requests.entries) {
      final ready = _resources[entry.value];
      final previous = _images[entry.key];
      if (ready != null) {
        next[entry.key] = ready;
      } else if (previous != null &&
          requestByImage[previous]?.sourceRef == entry.value.sourceRef) {
        // Keep a same-source raster visible while its new size is decoding.
        next[entry.key] = previous;
      }
    }

    _replacePaintImages(next, owned);
  }

  /// Releases decoded resources for changed logical image sources.
  ///
  /// Call this before preloading a scene when content changes under an
  /// existing logical reference. The resolver must provide a versioned
  /// renderable source if the underlying Flutter provider caches the content.
  /// Any outstanding preload is superseded; the next preload retries missing
  /// resources using the current resolver.
  void invalidateSources(Iterable<String> sourceRefs) {
    if (_disposed) return;
    final refs = sourceRefs.map((ref) => ref.trim()).toSet();
    if (refs.isEmpty) return;

    _preloadGeneration++;
    _pendingPreload = null;
    final invalidated = HashSet<ui.Image>.identity()
      ..addAll(
        _resources.entries
            .where((entry) => refs.contains(entry.key.sourceRef))
            .map((entry) => entry.value),
      );
    _replacePaintImages(
      {
        for (final entry in _images.entries)
          if (!invalidated.contains(entry.value)) entry.key: entry.value,
      },
      _resources.keys
          .where((request) => !refs.contains(request.sourceRef))
          .toSet(),
    );
  }

  /// Decodes raster images for painting.
  ///
  /// Logical source references identify stable content until invalidated.
  /// Ready resources with matching decode dimensions are reused without
  /// resolving their access URLs again. Concurrent calls with the same
  /// resource requirements share an outstanding acquisition.
  ///
  /// [authoredScene] supplies retained asset ownership when [scene] is a
  /// prepared scene that may omit hidden content. Defaults to [scene]. Only
  /// resources required for painting are acquired, but decoded resources stay
  /// available while their source and decode size belong to the authored asset
  /// registry. Prepared-only resources are retained while required for paint.
  ///
  /// Returns immutable, operation-local failures without making interactive
  /// loading strict. Superseded or disposed operations return an empty list.
  Future<List<FlutterImageLoadFailure>> preloadScene(
    CanvasSceneDocument scene, {
    CanvasSceneDocument? authoredScene,
    int? targetW,
    int? targetH,
  }) async {
    final preload = _startPreload(
      scene,
      authoredScene: authoredScene,
      targetW: targetW,
      targetH: targetH,
    );
    final pending = preload.pending;
    if (pending == null) return const [];
    return pending;
  }

  /// Prepares a self-contained frame for atomic scene replacement.
  ///
  /// Returns synchronously when the required images are already available.
  /// Otherwise the current displayed frame remains valid while the returned
  /// future is pending. The caller owns the returned frame and must dispose
  /// it when it is superseded or abandoned.
  ///
  /// Only the latest frame request can complete with a frame. Superseded or
  /// disposed requests return null. Resource failures accompany the frame so
  /// the caller can decide whether to publish a partially loaded scene.
  FutureOr<FlutterSceneFrame?> prepareFrame(
    SceneEvaluation evaluation, {
    CanvasSceneDocument? authoredScene,
    int? targetW,
    int? targetH,
  }) {
    final frameGeneration = ++_frameGeneration;
    final preload = _startPreload(
      evaluation.scene,
      authoredScene: authoredScene,
      targetW: targetW,
      targetH: targetH,
    );

    FlutterSceneFrame? retainFrame(List<FlutterImageLoadFailure> failures) {
      if (frameGeneration != _frameGeneration ||
          !_isCurrentPreloadRequest(preload.generation)) {
        return null;
      }

      return FlutterSceneFrame._(evaluation, _images, failures);
    }

    final pending = preload.pending;
    if (pending == null) return retainFrame(const []);
    return pending.then(retainFrame);
  }

  _ImagePreload _startPreload(
    CanvasSceneDocument scene, {
    required CanvasSceneDocument? authoredScene,
    required int? targetW,
    required int? targetH,
  }) {
    if (_disposed) {
      return (generation: _preloadGeneration, pending: null);
    }

    requireCanvasSceneIntegrity(scene);
    if (authoredScene != null && !identical(authoredScene, scene)) {
      requireCanvasSceneIntegrity(authoredScene);
    }
    final side = _decodeSide(targetW, targetH);
    final requests = <ElementId, _RasterRequest>{};
    final elementsByRequest = <_RasterRequest, List<ElementId>>{};

    for (final image in _collectImageNodes(scene)) {
      final request = _requestFor(scene.assets[image.assetId]!, side);
      requests[image.id] = request;
      (elementsByRequest[request] ??= []).add(image.id);
    }

    final owned = <_RasterRequest>{
      for (final asset in (authoredScene ?? scene).assets.values)
        _requestFor(asset, side),
      ...elementsByRequest.keys,
    };

    final pending = _pendingPreload;
    if (pending != null &&
        mapEquals(pending.requests, requests) &&
        setEquals(pending.owned, owned)) {
      return (generation: _preloadGeneration, pending: pending.future);
    }

    final generation = ++_preloadGeneration;
    _pendingPreload = null;
    _reconcilePaintImages(requests, owned);
    if (!_isCurrentPreloadRequest(generation)) {
      return (generation: generation, pending: null);
    }

    final missing = elementsByRequest.entries
        .where((entry) => !_resources.containsKey(entry.key))
        .toList();
    if (missing.isEmpty) return (generation: generation, pending: null);

    final future = _loadMissing(missing, owned, generation).whenComplete(() {
      if (_isCurrentPreloadRequest(generation)) _pendingPreload = null;
    });
    if (_isCurrentPreloadRequest(generation)) {
      _pendingPreload = (requests: requests, owned: owned, future: future);
    }
    return (generation: generation, pending: future);
  }

  Future<List<FlutterImageLoadFailure>> _loadMissing(
    List<MapEntry<_RasterRequest, List<ElementId>>> missing,
    Set<_RasterRequest> owned,
    int generation,
  ) async {
    final failures = <FlutterImageLoadFailure>[];
    final renderableSourceByRef = await _resolveRenderableSources(
      missing.map((entry) => entry.key.sourceRef).toSet(),
      failures,
    );

    if (!_isCurrentPreloadRequest(generation)) return const [];

    final decodeFailures = await Future.wait<FlutterImageLoadFailure?>([
      for (final entry in missing)
        _preloadRaster(
          entry.key,
          entry.value,
          generation: generation,
          renderableSource: renderableSourceByRef[entry.key.sourceRef],
        ),
    ]);

    if (!_isCurrentPreloadRequest(generation)) return const [];

    _pruneResources(owned);
    failures.addAll(decodeFailures.whereType<FlutterImageLoadFailure>());
    return List<FlutterImageLoadFailure>.unmodifiable(failures);
  }

  Future<FlutterImageLoadFailure?> _preloadRaster(
    _RasterRequest request,
    List<ElementId> ids, {
    required int generation,
    required String? renderableSource,
  }) async {
    if (!_isCurrentPreloadRequest(generation)) return null;

    // When a host resolver is installed, a missing result is authoritative.
    if (renderableSource == null || renderableSource.isEmpty) {
      _setPaintImages(ids, null);
      return null;
    }

    try {
      final baseProvider = sourceToProvider(renderableSource);

      final provider = request.width != null && request.height != null
          ? ResizeImage(
              baseProvider,
              width: request.width!,
              height: request.height!,
            )
          : baseProvider;

      final decoded = await _decoder(provider);

      if (!_isCurrentPreloadRequest(generation)) {
        decoded?.dispose();
        return null;
      }

      if (decoded == null) {
        _setPaintImages(ids, null);
        return FlutterImageLoadFailure(
          sourceRef: request.sourceRef,
          phase: FlutterImageLoadPhase.rasterDecode,
          reason: 'Decoder returned no image.',
        );
      }

      _resources[request] = decoded;
      _setPaintImages(ids, decoded);
      return null;
    } catch (error, stackTrace) {
      if (!_isCurrentPreloadRequest(generation)) {
        return null;
      }

      _setPaintImages(ids, null);
      return FlutterImageLoadFailure(
        sourceRef: request.sourceRef,
        phase: FlutterImageLoadPhase.rasterDecode,
        reason: 'Image provider or decoder threw.',
        cause: error,
        stackTrace: stackTrace,
      );
    }
  }

  void dispose() {
    if (_disposed) return;

    _disposed = true;
    _preloadGeneration++;
    _pendingPreload = null;

    final retainedImages = HashSet<ui.Image>.identity()
      ..addAll(_resources.values);

    for (final image in retainedImages) {
      image.dispose();
    }

    _images.clear();
    _resources.clear();

    _revision.dispose();
  }
}

List<ImageNode> _collectImageNodes(CanvasSceneDocument scene) {
  final result = <ImageNode>[];

  visitSceneNodes(
    scene,
    visit: (node) {
      if (node is ImageNode && node.assetId != null) {
        result.add(node);
      }
    },
  );

  return result;
}
