import 'package:flutter/foundation.dart';

/// Data class for use with {@link LottieValueCallback}.
class LottieFrameInfo<T> {
  final double startFrame;
  final double? endFrame;
  final T? startValue;
  final T? endValue;
  final double linearKeyframeProgress;
  final double interpolatedKeyframeProgress;
  final double overallProgress;

  /// [interpolatedKeyframeProgress] for the vertical dimension of a point, when
  /// it eases apart from the horizontal one.
  @internal
  final double yInterpolatedKeyframeProgress;

  LottieFrameInfo(
    this.startFrame,
    this.endFrame,
    this.startValue,
    this.endValue,
    this.linearKeyframeProgress,
    this.interpolatedKeyframeProgress,
    this.overallProgress, {
    double? yInterpolatedKeyframeProgress,
  }) : yInterpolatedKeyframeProgress =
           yInterpolatedKeyframeProgress ?? interpolatedKeyframeProgress;
}
