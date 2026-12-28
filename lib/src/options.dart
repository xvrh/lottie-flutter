class LottieOptions {
  /// Enable merge path support.
  ///
  /// Combining the shapes takes some time at each frame. When this is disabled, the merge paths
  /// are ignored and the shapes are drawn as they are.
  final bool enableMergePaths;

  /// Enable layer-level opacity.
  ///
  /// Add the ability to render opacity on the layer level rather than the shape level.
  /// Opacity is normally applied directly to a shape. In cases where translucent shapes overlap,
  /// applying opacity to a layer will be more accurate at the expense of performance.
  /// Details: https://github.com/airbnb/lottie-android/issues/902
  final bool enableApplyingOpacityToLayers;

  LottieOptions({
    this.enableMergePaths = false,
    this.enableApplyingOpacityToLayers = false,
  });
}
