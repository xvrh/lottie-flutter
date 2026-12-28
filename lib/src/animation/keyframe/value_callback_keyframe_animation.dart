import 'dart:ui';

import 'package:flutter/foundation.dart';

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
    this.progress = progress;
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

  A? _lastValue;

  @override
  bool hasNewValue() {
    var previousValue = _lastValue;
    var value = this.value;
    return value is List && previousValue is List
        ? !listEquals(value, previousValue)
        : value != previousValue;
  }

  @override
  A get value {
    // The callback may change the list that it receives.
    var callbackValue = switch (valueCallbackValue) {
      List<Color> colors => List.of(colors) as A,
      var value => value,
    };
    return _lastValue =
        valueCallback!.getValueInternal(
          0.0,
          0.0,
          callbackValue,
          callbackValue,
          progress,
          progress,
          progress,
        ) ??
        callbackValue;
  }

  @override
  A getValue(Keyframe<K> keyframe, double keyframeProgress) {
    return value;
  }
}
