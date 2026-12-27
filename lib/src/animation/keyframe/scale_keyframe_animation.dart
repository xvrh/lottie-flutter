import 'dart:ui';

import '../../value/keyframe.dart';
import '../../value/scale_xyz.dart';
import 'point_keyframe_animation.dart';

class ScaleKeyframeAnimation extends PointKeyframeAnimation {
  ScaleKeyframeAnimation(super.keyframes, {super.loop});

  @override
  Offset getLoopValue(
    Keyframe<Offset> keyframe,
    double xProgress,
    double yProgress,
  ) {
    var scale = super.getLoopValue(keyframe, xProgress, yProgress);
    var start = keyframe.startValue;
    var end = keyframe.endValue;
    if (start is ScaleXYZ && end is ScaleXYZ) {
      return ScaleXYZ(
        scale.dx,
        scale.dy,
        start.dz + xProgress * (end.dz - start.dz),
      );
    }
    return scale;
  }
}
