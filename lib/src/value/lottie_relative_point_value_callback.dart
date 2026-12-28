import 'dart:ui';

import 'lottie_frame_info.dart';

Offset Function(LottieFrameInfo<Offset>) relativeOffsetValueCallback(
  Offset offset,
) {
  return (LottieFrameInfo<Offset> frameInfo) {
    Offset pointAt(double progress) =>
        Offset.lerp(frameInfo.startValue, frameInfo.endValue, progress)!;

    return Offset(
      pointAt(frameInfo.interpolatedKeyframeProgress).dx,
      pointAt(frameInfo.yInterpolatedKeyframeProgress).dy,
    ).translate(offset.dx, offset.dy);
  };
}
