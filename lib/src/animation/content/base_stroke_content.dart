import 'dart:math';
import 'dart:ui';

import 'package:flutter/foundation.dart';
import 'package:vector_math/vector_math_64.dart';

import '../../l.dart';
import '../../lottie_drawable.dart';
import '../../lottie_property.dart';
import '../../model/animatable/animatable_double_value.dart';
import '../../model/animatable/animatable_integer_value.dart';
import '../../model/content/shape_trim_path.dart';
import '../../model/key_path.dart';
import '../../model/layer/base_layer.dart';
import '../../utils.dart';
import '../../utils/dash_path.dart';
import '../../utils/misc.dart';
import '../../utils/utils.dart';
import '../../value/lottie_value_callback.dart';
import '../keyframe/base_keyframe_animation.dart';
import '../keyframe/value_callback_keyframe_animation.dart';
import 'content.dart';
import 'drawing_content.dart';
import 'key_path_element_content.dart';
import 'merge_paths_content.dart';
import 'path_content.dart';
import 'trim_path_content.dart';

abstract class BaseStrokeContent
    implements KeyPathElementContent, DrawingContent {
  final Path _path = Path();
  final Path _trimPathPath = Path();
  final LottieDrawable lottieDrawable;
  final BaseLayer layer;
  final List<_PathGroup> _pathGroups = <_PathGroup>[];
  final List<double> _dashPatternValues;
  final Paint paint = Paint()..style = PaintingStyle.stroke;

  /// How far a join or a cap can go from the path, in halves of the stroke width.
  final double _reach;

  final BaseKeyframeAnimation<Object, double> _widthAnimation;
  final BaseKeyframeAnimation<Object, int> _opacityAnimation;
  final List<BaseKeyframeAnimation<Object, double>> _dashPatternAnimations;
  final BaseKeyframeAnimation<Object, double>? _dashPatternOffsetAnimation;
  BaseKeyframeAnimation<ColorFilter, ColorFilter?>? _colorFilterAnimation;

  BaseStrokeContent(
    this.lottieDrawable,
    this.layer, {
    required StrokeCap cap,
    required StrokeJoin join,
    required double miterLimit,
    required AnimatableIntegerValue opacity,
    required AnimatableDoubleValue width,
    required List<AnimatableDoubleValue> dashPattern,
    AnimatableDoubleValue? dashOffset,
  }) : _widthAnimation = width.createAnimation(),
       _opacityAnimation = opacity.createAnimation(),
       _dashPatternOffsetAnimation = dashOffset?.createAnimation(),
       _dashPatternAnimations = dashPattern
           .map((d) => d.createAnimation())
           .toList(),
       _dashPatternValues = List.filled(dashPattern.length, 0.0),
       _reach = max(
         cap == StrokeCap.square ? sqrt2 : 1,
         join == StrokeJoin.miter ? miterLimit : 1,
       ) {
    paint
      ..strokeCap = cap
      ..strokeJoin = join
      ..strokeMiterLimit = miterLimit;

    layer.addAnimation(_opacityAnimation);
    layer.addAnimation(_widthAnimation);
    for (var i = 0; i < _dashPatternAnimations.length; i++) {
      layer.addAnimation(_dashPatternAnimations[i]);
    }
    if (_dashPatternOffsetAnimation != null) {
      layer.addAnimation(_dashPatternOffsetAnimation);
    }

    _opacityAnimation.addUpdateListener(onUpdateListener);
    _widthAnimation.addUpdateListener(onUpdateListener);

    for (var i = 0; i < dashPattern.length; i++) {
      _dashPatternAnimations[i].addUpdateListener(onUpdateListener);
    }
    if (_dashPatternOffsetAnimation != null) {
      _dashPatternOffsetAnimation.addUpdateListener(onUpdateListener);
    }
  }

  void onUpdateListener() {
    lottieDrawable.invalidateSelf();
  }

  @override
  void setContents(List<Content> contentsBefore, List<Content> contentsAfter) {
    TrimPathContent? trimPathContentBefore;
    for (var i = contentsBefore.length - 1; i >= 0; i--) {
      var content = contentsBefore[i];
      if (content is TrimPathContent &&
          content.type == ShapeTrimPathType.individually) {
        trimPathContentBefore = content;
      }
    }
    if (trimPathContentBefore != null) {
      trimPathContentBefore.addListener(onUpdateListener);
    }

    _PathGroup? currentPathGroup;
    for (var i = contentsAfter.length - 1; i >= 0; i--) {
      var content = contentsAfter[i];
      if (content is TrimPathContent &&
          content.type == ShapeTrimPathType.individually) {
        if (currentPathGroup != null) {
          _pathGroups.add(currentPathGroup);
        }
        currentPathGroup = _PathGroup(content);
        content.addListener(onUpdateListener);
      } else if (content is PathContent) {
        currentPathGroup ??= _PathGroup(trimPathContentBefore);
        currentPathGroup.paths.add(content);
      }
    }
    if (currentPathGroup != null) {
      _pathGroups.add(currentPathGroup);
    }
  }

  @override
  void draw(Canvas canvas, Matrix4 parentMatrix, {required int parentAlpha}) {
    L.beginSection('StrokeContent#draw');
    if (parentMatrix.hasZeroScaleAxis) {
      L.endSection('StrokeContent#draw');
      return;
    }
    var alpha =
        ((parentAlpha / 255.0 * _opacityAnimation.value.clamp(0, 100) / 100.0) *
                255)
            .round();
    paint.setAlpha(alpha.clamp(0, 255));
    paint.isAntiAlias = lottieDrawable.antiAliasingSuggested;
    paint.strokeWidth = _widthAnimation.value;
    if (paint.strokeWidth <= 0) {
      // Android draws a hairline stroke for 0, After Effects doesn't.
      L.endSection('StrokeContent#draw');
      return;
    }

    if (_colorFilterAnimation != null) {
      paint.colorFilter = _colorFilterAnimation!.value;
    }

    // Concat the parent matrix instead of scaling the stroke width, so skew affects the stroke.
    canvas.save();
    canvas.transform(parentMatrix.storage);
    for (var i = 0; i < _pathGroups.length; i++) {
      var pathGroup = _pathGroups[i];

      if (pathGroup.trimPath != null) {
        _applyTrimPath(canvas, pathGroup);
      } else {
        L.beginSection('StrokeContent#buildPath');
        _path.reset();
        for (var j = pathGroup.paths.length - 1; j >= 0; j--) {
          _path.addPath(pathGroup.paths[j].getPath(), Offset.zero);
        }
        L.endSection('StrokeContent#buildPath');
        L.beginSection('StrokeContent#drawPath');
        canvas.drawPath(_withDashPattern(_path), paint);
        L.endSection('StrokeContent#drawPath');
      }
    }
    canvas.restore();
    L.endSection('StrokeContent#draw');
  }

  void _applyTrimPath(Canvas canvas, _PathGroup pathGroup) {
    L.beginSection('StrokeContent#applyTrimPath');
    var trimPath = pathGroup.trimPath;
    if (trimPath == null || trimPath.start.value == trimPath.end.value) {
      L.endSection('StrokeContent#applyTrimPath');
      return;
    }
    _path.reset();
    for (var j = pathGroup.paths.length - 1; j >= 0; j--) {
      _path.addPath(pathGroup.paths[j].getPath(), Offset.zero);
    }
    var animStartValue = trimPath.start.value / 100;
    var animEndValue = trimPath.end.value / 100;
    var animOffsetValue = trimPath.offset.value / 360;

    // If the start-end is ~100, consider it to be the full path.
    if (animStartValue < 0.01 && animEndValue > 0.99) {
      canvas.drawPath(_withDashPattern(_path), paint);
      L.endSection('StrokeContent#applyTrimPath');
      return;
    }

    var pathMetrics = _path.computeMetrics().toList();
    var totalLength = pathMetrics.fold<double>(0.0, (a, b) => a + b.length);

    // The limits of lottie-android would hide the paths of 1 or less.
    var isShort = totalLength <= 1;
    var offsetLength =
        totalLength * (isShort ? animOffsetValue % 1 : animOffsetValue);
    var startLength = totalLength * animStartValue + offsetLength;
    var endLength = min(
      totalLength * animEndValue + offsetLength,
      startLength + (isShort ? totalLength : totalLength - 1),
    );

    var currentLength = 0.0;
    for (var path in pathGroup.paths.reversed.expand(
      MergePathsContent.contoursOf,
    )) {
      _trimPathPath.set(path);
      var pathMetrics = _trimPathPath.computeMetrics().toList();
      var length = pathMetrics.isNotEmpty ? pathMetrics.first.length : 0;
      if (endLength > totalLength &&
          endLength - totalLength < currentLength + length &&
          currentLength < endLength - totalLength) {
        // Draw the segment when the end is greater than the length which wraps around to the
        // beginning.
        double startValue;
        if (startLength > totalLength) {
          startValue = (startLength - totalLength) / length;
        } else {
          startValue = 0;
        }
        var endValue = min((endLength - totalLength) / length, 1).toDouble();
        var trimmed = Utils.applyTrimPathIfNeeded(
          _trimPathPath,
          startValue,
          endValue,
          0.0,
        );
        canvas.drawPath(_withDashPattern(trimmed), paint);
      } else if (currentLength + length < startLength ||
          currentLength > endLength) {
        // Do nothing
      } else if (currentLength + length <= endLength &&
          startLength < currentLength) {
        canvas.drawPath(_withDashPattern(_trimPathPath), paint);
      } else {
        double startValue;
        if (startLength < currentLength) {
          startValue = 0;
        } else {
          startValue = (startLength - currentLength) / length;
        }
        double endValue;
        if (endLength > currentLength + length) {
          endValue = 1.0;
        } else {
          endValue = (endLength - currentLength) / length;
        }
        var trimmed = Utils.applyTrimPathIfNeeded(
          _trimPathPath,
          startValue,
          endValue,
          0,
        );
        canvas.drawPath(_withDashPattern(trimmed), paint);
      }
      currentLength += length;
    }
    L.endSection('StrokeContent#applyTrimPath');
  }

  @override
  Rect getBounds(Matrix4 parentMatrix, {required bool applyParents}) {
    L.beginSection('StrokeContent#getBounds');
    _path.reset();
    for (var i = 0; i < _pathGroups.length; i++) {
      var pathGroup = _pathGroups[i];
      for (var j = 0; j < pathGroup.paths.length; j++) {
        _path.addPath(
          pathGroup.paths[j].getPath(),
          Offset.zero,
          matrix4: parentMatrix.storage,
        );
      }
    }
    var bounds = _path.getBounds();

    var reach = _widthAnimation.value / 2.0 * _reach;
    // The matrix also transforms the width of the stroke, see [draw].
    var matrix = parentMatrix.storage;
    var reachX = reach * Offset(matrix[0], matrix[4]).distance;
    var reachY = reach * Offset(matrix[1], matrix[5]).distance;
    bounds = Rect.fromLTRB(
      bounds.left - reachX,
      bounds.top - reachY,
      bounds.right + reachX,
      bounds.bottom + reachY,
    );
    // Add padding to account for rounding errors.
    bounds = bounds.inflate(1);
    L.endSection('StrokeContent#getBounds');
    return bounds;
  }

  Path _withDashPattern(Path path) {
    L.beginSection('StrokeContent#applyDashPattern');
    if (_dashPatternAnimations.isEmpty) {
      L.endSection('StrokeContent#applyDashPattern');
      return path;
    }

    for (var i = 0; i < _dashPatternAnimations.length; i++) {
      _dashPatternValues[i] = _dashPatternAnimations[i].value;
      // If the value of the dash pattern or gap is too small, the number of individual sections
      // approaches infinity as the value approaches 0.
      // To mitigate this, we essentially put a minimum value on the dash pattern size of 1px
      // and a minimum gap size of 0.01.
      if (i % 2 == 0) {
        if (_dashPatternValues[i] < 1.0) {
          _dashPatternValues[i] = 1.0;
        }
      } else {
        if (_dashPatternValues[i] < 0.1) {
          _dashPatternValues[i] = 0.1;
        }
      }
    }

    var offset = _dashPatternOffsetAnimation == null
        ? 0.0
        : _dashPatternOffsetAnimation.value;
    var newPath = dashPath(path, intervals: _dashPatternValues, phase: offset);
    L.endSection('StrokeContent#applyDashPattern');

    return newPath;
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
  @mustCallSuper
  void addValueCallback<T>(T property, LottieValueCallback<T>? callback) {
    if (property == LottieProperty.opacity) {
      _opacityAnimation.setValueCallback(callback as LottieValueCallback<int>?);
    } else if (property == LottieProperty.strokeWidth) {
      _widthAnimation.setValueCallback(
        callback as LottieValueCallback<double>?,
      );
    } else if (property == LottieProperty.colorFilter) {
      if (_colorFilterAnimation != null) {
        layer.removeAnimation(_colorFilterAnimation);
      }

      if (callback == null) {
        _colorFilterAnimation = null;
      } else {
        _colorFilterAnimation =
            ValueCallbackKeyframeAnimation<ColorFilter, ColorFilter?>(
              callback as LottieValueCallback<ColorFilter>,
              null,
            )..addUpdateListener(onUpdateListener);
        layer.addAnimation(_colorFilterAnimation);
      }
    } else if (property == LottieProperty.blurRadius ||
        property == LottieProperty.dropShadow) {
      // The effects apply to the whole layer.
      layer.addValueCallback(property, callback);
    }
  }
}

/// Data class to help drawing trim paths individually.
class _PathGroup {
  final List<PathContent> paths = <PathContent>[];
  final TrimPathContent? trimPath;

  _PathGroup(this.trimPath);
}
