import 'dart:math';

import 'package:vector_math/vector_math_64.dart';

import '../../value/keyframe.dart';
import 'keyframe_animation.dart';

class OrientationKeyframeAnimation extends KeyframeAnimation<Quaternion> {
  OrientationKeyframeAnimation(super.keyframes, {super.loop});

  @override
  Quaternion getValue(Keyframe<Quaternion> keyframe, double keyframeProgress) {
    // Like lottie-web, which ignores the easing of an orientation.
    return _slerp(
      keyframe.startValue!,
      keyframe.endValue!,
      getLinearCurrentKeyframeProgress(),
    );
  }

  /// Turns from [from] to [to] at a constant speed, the short way around.
  static Quaternion _slerp(Quaternion from, Quaternion to, double t) {
    var cosine = from.x * to.x + from.y * to.y + from.z * to.z + from.w * to.w;
    if (cosine < 0) {
      cosine = -cosine;
      to = -to;
    }
    var fromScale = 1 - t;
    var toScale = t;
    // Closer than that, the sine is too small to divide by.
    if (cosine < 0.999999) {
      var angle = acos(cosine);
      fromScale = sin(fromScale * angle) / sin(angle);
      toScale = sin(toScale * angle) / sin(angle);
    }
    return from.scaled(fromScale) + to.scaled(toScale);
  }
}
