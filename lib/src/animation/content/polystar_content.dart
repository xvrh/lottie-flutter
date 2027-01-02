import 'dart:math';
import 'dart:ui';

import 'package:vector_math/vector_math_64.dart';

import '../../lottie_drawable.dart';
import '../../lottie_property.dart';
import '../../model/content/polystar_shape.dart';
import '../../model/content/shape_data.dart';
import '../../model/content/shape_trim_path.dart';
import '../../model/cubic_curve_data.dart';
import '../../model/key_path.dart';
import '../../model/layer/base_layer.dart';
import '../../utils/misc.dart';
import '../../value/lottie_value_callback.dart';
import '../keyframe/base_keyframe_animation.dart';
import 'compound_trim_path_content.dart';
import 'content.dart';
import 'key_path_element_content.dart';
import 'path_content.dart';
import 'shape_modifier_content.dart';
import 'trim_path_content.dart';

class PolystarContent implements PathContent, KeyPathElementContent {
  /// This was empirically derived by creating polystars, converting them to
  /// curves, and calculating a scale factor.
  /// It works best for polygons and stars with 3 points and needs more
  /// work otherwise.
  static const _polystarMagicNumber = .47829;
  static const _polygonMagicNumber = .25;
  var _path = Path();
  final _lastSegmentPath = Path();

  final LottieDrawable lottieDrawable;
  final PolystarShape _polystarShape;
  final BaseKeyframeAnimation<Object, double> _pointsAnimation;
  final BaseKeyframeAnimation<Object, Offset> _positionAnimation;
  final BaseKeyframeAnimation<Object, double> _rotationAnimation;
  final BaseKeyframeAnimation<Object, double>? _innerRadiusAnimation;
  final BaseKeyframeAnimation<Object, double> _outerRadiusAnimation;
  final BaseKeyframeAnimation<Object, double>? _innerRoundednessAnimation;
  final BaseKeyframeAnimation<Object, double> _outerRoundednessAnimation;

  final _shapeModifiers = <ShapeModifierContent>[];
  final _trimPaths = CompoundTrimPathContent();
  late Path _trimmedPath = _path;
  bool _isPathValid = false;

  PolystarContent(this.lottieDrawable, BaseLayer layer, this._polystarShape)
    : _pointsAnimation = _polystarShape.points.createAnimation(),
      _positionAnimation = _polystarShape.position.createAnimation(),
      _rotationAnimation = _polystarShape.rotation.createAnimation(),
      _outerRadiusAnimation = _polystarShape.outerRadius.createAnimation(),
      _outerRoundednessAnimation = _polystarShape.outerRoundedness
          .createAnimation(),
      _innerRadiusAnimation = _polystarShape.type == PolystarShapeType.star
          ? _polystarShape.innerRadius!.createAnimation()
          : null,
      _innerRoundednessAnimation = _polystarShape.type == PolystarShapeType.star
          ? _polystarShape.innerRoundedness!.createAnimation()
          : null {
    layer.addAnimation(_pointsAnimation);
    layer.addAnimation(_positionAnimation);
    layer.addAnimation(_rotationAnimation);
    layer.addAnimation(_outerRadiusAnimation);
    layer.addAnimation(_outerRoundednessAnimation);
    if (_polystarShape.type == PolystarShapeType.star) {
      layer.addAnimation(_innerRadiusAnimation);
      layer.addAnimation(_innerRoundednessAnimation);
    }

    _pointsAnimation.addUpdateListener(invalidate);
    _positionAnimation.addUpdateListener(invalidate);
    _rotationAnimation.addUpdateListener(invalidate);
    _outerRadiusAnimation.addUpdateListener(invalidate);
    _outerRoundednessAnimation.addUpdateListener(invalidate);
    if (_polystarShape.type == PolystarShapeType.star) {
      _innerRadiusAnimation!.addUpdateListener(invalidate);
      _innerRoundednessAnimation!.addUpdateListener(invalidate);
    }
  }

  void invalidate() {
    _isPathValid = false;
    lottieDrawable.invalidateSelf();
  }

  @override
  void setContents(List<Content> contentsBefore, List<Content> contentsAfter) {
    for (var i = 0; i < contentsBefore.length; i++) {
      var content = contentsBefore[i];
      if (content is TrimPathContent &&
          content.type == ShapeTrimPathType.simultaneously) {
        var trimPath = content;
        _trimPaths.addTrimPath(trimPath);
        trimPath.addListener(invalidate);
      } else if (content is ShapeModifierContent) {
        _shapeModifiers.add(content);
        content.addUpdateListener(invalidate);
      }
    }
  }

  @override
  Path getPath() {
    if (_isPathValid) {
      return _trimmedPath;
    }

    _path.reset();
    _trimmedPath = _path;

    if (_polystarShape.hidden) {
      _isPathValid = true;
      return _path;
    }

    switch (_polystarShape.type) {
      case PolystarShapeType.star:
        _createStarPath();
      case PolystarShapeType.polygon:
        _createPolygonPath();
    }

    _path.close();

    _isPathValid = true;
    _trimmedPath = _trimPaths.apply(_path);
    return _trimmedPath;
  }

  @override
  String? get name => _polystarShape.name;

  /// The outline to give to the modifiers, or null when there are none.
  ShapeData? _startOutline(double x, double y) => _shapeModifiers.isEmpty
      ? null
      : ShapeData([], initialPoint: Offset(x, y), closed: true);

  static CubicCurveData _curve(
    double cp1x,
    double cp1y,
    double cp2x,
    double cp2y,
    double x,
    double y,
  ) => CubicCurveData()
    ..controlPoint1 = Offset(cp1x, cp1y)
    ..controlPoint2 = Offset(cp2x, cp2y)
    ..vertex = Offset(x, y);

  void _applyShapeModifiers(ShapeData outline) {
    if (outline.curves.isEmpty) return;

    // The sum of the angles misses the first point by a rounding error, and the
    // modifiers only see a sharp corner there when the points are equal.
    var last = outline.curves.last;
    if (last.controlPoint2 == last.vertex) {
      last.controlPoint2 = outline.initialPoint;
    }
    last.vertex = outline.initialPoint;

    var modified = outline;
    for (var modifier in _shapeModifiers.reversed) {
      modified = modifier.modifyShape(modified);
    }
    if (!identical(modified, outline)) {
      MiscUtils.getPathFromData(modified, _path);
    }
  }

  void _createStarPath() {
    var points = _pointsAnimation.value;
    var currentAngle = _rotationAnimation.value;
    // Start at +y instead of +x
    currentAngle -= 90;
    // convert to radians
    currentAngle = radians(currentAngle);
    // adjust current angle for partial points
    var anglePerPoint = 2 * pi / points;
    if (_polystarShape.isReversed) {
      anglePerPoint *= -1;
    }
    var halfAnglePerPoint = anglePerPoint / 2.0;
    var partialPointAmount = points - points.toInt();
    if (partialPointAmount != 0) {
      currentAngle += halfAnglePerPoint * (1.0 - partialPointAmount);
    }

    var outerRadius = _outerRadiusAnimation.value;
    //noinspection ConstantConditions
    var innerRadius = _innerRadiusAnimation!.value;

    var innerRoundedness = 0.0;
    if (_innerRoundednessAnimation != null) {
      innerRoundedness = _innerRoundednessAnimation.value / 100.0;
    }
    var outerRoundedness = _outerRoundednessAnimation.value / 100.0;
    if (_polystarShape.isReversed) {
      innerRoundedness *= -1;
      outerRoundedness *= -1;
    }

    double x;
    double y;
    double previousX;
    double previousY;
    var partialPointRadius = 0.0;
    if (partialPointAmount != 0) {
      partialPointRadius =
          innerRadius + partialPointAmount * (outerRadius - innerRadius);
      x = partialPointRadius * cos(currentAngle);
      y = partialPointRadius * sin(currentAngle);
      _path.moveTo(x, y);
      currentAngle += anglePerPoint * partialPointAmount / 2.0;
    } else {
      x = outerRadius * cos(currentAngle);
      y = outerRadius * sin(currentAngle);
      _path.moveTo(x, y);
      currentAngle += halfAnglePerPoint;
    }
    var outline = _startOutline(x, y);

    // True means the line will go to outer radius. False means inner radius.
    var longSegment = false;
    var numPoints = (points.ceil() * 2).toDouble();
    for (var i = 0; i < numPoints; i++) {
      var radius = longSegment ? outerRadius : innerRadius;
      var dTheta = halfAnglePerPoint;
      if (partialPointRadius != 0 && i == numPoints - 2) {
        dTheta = anglePerPoint * partialPointAmount / 2.0;
      }
      if (partialPointRadius != 0 && i == numPoints - 1) {
        radius = partialPointRadius;
      }
      previousX = x;
      previousY = y;
      x = radius * cos(currentAngle);
      y = radius * sin(currentAngle);

      if (innerRoundedness == 0 && outerRoundedness == 0) {
        _path.lineTo(x, y);
        outline?.curves.add(_curve(previousX, previousY, x, y, x, y));
      } else {
        var cp1Theta = atan2(previousY, previousX) - pi / 2.0;
        var cp1Dx = cos(cp1Theta);
        var cp1Dy = sin(cp1Theta);

        var cp2Theta = atan2(y, x) - pi / 2.0;
        var cp2Dx = cos(cp2Theta);
        var cp2Dy = sin(cp2Theta);

        var cp1Roundedness = longSegment ? innerRoundedness : outerRoundedness;
        var cp2Roundedness = longSegment ? outerRoundedness : innerRoundedness;
        var cp1Radius = longSegment ? innerRadius : outerRadius;
        var cp2Radius = longSegment ? outerRadius : innerRadius;

        var cp1x = cp1Radius * cp1Roundedness * _polystarMagicNumber * cp1Dx;
        var cp1y = cp1Radius * cp1Roundedness * _polystarMagicNumber * cp1Dy;
        var cp2x = cp2Radius * cp2Roundedness * _polystarMagicNumber * cp2Dx;
        var cp2y = cp2Radius * cp2Roundedness * _polystarMagicNumber * cp2Dy;
        if (partialPointAmount != 0) {
          if (i == 0) {
            cp1x *= partialPointAmount;
            cp1y *= partialPointAmount;
          } else if (i == numPoints - 1) {
            cp2x *= partialPointAmount;
            cp2y *= partialPointAmount;
          }
        }

        _path.cubicTo(
          previousX - cp1x,
          previousY - cp1y,
          x + cp2x,
          y + cp2y,
          x,
          y,
        );
        outline?.curves.add(
          _curve(previousX - cp1x, previousY - cp1y, x + cp2x, y + cp2y, x, y),
        );
      }

      currentAngle += dTheta;
      longSegment = !longSegment;
    }
    if (outline != null) _applyShapeModifiers(outline);

    var position = _positionAnimation.value;
    _path = _path.shift(position);
    _path.close();
  }

  void _createPolygonPath() {
    var points = _pointsAnimation.value.floor();
    var currentAngle = _rotationAnimation.value;
    // Start at +y instead of +x
    currentAngle -= 90;
    // convert to radians
    currentAngle = radians(currentAngle);
    // adjust current angle for partial points
    var anglePerPoint = 2 * pi / points;

    var roundedness = _outerRoundednessAnimation.value / 100.0;
    if (_polystarShape.isReversed) {
      anglePerPoint *= -1;
      roundedness *= -1;
    }
    var radius = _outerRadiusAnimation.value;
    double x;
    double y;
    double previousX;
    double previousY;
    x = radius * cos(currentAngle);
    y = radius * sin(currentAngle);
    _path.moveTo(x, y);
    currentAngle += anglePerPoint;
    // A roundness leaves no sharp corner to modify.
    var outline = roundedness == 0 ? _startOutline(x, y) : null;

    var numPoints = points.toDouble();
    for (var i = 0; i < numPoints; i++) {
      previousX = x;
      previousY = y;
      x = radius * cos(currentAngle);
      y = radius * sin(currentAngle);

      if (roundedness != 0) {
        var cp1Theta = atan2(previousY, previousX) - pi / 2.0;
        var cp1Dx = cos(cp1Theta);
        var cp1Dy = sin(cp1Theta);

        var cp2Theta = atan2(y, x) - pi / 2.0;
        var cp2Dx = cos(cp2Theta);
        var cp2Dy = sin(cp2Theta);

        var cp1x = radius * roundedness * _polygonMagicNumber * cp1Dx;
        var cp1y = radius * roundedness * _polygonMagicNumber * cp1Dy;
        var cp2x = radius * roundedness * _polygonMagicNumber * cp2Dx;
        var cp2y = radius * roundedness * _polygonMagicNumber * cp2Dy;
        if (i == numPoints - 1) {
          // When there is a huge stroke, it will flash if the path ends where it starts.
          // We want the final bezier curve to end *slightly* before the start.
          // The close() call at the end will complete the polystar.
          // https://github.com/airbnb/lottie-android/issues/2329
          _lastSegmentPath.reset();
          _lastSegmentPath.moveTo(previousX, previousY);
          _lastSegmentPath.cubicTo(
            previousX - cp1x,
            previousY - cp1y,
            x + cp2x,
            y + cp2y,
            x,
            y,
          );
          var metric = _lastSegmentPath.computeMetrics().first;
          var position = metric
              .getTangentForOffset(metric.length * 0.9999)!
              .position;
          _path.cubicTo(
            previousX - cp1x,
            previousY - cp1y,
            x + cp2x,
            y + cp2y,
            position.dx,
            position.dy,
          );
        } else {
          _path.cubicTo(
            previousX - cp1x,
            previousY - cp1y,
            x + cp2x,
            y + cp2y,
            x,
            y,
          );
        }
      } else {
        outline?.curves.add(_curve(previousX, previousY, x, y, x, y));
        if (i == numPoints - 1) {
          // When there is a huge stroke, it will flash if the path ends where it starts.
          // The close() call should make the path effectively equivalent.
          // https://github.com/airbnb/lottie-android/issues/2329
          continue;
        }
        _path.lineTo(x, y);
      }

      currentAngle += anglePerPoint;
    }
    if (outline != null) _applyShapeModifiers(outline);

    var position = _positionAnimation.value;
    _path = _path.shift(position);
    _path.close();
  }

  @override
  void resolveKeyPath(
    KeyPath keyPath,
    int depth,
    List<KeyPath> accumulator,
    KeyPath currentPartialKeyPath,
  ) {
    MiscUtils.resolveKeyPath(
      keyPath,
      depth,
      accumulator,
      currentPartialKeyPath,
      this,
    );
  }

  @override
  void addValueCallback<T>(T property, LottieValueCallback<T>? callback) {
    if (property == LottieProperty.polystarPoints) {
      _pointsAnimation.setValueCallback(
        callback as LottieValueCallback<double>?,
      );
    } else if (property == LottieProperty.polystarRotation) {
      _rotationAnimation.setValueCallback(
        callback as LottieValueCallback<double>?,
      );
    } else if (property == LottieProperty.position) {
      _positionAnimation.setValueCallback(
        callback as LottieValueCallback<Offset>?,
      );
    } else if (property == LottieProperty.polystarInnerRadius &&
        _innerRadiusAnimation != null) {
      _innerRadiusAnimation.setValueCallback(
        callback as LottieValueCallback<double>?,
      );
    } else if (property == LottieProperty.polystarOuterRadius) {
      _outerRadiusAnimation.setValueCallback(
        callback as LottieValueCallback<double>?,
      );
    } else if (property == LottieProperty.polystarInnerRoundedness &&
        _innerRoundednessAnimation != null) {
      _innerRoundednessAnimation.setValueCallback(
        callback as LottieValueCallback<double>?,
      );
    } else if (property == LottieProperty.polystarOuterRoundedness) {
      _outerRoundednessAnimation.setValueCallback(
        callback as LottieValueCallback<double>?,
      );
    }
  }
}
