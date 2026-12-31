import '../../value/keyframe.dart';
import '../../value/lottie_value_callback.dart';
import 'base_keyframe_animation.dart';

class ValueCallbackKeyframeAnimation<K extends Object, A extends Object?>
    extends BaseKeyframeAnimation<K, A> {
  /// Passed to the callback as the start and end value, and used when the
  /// callback returns null.
  A valueCallbackValue;

  ValueCallbackKeyframeAnimation(
    LottieValueCallback<A>? valueCallback,
    this.valueCallbackValue,
  ) : super([]) {
    setValueCallback(valueCallback);
  }

  @override
  void setProgress(double progress) {
    if (progress == this.progress) return;
    this.progress = progress;
    if (valueCallback?.isUserCallback ?? false) {
      notifyListeners();
    }
  }

  /// If this doesn't return 1, then {@link #setProgress(float)} will always clamp the progress
  /// to 0.
  @override
  double getEndProgress() {
    return 1.0;
  }

  @override
  void notifyListeners() {
    if (valueCallback != null) {
      super.notifyListeners();
    }
  }

  @override
  A get value {
    return valueCallback!.getValueInternal(
          0.0,
          0.0,
          valueCallbackValue,
          valueCallbackValue,
          progress,
          progress,
          progress,
        ) ??
        valueCallbackValue;
  }

  @override
  A getValue(Keyframe<K> keyframe, double keyframeProgress) {
    return value;
  }
}
