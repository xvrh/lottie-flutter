import 'dart:math' hide Point, Rectangle;
import 'dart:ui';

import 'package:vector_math/vector_math_64.dart';

import '../../composition.dart';
import '../../lottie_property.dart';
import '../../model/animatable/animatable_split_dimension_path_value.dart';
import '../../model/animatable/animatable_transform.dart';
import '../../model/layer/base_layer.dart';
import '../../utils.dart';
import '../../value/keyframe.dart';
import '../../value/lottie_value_callback.dart';
import '../../value/scale_xyz.dart';
import 'base_keyframe_animation.dart';
import 'double_keyframe_animation.dart';
import 'integer_keyframe_animation.dart';
import 'orientation_keyframe_animation.dart';
import 'path_keyframe.dart';
import 'point_keyframe_animation.dart';
import 'split_dimension_path_keyframe_animation.dart';

class TransformKeyframeAnimation {
  TransformKeyframeAnimation(AnimatableTransform animatableTransform)
    : _anchorPoint = animatableTransform.anchorPoint?.createAnimation(),
      _position = animatableTransform.position?.createAnimation(),
      _scale = animatableTransform.scale?.createAnimation(),
      _rotation = animatableTransform.rotation?.createAnimation(),
      _rotationX = animatableTransform.rotationX?.createAnimation(),
      _rotationY = animatableTransform.rotationY?.createAnimation(),
      _orientation = animatableTransform.orientation?.createAnimation(),
      _autoOrient = animatableTransform.isAutoOrient,
      _autoOrientDelta = _autoOrientDeltaFor(animatableTransform),
      _skew = animatableTransform.skew?.createAnimation(),
      _skewAngle = animatableTransform.skewAngle?.createAnimation(),
      _opacity = animatableTransform.opacity?.createAnimation(),
      _startOpacity = animatableTransform.startOpacity?.createAnimation(),
      _endOpacity = animatableTransform.endOpacity?.createAnimation() {
    if (_autoOrient) {
      // getMatrix() also reads the position one frame before and after the
      // current progress, where another keyframe may be playing.
      _position?.setNotifiesInConstantKeyframes();
    }
  }

  final _matrix = Matrix4.identity();
  late final _skewMatrix1 = Matrix4.identity();
  late final _skewMatrix2 = Matrix4.identity();
  late final _skewMatrix3 = Matrix4.identity();

  BaseKeyframeAnimation<Offset, Offset>? _anchorPoint;
  BaseKeyframeAnimation<Offset, Offset>? _position;
  BaseKeyframeAnimation<Offset, Offset>? _scale;
  BaseKeyframeAnimation<double, double>? _rotation;
  BaseKeyframeAnimation<double, double>? _rotationX;
  BaseKeyframeAnimation<double, double>? _rotationY;
  final OrientationKeyframeAnimation? _orientation;
  DoubleKeyframeAnimation? _skew;
  DoubleKeyframeAnimation? _skewAngle;

  BaseKeyframeAnimation<int, int>? _opacity;
  BaseKeyframeAnimation<int, int>? get opacity => _opacity;

  BaseKeyframeAnimation<double, double>? _startOpacity;
  BaseKeyframeAnimation<double, double>? get startOpacity => _startOpacity;

  BaseKeyframeAnimation<double, double>? _endOpacity;
  BaseKeyframeAnimation<double, double>? get endOpacity => _endOpacity;

  final bool _autoOrient;

  /// Progress equivalent of a single frame, used to derive the auto-orient angle.
  final double _autoOrientDelta;

  /// [_autoOrientDelta] for the positions given by a callback: always a frame,
  /// as the smaller delta is below the precision of a Flutter [Curve].
  late double _callbackAutoOrientDelta;

  static double _autoOrientDeltaFor(AnimatableTransform transform) {
    var position = transform.position;
    if (!transform.isAutoOrient ||
        position == null ||
        // Split dimensions don't expose their keyframes: fall back to a small
        // fixed delta.
        position is AnimatableSplitDimensionPathValue) {
      return 0.0001;
    }
    return _frameProgress(position.keyframes.firstOrNull?.composition);
  }

  static double _frameProgress(LottieComposition? composition) {
    var durationFrames = composition?.durationFrames ?? 0;
    return durationFrames > 0 ? 1 / durationFrames : 0.0001;
  }

  void addAnimationsToLayer(BaseLayer layer) {
    layer.addAnimation(_opacity);
    layer.addAnimation(_startOpacity);
    layer.addAnimation(_endOpacity);

    layer.addAnimation(_anchorPoint);
    layer.addAnimation(_position);
    layer.addAnimation(_scale);
    layer.addAnimation(_rotation);
    layer.addAnimation(_rotationX);
    layer.addAnimation(_rotationY);
    layer.addAnimation(_orientation);
    layer.addAnimation(_skew);
    layer.addAnimation(_skewAngle);
  }

  void addListener(void Function() listener) {
    _opacity?.addUpdateListener(listener);
    _startOpacity?.addUpdateListener(listener);
    _endOpacity?.addUpdateListener(listener);
    _anchorPoint?.addUpdateListener(listener);
    _position?.addUpdateListener(listener);
    _scale?.addUpdateListener(listener);
    _rotation?.addUpdateListener(listener);
    _rotationX?.addUpdateListener(listener);
    _rotationY?.addUpdateListener(listener);
    _orientation?.addUpdateListener(listener);
    _skew?.addUpdateListener(listener);
    _skewAngle?.addUpdateListener(listener);
  }

  void setProgress(double progress) {
    _opacity?.setProgress(progress);
    _startOpacity?.setProgress(progress);
    _endOpacity?.setProgress(progress);
    _anchorPoint?.setProgress(progress);
    _position?.setProgress(progress);
    _scale?.setProgress(progress);
    _rotation?.setProgress(progress);
    _rotationX?.setProgress(progress);
    _rotationY?.setProgress(progress);
    _orientation?.setProgress(progress);
    _skew?.setProgress(progress);
    _skewAngle?.setProgress(progress);
  }

  /// Compares the callbacks of the properties that [getMatrix] reads.
  void compareCallbackValues() {
    _anchorPoint?.compareCallbackValue();
    // A split position notifies each time the progress changes.
    if (_position is! SplitDimensionPathKeyframeAnimation) {
      _position?.compareCallbackValue();
    }
    _scale?.compareCallbackValue();
    _rotation?.compareCallbackValue();
    _rotationX?.compareCallbackValue();
    _rotationY?.compareCallbackValue();
    _skew?.compareCallbackValue();
    _skewAngle?.compareCallbackValue();
  }

  (Offset, double)? _lastOrientedPosition;

  bool _isOrientedPositionChanged() {
    var previous = _lastOrientedPosition;
    return _readOrientedPosition(_position!, isComparing: true) != previous;
  }

  /// The value of [position] and the angle of its path there, in radians.
  (Offset, double) _readOrientedPosition(
    BaseKeyframeAnimation<Offset, Offset> position, {
    bool isComparing = false,
  }) {
    var currentProgress = position.progress;
    var currentPosition = position.value;
    var repetition = position.loopRepetition;
    var delta = position.valueCallback?.isUserCallback ?? false
        ? _callbackAutoOrientDelta
        : _autoOrientDelta;
    var previousProgress = currentProgress - delta;
    var nextProgress = currentProgress + delta;
    if (isComparing) {
      // The callback may throw out of 0-1, for a frame that isn't even drawn.
      previousProgress = max(previousProgress, 0);
      nextProgress = min(nextProgress, 1);
    }
    // A centered difference over one frame. setProgress clamps to the keyframes range,
    // so this degrades to a one-sided difference on the first and last frame. A
    // looping position jumps back between two repetitions: the difference then stays
    // on the side of the current one.
    position.setProgress(previousProgress);
    var previousPosition = position.loopRepetition == repetition
        ? position.value
        : currentPosition;
    position.setProgress(nextProgress);
    var nextPosition = position.loopRepetition == repetition
        ? position.value
        : currentPosition;
    position
      ..setProgress(currentProgress)
      ..callbackComparison?.isDone = true;
    var dx = nextPosition.dx - previousPosition.dx;
    var dy = nextPosition.dy - previousPosition.dy;
    var angle = dx != 0 || dy != 0 ? atan2(dy, dx) : 0.0;
    return _lastOrientedPosition = (currentPosition, angle);
  }

  Matrix4 getMatrix() {
    _matrix.reset();

    if (_position != null) {
      final position = _position!.value;
      if (position.dx != 0 || position.dy != 0) {
        _matrix.translateByDouble(position.dx, position.dy, 0, 1);
      }
    }

    // If autoOrient is true, the layer follows the derivative of the position. The rotation
    // property is then applied on top of it, like After Effects does.
    if (_autoOrient) {
      if (_position case var position?) {
        var (_, angle) = _readOrientedPosition(position);
        if (angle != 0) {
          _matrix.rotateZ(angle);
        }
      }
    }

    // The rotations of lottie-web, in its order. BaseLayer flattens the matrix
    // once it is multiplied with the ones of the parents.
    if (_orientation != null) {
      _matrix.multiply(
        Matrix4.compose(Vector3.zero(), _orientation.value, Vector3.all(1)),
      );
    }
    if (_rotationX != null) {
      final rotationX = _rotationX!.value;
      if (rotationX != 0) {
        _matrix.rotateX(-radians(rotationX));
      }
    }
    if (_rotationY != null) {
      final rotationY = _rotationY!.value;
      if (rotationY != 0) {
        _matrix.rotateY(-radians(rotationY));
      }
    }
    if (_rotation != null) {
      final rotation = _rotation!.value;
      if (rotation != 0) {
        _matrix.rotateZ(rotation * pi / 180.0);
      }
    }

    if (_skew != null) {
      final mCos = _skewAngle == null
          ? 0.0
          : cos(radians(-_skewAngle!.value + 90));
      final mSin = _skewAngle == null
          ? 1.0
          : sin(radians(-_skewAngle!.value + 90));
      final aTan = tan(radians(_skew!.value));

      _skewMatrix1.setValues(
        mCos,
        -mSin,
        0,
        0,
        mSin,
        mCos,
        0,
        0,
        0,
        0,
        1,
        0,
        0,
        0,
        0,
        1, //
      );

      _skewMatrix2.setValues(
        1,
        aTan,
        0,
        0,
        0,
        1,
        0,
        0,
        0,
        0,
        1,
        0,
        0,
        0,
        0,
        1, //
      );

      _skewMatrix3.setValues(
        mCos,
        mSin,
        0,
        0,
        -mSin,
        mCos,
        0,
        0,
        0,
        0,
        1,
        0,
        0,
        0,
        0,
        1, //
      );

      _skewMatrix2.multiply(_skewMatrix1);
      _skewMatrix3.multiply(_skewMatrix2);
      _matrix.multiply(_skewMatrix3);
    }

    if (_scale != null) {
      final scale = _scale!.value;
      // A value callback gives no Z.
      final scaleZ = scale is ScaleXYZ ? scale.dz : 1.0;
      if (scale.dx != 1 || scale.dy != 1 || scaleZ != 1) {
        _matrix.scaleByDouble(scale.dx, scale.dy, scaleZ, 1);
      }
    }

    if (_anchorPoint != null) {
      final anchorPoint = _anchorPoint!.value;
      if (anchorPoint.dx != 0 || anchorPoint.dy != 0) {
        _matrix.translateByDouble(-anchorPoint.dx, -anchorPoint.dy, 0, 1);
      }
    }

    return _matrix;
  }

  /// TODO: see if we can use this for the main {@link #getMatrix()} method.
  Matrix4 getMatrixForRepeater(double amount) {
    final position = _position?.value;
    final scale = _scale?.value;

    _matrix.setIdentity();

    if (position != null) {
      _matrix.translateByDouble(
        position.dx * amount,
        position.dy * amount,
        0,
        1,
      );
    }

    if (scale != null) {
      _matrix.scaleByDouble(
        pow(scale.dx, amount).toDouble(),
        pow(scale.dy, amount).toDouble(),
        pow(scale.dx, amount).toDouble(),
        1,
      );
    }

    if (_rotation != null) {
      final rotation = _rotation!.value;
      final anchorPoint = _anchorPoint?.value ?? Offset.zero;
      _matrix
        ..translateByDouble(anchorPoint.dx, anchorPoint.dy, 0, 1)
        ..rotateZ(radians(rotation * amount))
        ..translateByDouble(-anchorPoint.dx, -anchorPoint.dy, 0, 1);
    }

    if (_rotationY != null) {
      final rotationY = _rotationY!.value * amount;
      if (rotationY != 0) {
        _matrix.scaleByDouble(cos(radians(rotationY)), 1, 1, 1);
      }
    }
    if (_rotationX != null) {
      final rotationX = _rotationX!.value * amount;
      if (rotationX != 0) {
        _matrix.scaleByDouble(1, cos(radians(rotationX)), 1, 1);
      }
    }

    return _matrix;
  }

  /// Sets the callback of [property]. [layer] is the one that gives its progress
  /// to this transform.
  bool applyValueCallback<T>(
    BaseLayer layer,
    T property,
    LottieValueCallback<T>? callback,
  ) {
    A addToLayer<A extends BaseKeyframeAnimation>(A animation) {
      layer.addAnimation(animation);
      return animation
        ..setProgress(layer.progress)
        ..addUpdateListener(layer.invalidateSelf);
    }

    // With a PathKeyframe, like in a file, the progress can go beyond 0-1.
    PointKeyframeAnimation newPoint() => addToLayer(
      PointKeyframeAnimation([
        PathKeyframe(
          layer.layerModel.composition,
          Keyframe.nonAnimated(Offset.zero),
        ),
      ]),
    );
    PointKeyframeAnimation newScale() => addToLayer(
      PointKeyframeAnimation([Keyframe.nonAnimated(const Offset(1, 1))]),
    );
    DoubleKeyframeAnimation newDouble(double value) =>
        addToLayer(DoubleKeyframeAnimation([Keyframe.nonAnimated(value)]));
    IntegerKeyframeAnimation newInteger(int value) =>
        addToLayer(IntegerKeyframeAnimation([Keyframe.nonAnimated(value)]));

    if (property == LottieProperty.transformAnchorPoint) {
      _anchorPoint ??= newPoint();
      _anchorPoint!.setValueCallback(callback as LottieValueCallback<Offset>?);
    } else if (property == LottieProperty.transformPosition) {
      _position ??= newPoint();
      _position!.setValueCallback(callback as LottieValueCallback<Offset>?);
      _callbackAutoOrientDelta = _frameProgress(layer.layerModel.composition);
      if (_autoOrient) {
        _position!.callbackComparison?.isValueChanged =
            _isOrientedPositionChanged;
      }
    } else if (property == LottieProperty.transformScale) {
      _scale ??= newScale();
      _scale!.setValueCallback(callback as LottieValueCallback<Offset>?);
    } else if (property == LottieProperty.transformRotation) {
      _rotation ??= newDouble(0);
      _rotation!.setValueCallback(callback as LottieValueCallback<double>?);
    } else if (property == LottieProperty.transformOpacity) {
      _opacity ??= newInteger(100);
      _opacity!.setValueCallback(callback as LottieValueCallback<int>?);
    } else if (property == LottieProperty.transformStartOpacity) {
      _startOpacity ??= newDouble(100);
      _startOpacity!.setValueCallback(callback as LottieValueCallback<double>?);
    } else if (property == LottieProperty.transformEndOpacity) {
      _endOpacity ??= newDouble(100);
      _endOpacity!.setValueCallback(callback as LottieValueCallback<double>?);
    } else if (property == LottieProperty.transformRotationX) {
      _rotationX ??= newDouble(0);
      _rotationX!.setValueCallback(callback as LottieValueCallback<double>?);
    } else if (property == LottieProperty.transformRotationY) {
      _rotationY ??= newDouble(0);
      _rotationY!.setValueCallback(callback as LottieValueCallback<double>?);
    } else if (property == LottieProperty.transformSkew) {
      _skew ??= newDouble(0);
      _skew!.setValueCallback(callback as LottieValueCallback<double>?);
    } else if (property == LottieProperty.transformSkewAngle) {
      _skewAngle ??= newDouble(0);
      _skewAngle!.setValueCallback(callback as LottieValueCallback<double>?);
    } else {
      return false;
    }

    return true;
  }
}
