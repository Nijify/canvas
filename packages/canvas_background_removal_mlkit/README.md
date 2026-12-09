# canvas_background_removal_mlkit

Unpublished opt-in Android processor based on Google ML Kit Subject Segmentation.
The host must include the Android manifest metadata
`com.google.mlkit.vision.DEPENDENCIES=subject_segment` for model delivery.
Use `createBackgroundRemovalByteProcessor()` in a
`CanvasBackgroundRemovalPort`. The shared package validates raster outputs.
Other platforms return a typed unsupported provider failure. Models may need
time to become available through Google Play services.

## iOS build compatibility

Subject segmentation remains Android-only. On iOS, the upstream Flutter
plugins provide Swift Package Manager integration (including the subject
segmentation stub) with an iOS 15.0 deployment target. The Commons package
uses a community-maintained ML Kit Swift package distribution, so native
ML Kit dependencies may still be linked on iOS.

Use subject segmentation 0.3.2 or compatible. Commons is resolved transitively
by the upstream plugin; verify the resolved versions against the consuming
application's native dependency requirements.
A consuming application's complete native dependency graph must support
SwiftPM to build without CocoaPods. This does not enable iOS background
removal. The Android model delivery configuration is unchanged.
