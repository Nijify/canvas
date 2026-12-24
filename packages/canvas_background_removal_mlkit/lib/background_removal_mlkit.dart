// Path: packages/canvas_background_removal_mlkit/lib/background_removal_mlkit.dart
library;

export 'src/unsupported_bg_remover.dart'
    if (dart.library.io) 'src/ml_kit_bg_remover.dart'
    show createBackgroundRemovalByteProcessor;
