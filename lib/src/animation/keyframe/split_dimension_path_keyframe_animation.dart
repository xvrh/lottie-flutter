import 'dart:ui';

import '../../value/keyframe.dart';
import 'base_keyframe_animation.dart';

class SplitDimensionPathKeyframeAnimation
    extends BaseKeyframeAnimation<Offset, Offset> {
  late Offset _point;
  final BaseKeyframeAnimation<double, double> _xAnimation;
  final BaseKeyframeAnimation<double, double> _yAnimation;

  SplitDimensionPathKeyframeAnimation(this._xAnimation, this._yAnimation)
    : super(<Keyframe<Offset>>[]) {
    // We need to call an initial setProgress so point gets set with the initial value.
    setProgress(progress);
  }

  @override
  void setProgress(double progress) {
    this.progress = progress;
    _xAnimation.setProgress(progress);
    _yAnimation.setProgress(progress);
    _point = Offset(_xAnimation.value, _yAnimation.value);
    for (var i = 0; i < listeners.length; i++) {
      listeners[i]();
    }
  }

  /// Only known for a callback: without one, an auto-oriented layer still turns
  /// back for a frame where the loop jumps.
  @override
  int get loopRepetition => valueCallback?.isUserCallback ?? false
      ? _xAnimation.loopRepetition + _yAnimation.loopRepetition
      : 0;

  @override
  Offset get value {
    // x and y have their own keyframes: like ValueCallbackKeyframeAnimation,
    // the callback is given the current value and the overall progress.
    return valueCallback?.getValueInternal(
          0.0,
          0.0,
          _point,
          _point,
          progress,
          progress,
          progress,
        ) ??
        _point;
  }

  @override
  Offset getValue(Keyframe<Offset> keyframe, double keyframeProgress) {
    return _point;
  }
}
