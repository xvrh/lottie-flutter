import '../animation/keyframe/base_keyframe_animation.dart';
import 'lottie_frame_info.dart';

/// Allows you to set a callback on a resolved {@link com.airbnb.lottie.model.KeyPath} to modify
/// its animation values at runtime.
class LottieValueCallback<T> {
  LottieValueCallback(this._value);

  /// The animations that use this callback: a key path can match several.
  final _animations = <BaseKeyframeAnimation>[];

  /// This can be set with {@link #setValue(Object)} to use a value instead of deferring
  /// to the callback.
  ///*/
  T? _value;
  T? get value => _value;

  T Function(LottieFrameInfo<T>)? callback;

  /// Whether [callback] adds a `relative` value to the original animation.
  bool isRelative = false;

  /// Whether the values come from a [callback] of the user.
  bool get isUserCallback => callback != null && !isRelative;

  /// Whether this gives a value: it no longer does once its delegate is removed.
  bool get isSet => _value != null || callback != null;

  /// Override this if you haven't set a static value in the constructor or with setValue.
  ///
  /// Return null to resort to the default value.
  T? getValue(LottieFrameInfo<T> frameInfo) {
    if (callback != null) {
      return callback!(frameInfo);
    }

    return value;
  }

  void setValue(T? value) {
    _value = value;
    for (var animation in _animations) {
      animation.notifyListeners();
    }
  }

  T? getValueInternal(
    double startFrame,
    double? endFrame,
    T? startValue,
    T? endValue,
    double linearKeyframeProgress,
    double interpolatedKeyframeProgress,
    double overallProgress, {
    double? yInterpolatedKeyframeProgress,
  }) {
    return getValue(
      LottieFrameInfo<T>(
        startFrame,
        endFrame,
        startValue,
        endValue,
        linearKeyframeProgress,
        interpolatedKeyframeProgress,
        overallProgress,
        yInterpolatedKeyframeProgress: yInterpolatedKeyframeProgress,
      ),
    );
  }

  void addAnimation(BaseKeyframeAnimation animation) {
    _animations.add(animation);
  }

  void removeAnimation(BaseKeyframeAnimation animation) {
    _animations.remove(animation);
  }
}
