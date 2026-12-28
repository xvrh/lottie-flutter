import 'dart:ui';

import 'package:vector_math/vector_math_64.dart';

import '../composition.dart';
import '../model/animatable/animatable_double_value.dart';
import '../model/animatable/animatable_integer_value.dart';
import '../model/animatable/animatable_orientation_value.dart';
import '../model/animatable/animatable_path_value.dart';
import '../model/animatable/animatable_scale_value.dart';
import '../model/animatable/animatable_split_dimension_path_value.dart';
import '../model/animatable/animatable_transform.dart';
import '../model/animatable/animatable_value.dart';
import '../model/keyframe_loop.dart';
import '../value/keyframe.dart';
import '../value/scale_xyz.dart';
import 'animatable_path_value_parser.dart';
import 'float_parser.dart';
import 'integer_parser.dart';
import 'keyframes_parser.dart';
import 'moshi/json_reader.dart';
import 'scale_xy_parser.dart';
import 'slots_parser.dart';
import 'value_parser.dart';

class AnimatableTransformParser {
  AnimatableTransformParser._();

  static final JsonReaderOptions _names = JsonReaderOptions.of([
    'a',
    'p',
    's',
    'rz',
    'r',
    'o',
    'so',
    'eo',
    'sk',
    'sa',
    'rx',
    'ry',
    'or',
  ]);

  static AnimatableTransform parse(
    JsonReader reader,
    LottieComposition composition,
  ) {
    AnimatablePathValue? anchorPoint;
    AnimatableValue<Offset, Offset>? position;
    AnimatableScaleValue? scale;
    AnimatableDoubleValue? rotation;
    AnimatableDoubleValue? rotationX;
    AnimatableDoubleValue? rotationY;
    AnimatableOrientationValue? orientation;
    AnimatableIntegerValue? opacity;
    AnimatableDoubleValue? startOpacity;
    AnimatableDoubleValue? endOpacity;
    AnimatableDoubleValue? skew;
    AnimatableDoubleValue? skewAngle;

    var isObject = reader.peek() == Token.beginObject;
    if (isObject) {
      reader.beginObject();
    }
    while (reader.hasNext()) {
      var name = reader.selectName(_names);
      if (reader.peek() == Token.nullToken) {
        reader.skipValue();
        continue;
      }
      switch (name) {
        case 0:
          anchorPoint = AnimatablePathValueParser.parseProperty(
            reader,
            composition,
          );
        case 1:
          position = AnimatablePathValueParser.parseSplitPath(
            reader,
            composition,
          );
        case 2:
          scale = _parseProperty(
            reader,
            composition,
            scaleXYParser,
            AnimatableScaleValue.fromKeyframes,
          );
        case 3:
        case 4:
          // Both "rz" (3D Z rotation) and "r" (2D rotation) feed the Z rotation.
          // Sometimes split path rotation gets exported like:
          //         "rz": {
          //           "a": 1,
          //           "k": [
          //             {}
          //           ]
          //         },
          // which doesn't parse to a real keyframe.
          var value = _parseFloat(reader, composition);
          if (value == null) {
            continue;
          }
          rotation = value;
          if (rotation.keyframes.isEmpty) {
            rotation.keyframes.add(
              Keyframe(
                composition,
                startValue: 0.0,
                endValue: 0.0,
                startFrame: 0.0,
                endFrame: composition.endFrame,
              ),
            );
          } else if (rotation.keyframes.first.startValue == null) {
            rotation.keyframes.first = Keyframe(
              composition,
              startValue: 0.0,
              endValue: 0.0,
              startFrame: 0.0,
              endFrame: composition.endFrame,
            );
          }
        case 5:
          opacity = _parseProperty(
            reader,
            composition,
            integerParser,
            AnimatableIntegerValue.fromKeyframes,
          );
        case 6:
          startOpacity = _parseFloat(reader, composition);
        case 7:
          endOpacity = _parseFloat(reader, composition);
        case 8:
          skew = _parseFloat(reader, composition);
        case 9:
          skewAngle = _parseFloat(reader, composition);
        case 10:
          rotationX = _parseFloat(reader, composition);
        case 11:
          rotationY = _parseFloat(reader, composition);
        case 12:
          orientation = _parseOrientation(reader, composition);
        default:
          reader.skipName();
          reader.skipValue();
      }
    }
    if (isObject) {
      reader.endObject();
    }

    // Like lottie-web, for which a transform without "rx" is a 2D one.
    if (rotationX == null || isOrientationIdentity(orientation)) {
      orientation = null;
    }
    if (isAnchorPointIdentity(anchorPoint)) {
      anchorPoint = null;
    }
    if (isPositionIdentity(position)) {
      position = null;
    }
    if (isRotationIdentity(rotation)) {
      rotation = null;
    }
    if (isRotationIdentity(rotationX)) {
      rotationX = null;
    }
    if (isRotationIdentity(rotationY)) {
      rotationY = null;
    }
    if (isScaleIdentity(scale)) {
      scale = null;
    }
    if (isSkewIdentity(skew)) {
      skew = null;
    }
    if (isSkewAngleIdentity(skewAngle)) {
      skewAngle = null;
    }
    return AnimatableTransform(
      anchorPoint: anchorPoint,
      position: position,
      scale: scale,
      rotation: rotation,
      rotationX: rotationX,
      rotationY: rotationY,
      orientation: orientation,
      opacity: opacity,
      startOpacity: startOpacity,
      endOpacity: endOpacity,
      skew: skew,
      skewAngle: skewAngle,
    );
  }

  static AnimatableDoubleValue? _parseFloat(
    JsonReader reader,
    LottieComposition composition,
  ) {
    return _parseProperty(
      reader,
      composition,
      floatParser,
      AnimatableDoubleValue.fromKeyframes,
    );
  }

  /// Returns null for a property without a value, as if it wasn't in the file.
  static A? _parseProperty<T, A>(
    JsonReader reader,
    LottieComposition composition,
    ValueParser<T> valueParser,
    A Function(List<Keyframe<T>> keyframes, {KeyframeLoop? loop}) create,
  ) {
    var parsed = KeyframesParser.parseOptional(
      reader,
      composition,
      valueParser,
    );
    return parsed == null ? null : create(parsed.keyframes, loop: parsed.loop);
  }

  /// Parses the orientation of a 3D layer. A value that can't be read is ignored:
  /// it must not prevent the animation from loading.
  static AnimatableOrientationValue? _parseOrientation(
    JsonReader reader,
    LottieComposition composition,
  ) {
    // Read from a copy, as an error leaves the reader in the middle of the value.
    var json = SlotsParser.copyValue(reader);
    try {
      var orientation = _parseProperty(
        JsonReader.fromBytes(json),
        composition,
        _orientationParser,
        AnimatableOrientationValue.fromKeyframes,
      );
      if (orientation != null &&
          orientation.keyframes.isNotEmpty &&
          orientation.keyframes.every(
            (k) => k.startValue != null && k.endValue != null,
          )) {
        return orientation;
      }
    } catch (e) {
      composition.addWarning('Invalid orientation: $e');
    }
    return null;
  }

  static Quaternion _orientationParser(JsonReader reader) {
    var isArray = reader.peek() == Token.beginArray;
    if (isArray) {
      reader.beginArray();
    }
    var x = radians(reader.nextDouble());
    var y = radians(reader.nextDouble());
    var z = radians(reader.nextDouble());
    while (reader.hasNext()) {
      reader.skipValue();
    }
    if (isArray) {
      reader.endArray();
    }
    return Quaternion.axisAngle(Vector3(1, 0, 0), -x) *
        Quaternion.axisAngle(Vector3(0, 1, 0), -y) *
        Quaternion.axisAngle(Vector3(0, 0, 1), z);
  }

  static bool isOrientationIdentity(AnimatableOrientationValue? orientation) {
    return orientation == null ||
        (orientation.isStatic &&
            orientation.keyframes.first.startValue == Quaternion.identity());
  }

  static bool isAnchorPointIdentity(AnimatablePathValue? anchorPoint) {
    return anchorPoint == null ||
        (anchorPoint.isStatic &&
            anchorPoint.keyframes.first.startValue == Offset.zero);
  }

  static bool isPositionIdentity(AnimatableValue<Offset, Offset>? position) {
    return position == null ||
        (position is! AnimatableSplitDimensionPathValue &&
            position.isStatic &&
            position.keyframes.first.startValue == Offset.zero);
  }

  static bool isRotationIdentity(AnimatableDoubleValue? rotation) {
    return rotation == null ||
        (rotation.isStatic && rotation.keyframes.first.startValue == 0.0);
  }

  static bool isScaleIdentity(AnimatableScaleValue? scale) {
    return scale == null ||
        (scale.isStatic &&
            scale.keyframes.first.startValue == const ScaleXYZ(1, 1, 1));
  }

  static bool isSkewIdentity(AnimatableDoubleValue? skew) {
    return skew == null ||
        (skew.isStatic && skew.keyframes.first.startValue == 0.0);
  }

  static bool isSkewAngleIdentity(AnimatableDoubleValue? skewAngle) {
    return skewAngle == null ||
        (skewAngle.isStatic && skewAngle.keyframes.first.startValue == 0.0);
  }
}
