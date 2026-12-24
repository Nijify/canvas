// Path: packages/canvas_renderer_flutter/lib/src/images/flutter_image_adapters.dart
// Flutter ImageProvider adapter utilities.
//
// These helpers are shared by FlutterImagePool and the optional public
// canvas_renderer_flutter_image_providers.dart barrel.

import 'dart:async';
import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:canvas_core/canvas_core_runtime.dart'
    show
        CanvasBlobUrlAssetRef,
        CanvasDataUriAssetRef,
        CanvasFileAssetRef,
        CanvasRawAssetRef,
        CanvasSchemeAssetRef,
        CanvasUrlAssetRef,
        parseCanvasAssetRef;
import 'package:canvas_renderer_flutter/src/images/flutter_file_image_provider.dart'
    show fileImageProvider;
import 'package:flutter/widgets.dart';

bool _looksLikeFlutterAssetPath(String source) {
  return source.startsWith('assets/') || source.startsWith('packages/');
}

/// Converts common canvas image refs into Flutter [ImageProvider]s.
///
/// App-specific refs such as `media:...` should be resolved by the host before
/// reaching this helper.
ImageProvider<Object> sourceToProvider(String source) {
  final raw = source.trim();
  final lower = raw.toLowerCase();

  // Standard inline image data. This must never fall through to
  // fileImageProvider on web.
  if (lower.startsWith('data:')) {
    final data = UriData.parse(raw);
    final bytes = data.contentAsBytes();
    return MemoryImage(Uint8List.fromList(bytes));
  }

  final ref = parseCanvasAssetRef(raw);

  if (ref is CanvasUrlAssetRef || ref is CanvasBlobUrlAssetRef) {
    return NetworkImage(ref.raw);
  }

  if (ref is CanvasDataUriAssetRef) {
    final data = UriData.parse(ref.raw);
    final bytes = data.contentAsBytes();
    return MemoryImage(Uint8List.fromList(bytes));
  }

  if (ref is CanvasSchemeAssetRef && ref.scheme == 'asset') {
    return AssetImage(ref.payload);
  }

  if (ref is CanvasFileAssetRef) {
    return fileImageProvider(ref.raw);
  }

  if (ref is CanvasRawAssetRef && _looksLikeFlutterAssetPath(ref.raw)) {
    return AssetImage(ref.raw);
  }

  return fileImageProvider(ref.raw);
}

ImageProvider<Object> withSize(
  ImageProvider<Object> base, {
  int? width,
  int? height,
}) {
  if (width == null && height == null) return base;

  // IMPORTANT: never pass both; it can distort aspect ratio across platforms.
  if (width != null && height != null) {
    final side = math.max(width, height);
    return ResizeImage(base, width: side);
  }

  return ResizeImage(base, width: width, height: height);
}

/// Resolves [provider] into an independently owned [ui.Image] handle.
///
/// The returned handle must be disposed by its eventual owner.
/// Provider, image-stream, and clone failures complete with the original error
/// and available stack trace rather than returning null.
Future<ui.Image?> toUiImage(ImageProvider<Object> provider) {
  final completer = Completer<ui.Image?>();
  final stream = provider.resolve(const ImageConfiguration());

  var completed = false;
  late final ImageStreamListener listener;

  void complete(ui.Image? image) {
    if (completed) {
      image?.dispose();
      return;
    }

    completed = true;
    stream.removeListener(listener);
    completer.complete(image);
  }

  void fail(Object error, StackTrace? stackTrace) {
    if (completed) return;

    completed = true;
    stream.removeListener(listener);
    completer.completeError(error, stackTrace);
  }

  listener = ImageStreamListener(
    (ImageInfo info, _) {
      if (completed) {
        info.dispose();
        return;
      }

      ui.Image? retained;

      try {
        retained = info.image.clone();
      } catch (error, stackTrace) {
        fail(error, stackTrace);
      } finally {
        // The callback-delivered ImageInfo is no longer retained.
        info.dispose();
      }

      complete(retained);
    },
    onError: (error, stackTrace) {
      fail(error, stackTrace);
    },
  );

  stream.addListener(listener);
  return completer.future;
}
