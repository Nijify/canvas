// Path: packages/canvas_renderer_flutter/lib/src/images/flutter_image_pool.dart

import 'dart:collection';
import 'dart:ui' as ui;

import 'package:canvas_core/canvas_core_runtime.dart';
import 'package:canvas_renderer_flutter/src/images/flutter_image_adapters.dart';
import 'package:flutter/foundation.dart'
    show ValueListenable, ValueNotifier, mapEquals;
import 'package:flutter/widgets.dart' show ImageProvider, ResizeImage;

/// Decodes an [ImageProvider] into an independently owned image handle.
///
/// A non-null image returned by this function transfers ownership of that
/// handle to [FlutterImagePool]. The pool will dispose it when no element
/// retains it, or when the pool is disposed.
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

typedef _RasterRequest = ({String sourceRef, int? width, int? height});

class _DecodedRaster {
  const _DecodedRaster(this.request, this.image);

  final _RasterRequest request;
  final ui.Image image;
}

/// Owns all Flutter image state associated with one editor/rendering surface.
///
/// Asset dimensions stay in the scene. The pool shares decoded raster handles
/// across elements with matching source references and decode dimensions.
///
/// One pool must not be shared between unrelated documents because its state is
/// keyed by document-local [ElementId] values.
class FlutterImagePool {
  FlutterImagePool({this.resolver, FlutterImageDecoder decoder = toUiImage})
    : _decoder = decoder;

  final CanvasImageAssetResolver? resolver;

  final FlutterImageDecoder _decoder;

  // Paint projection of the image resource references below.
  final Map<ElementId, ui.Image?> _images = <ElementId, ui.Image?>{};

  /// Live, read-only view of the currently decoded images.
  ///
  /// Consumers that retain this map continue to observe later pool updates.
  late final Map<ElementId, ui.Image?> images =
      UnmodifiableMapView<ElementId, ui.Image?>(_images);

  final _resourceRefs = <ElementId, _DecodedRaster>{};

  final ValueNotifier<int> _revision = ValueNotifier<int>(0);

  /// Repaint-only notification.
  ValueListenable<int> get revision => _revision;

  int _preloadGeneration = 0;

  bool _disposed = false;

  bool _isCurrentPreloadRequest(int generation) {
    return !_disposed && generation == _preloadGeneration;
  }

  void _bumpRevision() {
    if (_disposed) return;
    _revision.value++;
  }

  void _replaceResourceRefs(Map<ElementId, _DecodedRaster> next) {
    if (mapEquals(_resourceRefs, next)) return;

    final previousImages = HashSet<ui.Image>.identity()
      ..addAll(_resourceRefs.values.map((raster) => raster.image));
    final retainedImages = HashSet<ui.Image>.identity()
      ..addAll(next.values.map((raster) => raster.image));

    _resourceRefs
      ..clear()
      ..addAll(next);
    _images
      ..clear()
      ..addEntries(
        next.entries.map((entry) => MapEntry(entry.key, entry.value.image)),
      );

    for (final image in previousImages) {
      if (!retainedImages.contains(image)) image.dispose();
    }

    _bumpRevision();
  }

  void _setResourceRefs(List<ElementId> ids, _DecodedRaster? raster) {
    final next = Map.of(_resourceRefs);
    for (final id in ids) {
      if (raster == null) {
        next.remove(id);
      } else {
        next[id] = raster;
      }
    }
    _replaceResourceRefs(next);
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

  void _reconcileResourceRefs(Map<ElementId, _RasterRequest> requests) {
    final existingByRequest = {
      for (final raster in _resourceRefs.values) raster.request: raster,
    };
    final next = <ElementId, _DecodedRaster>{};

    for (final entry in requests.entries) {
      final existing = existingByRequest[entry.value];
      final previous = _resourceRefs[entry.key];
      if (existing != null) {
        next[entry.key] = existing;
      } else if (previous != null &&
          previous.request.sourceRef == entry.value.sourceRef) {
        // Keep a same-source raster visible while its new size is decoding.
        next[entry.key] = previous;
      }
    }

    _replaceResourceRefs(next);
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
    _replaceResourceRefs({
      for (final entry in _resourceRefs.entries)
        if (!refs.contains(entry.value.request.sourceRef))
          entry.key: entry.value,
    });
  }

  /// Decodes raster images for painting.
  ///
  /// Logical source references identify stable content until invalidated.
  /// Ready resources with matching decode dimensions are reused without
  /// resolving their access URLs again.
  ///
  /// Returns immutable, operation-local failures without making interactive
  /// loading strict. Superseded or disposed operations return an empty list.
  Future<List<FlutterImageLoadFailure>> preloadScene(
    CanvasSceneDocument scene, {
    int? targetW,
    int? targetH,
  }) async {
    if (_disposed) return const [];

    requireCanvasSceneIntegrity(scene);
    final generation = ++_preloadGeneration;

    final side = _decodeSide(targetW, targetH);
    final requests = <ElementId, _RasterRequest>{};
    final elementsByRequest = <_RasterRequest, List<ElementId>>{};

    for (final image in _collectImageNodes(scene)) {
      final asset = scene.assets[image.assetId]!;
      final dimensions = _decodeDims(side, asset.intrinsicSize);
      final request = (
        sourceRef: asset.sourceRef.trim(),
        width: dimensions.width,
        height: dimensions.height,
      );
      requests[image.id] = request;
      (elementsByRequest[request] ??= []).add(image.id);
    }

    _reconcileResourceRefs(requests);
    if (!_isCurrentPreloadRequest(generation)) return const [];

    final missing = elementsByRequest.entries
        .where(
          (entry) => _resourceRefs[entry.value.first]?.request != entry.key,
        )
        .toList();
    if (missing.isEmpty) return const [];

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
      _setResourceRefs(ids, null);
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
        _setResourceRefs(ids, null);
        return FlutterImageLoadFailure(
          sourceRef: request.sourceRef,
          phase: FlutterImageLoadPhase.rasterDecode,
          reason: 'Decoder returned no image.',
        );
      }

      _setResourceRefs(ids, _DecodedRaster(request, decoded));
      return null;
    } catch (error, stackTrace) {
      if (!_isCurrentPreloadRequest(generation)) {
        return null;
      }

      _setResourceRefs(ids, null);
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

    final retainedImages = HashSet<ui.Image>.identity()
      ..addAll(_images.values.whereType<ui.Image>());

    for (final image in retainedImages) {
      image.dispose();
    }

    _images.clear();
    _resourceRefs.clear();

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
