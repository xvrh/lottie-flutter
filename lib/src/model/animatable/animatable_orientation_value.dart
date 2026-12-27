import 'package:vector_math/vector_math_64.dart';

import '../../animation/keyframe/orientation_keyframe_animation.dart';
import 'base_animatable_value.dart';

class AnimatableOrientationValue
    extends BaseAnimatableValue<Quaternion, Quaternion> {
  AnimatableOrientationValue.fromKeyframes(super.keyframes, {super.loop})
    : super.fromKeyframes();

  @override
  OrientationKeyframeAnimation createAnimation() {
    return OrientationKeyframeAnimation(keyframes, loop: loop);
  }
}
