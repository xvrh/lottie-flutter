import 'dart:math';
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:flutter/rendering.dart' hide Layer;

import '../../animation/content/content.dart';
import '../../animation/content/drawing_content.dart';
import '../../animation/content/fill_content.dart';
import '../../animation/keyframe/base_keyframe_animation.dart';
import '../../animation/keyframe/color_keyframe_animation.dart';
import '../../animation/keyframe/double_keyframe_animation.dart';
import '../../animation/keyframe/drop_shadow_keyframe_animation.dart';
import '../../animation/keyframe/mask_keyframe_animation.dart';
import '../../animation/keyframe/transform_keyframe_animation.dart';
import '../../animation/keyframe/value_callback_keyframe_animation.dart';
import '../../composition.dart';
import '../../l.dart';
import '../../lottie_drawable.dart';
import '../../lottie_property.dart';
import '../../utils.dart';
import '../../value/drop_shadow.dart';
import '../../value/lottie_value_callback.dart';
import '../content/blur_effect.dart';
import '../content/drop_shadow_effect.dart';
import '../content/mask.dart';
import '../content/shape_data.dart';
import '../key_path.dart';
import '../key_path_element.dart';
import 'composition_layer.dart';
import 'image_layer.dart';
import 'layer.dart';
import 'layer_effect.dart';
import 'null_layer.dart';
import 'shape_layer.dart';
import 'solid_layer.dart';
import 'text_layer.dart';

abstract class BaseLayer implements DrawingContent, KeyPathElement {
  static BaseLayer? forModel(
    Layer layerModel,
    LottieDrawable drawable,
    LottieComposition composition,
  ) {
    switch (layerModel.layerType) {
      case LayerType.shape:
        return ShapeLayer(drawable, layerModel);
      case LayerType.preComp:
        return CompositionLayer(
          drawable,
          layerModel,
          composition.getPrecomps(layerModel.refId)!,
          composition,
        );
      case LayerType.solid:
        return SolidLayer(drawable, layerModel);
      case LayerType.image:
        return ImageLayer(drawable, layerModel);
      case LayerType.nullLayer:
        return NullLayer(drawable, layerModel);
      case LayerType.text:
        return TextLayer(drawable, layerModel);
      case LayerType.unknown:
        // Do nothing
        drawable.composition.addWarning(
          'Unknown layer type ${layerModel.layerType}',
        );
        return null;
    }
  }

  final Matrix4 _matrix = Matrix4.identity();
  final Paint _contentPaint = ui.Paint();
  final Paint _dstInPaint = ui.Paint()..blendMode = ui.BlendMode.dstIn;
  final Paint _dstOutPaint = ui.Paint()..blendMode = ui.BlendMode.dstOut;
  final Paint _mattePaint = ui.Paint();
  final Paint _clearPaint = ui.Paint()
    ..isAntiAlias = false
    ..blendMode = ui.BlendMode.clear;
  final String _drawTraceName;
  final Matrix4 boundsMatrix = Matrix4.identity();
  final LottieDrawable lottieDrawable;
  final Layer layerModel;

  MaskKeyframeAnimation? _mask;
  DoubleKeyframeAnimation? _inOutAnimation;
  BaseLayer? _matteLayer;

  /// This should only be used by {@link #buildParentLayerListIfNeeded()}
  /// to construct the list of parent layers.
  BaseLayer? _parentLayer;
  List<BaseLayer>? _parentLayers;

  final List<BaseKeyframeAnimation> _animations = <BaseKeyframeAnimation>[];
  final TransformKeyframeAnimation transform;
  bool _visible = true;

  /// The last progress given to the animations of this layer.
  double get progress => _progress;
  double _progress = 0;

  BaseKeyframeAnimation<double, double>? _blurAnimation;
  BaseKeyframeAnimation<double, double>? _blurDimensions;
  DropShadowKeyframeAnimation? _dropShadowAnimation;
  final _fills =
      <({ColorKeyframeAnimation color, DoubleKeyframeAnimation opacity})>[];
  final Matrix4 _effectMatrix = Matrix4.identity();
  final Paint _effectPaint = ui.Paint();
  final Paint _shadowPaint = ui.Paint();
  ui.ImageFilter? _cachedBlurFilter;
  double _cachedBlurSigmaX = double.nan;
  double _cachedBlurSigmaY = double.nan;
  ui.ImageFilter? _cachedShadowFilter;
  double _cachedShadowSigma = double.nan;

  BaseLayer(this.lottieDrawable, this.layerModel)
    : _drawTraceName = '${layerModel.name}#draw',
      transform = layerModel.transform.createAnimation() {
    if (layerModel.matteType case MatteType.invert || MatteType.lumaInverted) {
      _mattePaint.blendMode = BlendMode.dstOut;
    } else {
      _mattePaint.blendMode = BlendMode.dstIn;
    }
    if (_hasLumaMatte) {
      _mattePaint.colorFilter = _lumaToAlpha;
    }

    transform.addListener(invalidateSelf);

    if (layerModel.masks.isNotEmpty) {
      var mask = _mask = MaskKeyframeAnimation(layerModel.masks);
      for (var animation in mask.maskAnimations) {
        // Don't call addAnimation() because progress gets set manually in setProgress to
        // properly handle time scale.
        animation.addUpdateListener(invalidateSelf);
      }
      for (var animation in mask.opacityAnimations) {
        addAnimation(animation);
        animation.addUpdateListener(invalidateSelf);
      }
    }
    _setupInOutAnimations();
    _setupLayerEffects();
  }

  void _setupLayerEffects() {
    var blur = layerModel.blurEffect;
    if (blur != null) {
      _blurAnimation = blur.blurriness.createAnimation()
        ..addUpdateListener(invalidateSelf);
      addAnimation(_blurAnimation);
      var dimensions = blur.dimensions;
      if (dimensions != null) {
        _blurDimensions = dimensions.createAnimation()
          ..addUpdateListener(invalidateSelf);
        addAnimation(_blurDimensions);
      }
    }
    var shadow = layerModel.dropShadowEffect;
    if (shadow != null) {
      _dropShadowAnimation = DropShadowKeyframeAnimation(
        invalidateSelf,
        this,
        shadow,
      );
    }
    for (var fill in layerModel.fills) {
      var color = fill.color.createAnimation()
        ..addUpdateListener(invalidateSelf);
      addAnimation(color);
      var opacity = fill.opacity.createAnimation()
        ..addUpdateListener(invalidateSelf);
      addAnimation(opacity);
      _fills.add((color: color, opacity: opacity));
    }
  }

  static const _lumaToAlpha = ColorFilter.matrix(<double>[
    0, 0, 0, 0, 0, //
    0, 0, 0, 0, 0, //
    0, 0, 0, 0, 0, //
    0.2126, 0.7152, 0.0722, 0, 0, //
  ]);

  bool get _hasLumaMatte =>
      layerModel.matteType == MatteType.luma ||
      layerModel.matteType == MatteType.lumaInverted;

  void setMatteLayer(BaseLayer? matteLayer) {
    _matteLayer = matteLayer;
  }

  bool hasMatteOnThisLayer() {
    return _matteLayer != null;
  }

  void setParentLayer(BaseLayer? parentLayer) {
    _parentLayer = parentLayer;
  }

  void _setupInOutAnimations() {
    if (layerModel.inOutKeyframes.isNotEmpty) {
      var inOutAnimation = _inOutAnimation = DoubleKeyframeAnimation(
        layerModel.inOutKeyframes,
      )..setIsDiscrete();
      inOutAnimation.addUpdateListener(() {
        _setVisible(inOutAnimation.value == 1);
      });
      _setVisible(inOutAnimation.value == 1);
      addAnimation(inOutAnimation);
    } else {
      _setVisible(true);
    }
  }

  void invalidateSelf() {
    lottieDrawable.invalidateSelf();
  }

  void addAnimation(BaseKeyframeAnimation? newAnimation) {
    if (newAnimation == null) {
      return;
    }
    _animations.add(newAnimation);
    if (_progress != 0) {
      newAnimation.setProgress(_progress);
    }
  }

  void removeAnimation(BaseKeyframeAnimation? animation) {
    _animations.remove(animation);
  }

  @mustCallSuper
  @override
  Rect getBounds(Matrix4 parentMatrix, {required bool applyParents}) {
    _buildParentLayerListIfNeeded();
    boundsMatrix.set(parentMatrix);

    if (applyParents) {
      if (_parentLayers != null) {
        for (var i = _parentLayers!.length - 1; i >= 0; i--) {
          boundsMatrix.preConcat(_parentLayers![i].transform.getMatrix());
        }
      } else if (_parentLayer != null) {
        boundsMatrix.preConcat(_parentLayer!.transform.getMatrix());
      }
    }

    boundsMatrix.preConcat(transform.getMatrix());
    boundsMatrix.flatten();

    return Rect.zero;
  }

  @override
  void draw(Canvas canvas, Matrix4 parentMatrix, {required int parentAlpha}) {
    L.beginSection(_drawTraceName);
    if (!_visible || layerModel.isHidden) {
      L.endSection(_drawTraceName);
      return;
    }
    _buildParentLayerListIfNeeded();
    L.beginSection('Layer#parentMatrix');
    _matrix.reset();
    _matrix.set(parentMatrix);
    for (var i = _parentLayers!.length - 1; i >= 0; i--) {
      _matrix.preConcat(_parentLayers![i].transform.getMatrix());
    }
    L.endSection('Layer#parentMatrix');
    // An expression or an overshooting ease can take an opacity out of range,
    // where After Effects clamps it.
    var opacity = (transform.opacity?.value ?? 100).clamp(0, 100);
    var alpha = ((parentAlpha / 255.0 * opacity / 100.0) * 255).toInt();
    var blendMode = this.blendMode;
    if (_blurAnimation != null || _dropShadowAnimation != null) {
      // The effects are sized in layer pixels: they scale with the layer.
      _effectMatrix
        ..setFrom(_matrix)
        ..preConcat(transform.getMatrix());
    }
    var blur = _blurSigmas();
    var shadow = _visibleShadow();
    var hasEffect = blur.$1 > 0.01 || blur.$2 > 0.01 || shadow != null;
    var fill = _fillColor(
      shadow == null ? 0 : layerModel.fillsBeforeShadow,
      _fills.length,
    );
    if ((hasEffect || fill != null) && alpha == 0 ||
        hasMatteOnThisLayer() && parentAlpha == 0) {
      // The offscreen buffers of the effects and the matte would show nothing.
      _recordRenderTime(L.endSection(_drawTraceName));
      return;
    }
    if (!hasMatteOnThisLayer() &&
        !hasMasksOnThisLayer() &&
        blendMode == null &&
        !hasEffect &&
        fill == null) {
      _matrix.preConcat(transform.getMatrix());
      _matrix.flatten();
      L.beginSection('Layer#drawLayer');
      drawLayer(canvas, _matrix, parentAlpha: alpha);
      L.endSection('Layer#drawLayer');
      _recordRenderTime(L.endSection(_drawTraceName));
      return;
    }

    if (!hasMatteOnThisLayer() && !hasMasksOnThisLayer() && blendMode == null) {
      L.beginSection('Layer#computeBounds');
      var bounds = getBounds(_matrix, applyParents: false);
      L.endSection('Layer#computeBounds');
      _matrix.preConcat(transform.getMatrix());
      _matrix.flatten();
      if (!bounds.isEmpty) {
        _drawLayerEffects(
          canvas,
          bounds,
          blur,
          shadow,
          alpha: alpha,
          fill: fill,
        );
      }
      _recordRenderTime(L.endSection(_drawTraceName));
      return;
    }

    L.beginSection('Layer#computeBounds');
    var bounds = getBounds(_matrix, applyParents: false);

    var effectPadding = hasEffect ? _effectPadding(blur, shadow) : 0.0;
    bounds = _intersectBoundsWithMatte(
      bounds,
      parentMatrix,
      padding: effectPadding,
    );

    _matrix.preConcat(transform.getMatrix());
    _matrix.flatten();
    bounds = _intersectBoundsWithMask(bounds, _matrix);

    L.endSection('Layer#computeBounds');

    var contentBounds = bounds;
    if (hasEffect && !bounds.isEmpty) {
      bounds = LayerEffectCompositor.limitToClip(
        canvas,
        contentBounds.inflate(effectPadding),
      );
    }

    if (!bounds.isEmpty) {
      L.beginSection('Layer#saveLayer');
      // The opacity of a layer applies after its effects.
      _contentPaint.setAlpha(hasEffect || fill != null ? alpha : 255);
      _contentPaint.blendMode = blendMode ?? ui.BlendMode.srcOver;
      _contentPaint.imageFilter = null;
      _contentPaint.colorFilter = _fillFilter(fill);
      canvas.saveLayer(bounds, _contentPaint);
      if (fill != null) {
        // The masks are drawn with the same paint.
        _contentPaint
          ..colorFilter = null
          ..setAlpha(255);
        alpha = 255;
      }
      L.endSection('Layer#saveLayer');

      // Clear the off screen buffer. This is necessary for some phones.
      _clearCanvas(canvas, bounds);
      if (hasEffect) {
        // Masks, then effects, then the track matte. A track matte has to see
        // the already-blurred pixels, or a highlight is clipped away before
        // the blur can spread through the matte shape.
        _drawLayerEffects(canvas, contentBounds, blur, shadow, alpha: 255);
        if (hasMatteOnThisLayer()) {
          _applyMatte(canvas, bounds, parentMatrix: parentMatrix);
        }
      } else {
        _drawContentAndMasks(canvas, contentBounds, alpha: alpha);
        if (hasMatteOnThisLayer()) {
          _applyMatte(canvas, contentBounds, parentMatrix: parentMatrix);
        }
      }

      L.beginSection('Layer#restoreLayer');
      canvas.restore();
      L.endSection('Layer#restoreLayer');
    }

    _recordRenderTime(L.endSection(_drawTraceName));
  }

  void _drawContentAndMasks(Canvas canvas, Rect bounds, {required int alpha}) {
    L.beginSection('Layer#drawLayer');
    drawLayer(canvas, _matrix, parentAlpha: alpha);
    L.endSection('Layer#drawLayer');

    if (hasMasksOnThisLayer()) {
      _applyMasks(canvas, bounds, _matrix);
    }
  }

  void _applyMatte(
    Canvas canvas,
    Rect bounds, {
    required Matrix4 parentMatrix,
  }) {
    L.beginSection('Layer#drawMatte');
    L.beginSection('Layer#saveLayer');
    canvas.saveLayer(bounds, _mattePaint);
    L.endSection('Layer#saveLayer');
    _clearCanvas(canvas, bounds);
    _matteLayer!.draw(canvas, parentMatrix, parentAlpha: 255);
    if (_hasLumaMatte) {
      // The color filter ignores the alpha: what is transparent has to be black.
      canvas.drawColor(const Color(0xff000000), BlendMode.dstOver);
    }
    L.beginSection('Layer#restoreLayer');
    canvas.restore();
    L.endSection('Layer#restoreLayer');
    L.endSection('Layer#drawMatte');
  }

  double _effectPadding((double, double) blur, LayerShadow? shadow) {
    var pad = max(blur.$1, blur.$2) * 3;
    if (shadow != null) {
      pad += shadow.offset.distance + max(shadow.sigma * 3, 1);
    }
    return pad;
  }

  void _recordRenderTime(double ms) {
    lottieDrawable.composition.performanceTracker.recordRenderTime(
      layerModel.name,
      ms,
    );
  }

  void _clearCanvas(Canvas canvas, Rect bounds) {
    L.beginSection('Layer#clearLayer');
    // If we don't pad the clear draw, some phones leave a 1px border of the graphics buffer.
    canvas.drawRect(bounds.inflate(1), _clearPaint);
    L.endSection('Layer#clearLayer');
  }

  Rect _intersectBoundsWithMask(Rect bounds, Matrix4 matrix) {
    if (!hasMasksOnThisLayer()) {
      return bounds;
    }
    var size = _mask!.masks.length;
    var maskBoundsRect = Rect.zero;
    for (var i = 0; i < size; i++) {
      var mask = _mask!.masks[i];
      BaseKeyframeAnimation<dynamic, Path> maskAnimation =
          _mask!.maskAnimations[i];
      var maskPath = maskAnimation.value;
      var path = maskPath.transform(matrix.storage);

      switch (mask.maskMode) {
        case MaskMode.maskModeNone:
          // Mask mode none will just render the original content so it is the whole bounds.
          return bounds;
        case MaskMode.maskModeSubstract:
          // If there is a subtract mask, the mask could potentially be the size of the entire
          // canvas so we can't use the mask bounds.
          return bounds;
        case MaskMode.maskModeIntersect:
        case MaskMode.maskModeAdd:
          if (mask.isInverted) {
            return bounds;
          }

          var maskBounds = path.getBounds();
          // As we iterate through the masks, we want to calculate the union region of the masks.
          // We initialize the rect with the first mask. If we don't call set() on the first call,
          // the rect will always extend to (0,0).
          if (i == 0) {
            maskBoundsRect = maskBounds;
          } else {
            maskBoundsRect = Rect.fromLTRB(
              min(maskBoundsRect.left, maskBounds.left),
              min(maskBoundsRect.top, maskBounds.top),
              max(maskBoundsRect.right, maskBounds.right),
              max(maskBoundsRect.bottom, maskBounds.bottom),
            );
          }
      }
    }

    var intersects = bounds.intersect(maskBoundsRect);
    if (intersects.isEmpty) {
      return Rect.zero;
    }
    return bounds;
  }

  /// The [padding] is how far the effects of the layer spread around it.
  Rect _intersectBoundsWithMatte(
    Rect bounds,
    Matrix4 matrix, {
    required double padding,
  }) {
    if (!hasMatteOnThisLayer()) {
      return bounds;
    }

    if (layerModel.matteType case MatteType.invert || MatteType.lumaInverted) {
      // We can't trim the bounds if the mask is inverted since it extends all the way to the
      // composition bounds.
      return bounds;
    }
    var matteBounds = _matteLayer!.getBounds(matrix, applyParents: true);
    var intersects = bounds.inflate(padding).intersect(matteBounds);
    if (intersects.isEmpty) {
      return Rect.zero;
    }
    return bounds;
  }

  void drawLayer(
    Canvas canvas,
    Matrix4 parentMatrix, {
    required int parentAlpha,
  });

  void _applyMasks(Canvas canvas, Rect bounds, Matrix4 matrix) {
    _contentPaint.isAntiAlias = lottieDrawable.antiAliasingSuggested;
    _dstOutPaint.isAntiAlias = lottieDrawable.antiAliasingSuggested;
    L.beginSection('Layer#saveLayer');
    canvas.saveLayer(bounds, _dstInPaint);
    //TODO(xha): check if needed
    //canvas.drawColor(Color(0), BlendMode.dst);

    L.endSection('Layer#saveLayer');
    for (var i = 0; i < _mask!.masks.length; i++) {
      var mask = _mask!.masks[i];
      var maskAnimation = _mask!.maskAnimations[i];
      var opacityAnimation = _mask!.opacityAnimations[i];
      switch (mask.maskMode) {
        case MaskMode.maskModeNone:
          // None mask should have no effect. If all masks are NONE, fill the
          // mask canvas with a rectangle so it fully covers the original layer content.
          // However, if there are other masks, they should be the only ones that have an effect so
          // this should noop.
          if (_areAllMasksNone()) {
            _contentPaint.setAlpha(255);
            canvas.drawRect(bounds, _contentPaint);
          }
        case MaskMode.maskModeAdd:
          if (mask.isInverted) {
            _applyInvertedAddMask(
              canvas,
              bounds,
              matrix,
              mask,
              maskAnimation,
              opacityAnimation,
            );
          } else {
            _applyAddMask(
              canvas,
              matrix,
              mask,
              maskAnimation,
              opacityAnimation,
            );
          }
        case MaskMode.maskModeSubstract:
          if (i == 0) {
            _contentPaint.color = const ui.Color(0xFF000000);
            canvas.drawRect(bounds, _contentPaint);
          }
          if (mask.isInverted) {
            _applyInvertedSubtractMask(
              canvas,
              bounds,
              matrix,
              mask,
              maskAnimation,
              opacityAnimation,
            );
          } else {
            _applySubtractMask(
              canvas,
              matrix,
              mask,
              maskAnimation,
              opacityAnimation,
            );
          }
        case MaskMode.maskModeIntersect:
          if (mask.isInverted) {
            _applyInvertedIntersectMask(
              canvas,
              bounds,
              matrix,
              mask,
              maskAnimation,
              opacityAnimation,
            );
          } else {
            _applyIntersectMask(
              canvas,
              bounds,
              matrix,
              mask,
              maskAnimation,
              opacityAnimation,
            );
          }
      }
    }
    L.beginSection('Layer#restoreLayer');
    canvas.restore();
    L.endSection('Layer#restoreLayer');
  }

  bool _areAllMasksNone() {
    if (_mask == null || _mask!.maskAnimations.isEmpty) {
      return false;
    }
    for (var i = 0; i < _mask!.masks.length; i++) {
      if (_mask!.masks[i].maskMode != MaskMode.maskModeNone) {
        return false;
      }
    }
    return true;
  }

  void _applyAddMask(
    Canvas canvas,
    Matrix4 matrix,
    Mask mask,
    BaseKeyframeAnimation<ShapeData, Path> maskAnimation,
    BaseKeyframeAnimation<int, int> opacityAnimation,
  ) {
    var maskPath = maskAnimation.value;
    var path = maskPath.transform(matrix.storage);
    _contentPaint.setAlpha((opacityAnimation.value * 2.55).round());
    canvas.drawPath(path, _contentPaint);
  }

  void _applyInvertedAddMask(
    Canvas canvas,
    Rect bounds,
    Matrix4 matrix,
    Mask mask,
    BaseKeyframeAnimation<ShapeData, Path> maskAnimation,
    BaseKeyframeAnimation<int, int> opacityAnimation,
  ) {
    canvas.saveLayer(bounds, _contentPaint);
    canvas.drawRect(bounds, _contentPaint);
    var maskPath = maskAnimation.value;
    var path = maskPath.transform(matrix.storage);
    _contentPaint.setAlpha((opacityAnimation.value * 2.55).round());
    canvas.drawPath(path, _dstOutPaint);
    canvas.restore();
  }

  void _applySubtractMask(
    Canvas canvas,
    Matrix4 matrix,
    Mask mask,
    BaseKeyframeAnimation<ShapeData, Path> maskAnimation,
    BaseKeyframeAnimation<int, int> opacityAnimation,
  ) {
    var maskPath = maskAnimation.value;
    var path = maskPath.transform(matrix.storage);
    canvas.drawPath(path, _dstOutPaint);
  }

  void _applyInvertedSubtractMask(
    Canvas canvas,
    Rect bounds,
    Matrix4 matrix,
    Mask mask,
    BaseKeyframeAnimation<ShapeData, Path> maskAnimation,
    BaseKeyframeAnimation<int, int> opacityAnimation,
  ) {
    canvas.saveLayer(bounds, _dstOutPaint);
    canvas.drawRect(bounds, _contentPaint);
    _dstOutPaint.setAlpha((opacityAnimation.value * 2.55).round());

    var maskPath = maskAnimation.value;
    var path = maskPath.transform(matrix.storage);
    canvas.drawPath(path, _dstOutPaint);
    canvas.restore();
  }

  void _applyIntersectMask(
    Canvas canvas,
    Rect bounds,
    Matrix4 matrix,
    Mask mask,
    BaseKeyframeAnimation<ShapeData, Path> maskAnimation,
    BaseKeyframeAnimation<int, int> opacityAnimation,
  ) {
    canvas.saveLayer(bounds, _dstInPaint);
    var maskPath = maskAnimation.value;
    var path = maskPath.transform(matrix.storage);
    _contentPaint.setAlpha((opacityAnimation.value * 2.55).round());
    canvas.drawPath(path, _contentPaint);
    canvas.restore();
  }

  void _applyInvertedIntersectMask(
    Canvas canvas,
    Rect bounds,
    Matrix4 matrix,
    Mask mask,
    BaseKeyframeAnimation<ShapeData, Path> maskAnimation,
    BaseKeyframeAnimation<int, int> opacityAnimation,
  ) {
    canvas.saveLayer(bounds, _dstInPaint);
    canvas.drawRect(bounds, _contentPaint);
    _dstOutPaint.setAlpha((opacityAnimation.value * 2.55).round());
    var maskPath = maskAnimation.value;
    var path = maskPath.transform(matrix.storage);
    canvas.drawPath(path, _dstOutPaint);
    canvas.restore();
  }

  bool hasMasksOnThisLayer() {
    return _mask != null && _mask!.maskAnimations.isNotEmpty;
  }

  void _setVisible(bool visible) {
    if (visible != _visible) {
      _visible = visible;
      invalidateSelf();
    }
  }

  @protected
  void setProgress(double progress) {
    _progress = progress;
    // Time stretch should not be applied to the layer transform.
    transform.setProgress(progress);
    if (_mask != null) {
      for (var i = 0; i < _mask!.maskAnimations.length; i++) {
        _mask!.maskAnimations[i].setProgress(progress);
      }
    }
    if (_inOutAnimation != null) {
      _inOutAnimation!.setProgress(progress);
    }
    if (_matteLayer != null) {
      _matteLayer!.setProgress(progress);
    }
    for (var i = 0; i < _animations.length; i++) {
      _animations[i].setProgress(progress);
    }
  }

  void _buildParentLayerListIfNeeded() {
    if (_parentLayers != null) {
      return;
    }
    if (_parentLayer == null) {
      _parentLayers = [];
      return;
    }

    _parentLayers = [];
    var layer = _parentLayer;
    while (layer != null) {
      _parentLayers!.add(layer);
      layer = layer._parentLayer;
    }
  }

  @override
  String get name {
    return layerModel.name;
  }

  BlurEffect? get blurEffect {
    return layerModel.blurEffect;
  }

  BlendMode? get blendMode {
    return layerModel.blendMode;
  }

  (double, double) _blurSigmas() {
    var animation = _blurAnimation;
    if (animation == null) {
      return (0, 0);
    }
    var sigma = LayerEffectCompositor.sigmaForRadius(animation.value);
    if (sigma <= 0) {
      return (0, 0);
    }
    var (scaleX, scaleY) = _effectScale();
    var dimensions = (_blurDimensions?.value ?? 1).round();
    if (dimensions == 2) {
      return (sigma * scaleX, 0);
    }
    if (dimensions == 3) {
      return (0, sigma * scaleY);
    }
    return (sigma * scaleX, sigma * scaleY);
  }

  /// The length of a layer pixel on the canvas, horizontally and vertically.
  (double, double) _effectScale() {
    var m = _effectMatrix.storage;
    return (sqrt(m[0] * m[0] + m[1] * m[1]), sqrt(m[4] * m[4] + m[5] * m[5]));
  }

  LayerShadow? _visibleShadow() {
    var shadow = _dropShadowAnimation;
    if (shadow == null || !shadow.isVisible) {
      return null;
    }
    // The shadow turns and scales with the layer, like its content.
    var m = _effectMatrix.storage;
    var offset = shadow.offset;
    var (scaleX, scaleY) = _effectScale();
    return LayerShadow(
      offset: Offset(
        m[0] * offset.dx + m[4] * offset.dy,
        m[1] * offset.dx + m[5] * offset.dy,
      ),
      sigma: shadow.sigma * sqrt(scaleX * scaleY),
      color: shadow.color,
      contentFill: _fillColor(0, layerModel.fillsBeforeShadow),
    );
  }

  /// The color that the Fill effects from [start] to [end] give to the layer,
  /// with their opacity as its alpha, or null if there are none.
  Color? _fillColor(int start, int end) {
    if (start == end) {
      return null;
    }
    var opacity = 1.0;
    for (var i = start; i < end; i++) {
      opacity *= _fills[i].opacity.value.clamp(0, 1);
    }
    return _fills[end - 1].color.value.withValues(alpha: opacity);
  }

  static ColorFilter? _fillFilter(Color? fill) =>
      fill == null ? null : ColorFilter.mode(fill, BlendMode.srcIn);

  ui.ImageFilter _blurFilter(double sigmaX, double sigmaY) {
    if (_cachedBlurFilter != null &&
        _cachedBlurSigmaX == sigmaX &&
        _cachedBlurSigmaY == sigmaY) {
      return _cachedBlurFilter!;
    }
    _cachedBlurSigmaX = sigmaX;
    _cachedBlurSigmaY = sigmaY;
    return _cachedBlurFilter = ui.ImageFilter.blur(
      sigmaX: sigmaX,
      sigmaY: sigmaY,
      tileMode: ui.TileMode.decal,
    );
  }

  ui.ImageFilter _shadowFilter(double sigma) {
    if (_cachedShadowFilter != null && _cachedShadowSigma == sigma) {
      return _cachedShadowFilter!;
    }
    _cachedShadowSigma = sigma;
    return _cachedShadowFilter = ui.ImageFilter.blur(
      sigmaX: sigma,
      sigmaY: sigma,
      tileMode: ui.TileMode.decal,
    );
  }

  /// The only thing that this layer draws, when it is a solid fill.
  FillContent? get onlyFill => null;

  /// The only paint that this layer draws with, when its color filter is free.
  Paint? get onlyPaint => null;

  /// The area of the canvas where this layer can draw with [matrix]. The
  /// [contentBounds] may leave out the effects of its children.
  Rect bufferBounds(Rect contentBounds, Matrix4 matrix) => contentBounds;

  /// The effect that [onlyFill] can draw itself, or null if the layer has to go
  /// through an offscreen buffer.
  FillEffect? _fillEffect(
    (double, double) blur,
    LayerShadow? shadow,
    Color? color,
  ) {
    var fill = onlyFill;
    if (fill == null || fill.hasColorFilter || hasMasksOnThisLayer()) {
      return null;
    }
    var (sigmaX, sigmaY) = blur;
    var hasBlur = sigmaX > 0.01 || sigmaY > 0.01;
    if (hasBlur && (shadow != null || (sigmaX - sigmaY).abs() > 0.01)) {
      return null;
    }
    return FillEffect(
      blurSigma: hasBlur ? sigmaX : 0,
      shadow: shadow,
      color: color,
    );
  }

  /// Draws the content of the layer, its masks, its effects, then its opacity.
  ///
  /// The [fill] is the color given by the Fill effects that come after the
  /// [shadow], or by all of them without a shadow.
  void _drawLayerEffects(
    Canvas canvas,
    Rect bounds,
    (double, double) blur,
    LayerShadow? shadow, {
    required int alpha,
    Color? fill,
  }) {
    if (fill != null || shadow?.contentFill != null) {
      bounds = bufferBounds(bounds, _matrix);
    }

    var fillEffect = _fillEffect(
      blur,
      shadow,
      shadow == null ? fill : shadow.contentFill,
    );
    if (fillEffect != null) {
      var fillContent = onlyFill!..effect = fillEffect;
      if (shadow == null) {
        drawLayer(canvas, _matrix, parentAlpha: alpha);
      } else {
        _drawTranslucent(
          canvas,
          _boundsIncludingShadow(bounds, shadow),
          alpha,
          fill,
          () => drawLayer(canvas, _matrix, parentAlpha: 255),
        );
      }
      fillContent.effect = null;
      return;
    }

    if (shadow == null && blur.$1 <= 0.01 && blur.$2 <= 0.01) {
      if (onlyPaint case var paint?) {
        paint.colorFilter = _fillFilter(fill);
        drawLayer(canvas, _matrix, parentAlpha: alpha);
        paint.colorFilter = null;
      } else {
        _drawTranslucent(
          canvas,
          bounds,
          alpha,
          fill,
          () => drawLayer(canvas, _matrix, parentAlpha: 255),
        );
      }
      return;
    }

    var picture = _record((target) {
      _contentPaint.setAlpha(255);
      _drawContentAndMasks(target, bounds, alpha: 255);
    });
    _compositeEffects(
      canvas,
      bounds,
      picture,
      alpha: alpha,
      sigmaX: blur.$1,
      sigmaY: blur.$2,
      shadow: shadow,
      fill: fill,
    );
    picture.dispose();
  }

  /// Applies the color of the [fill], then the opacity to everything that
  /// [draw] draws, so that a shadow doesn't show through the content.
  void _drawTranslucent(
    Canvas canvas,
    Rect bounds,
    int alpha,
    Color? fill,
    void Function() draw,
  ) {
    if (alpha == 255 && fill == null) {
      draw();
      return;
    }
    _effectPaint
      ..colorFilter = _fillFilter(fill)
      ..imageFilter = null
      ..setAlpha(alpha);
    canvas.saveLayer(
      LayerEffectCompositor.limitToClip(canvas, bounds),
      _effectPaint,
    );
    draw();
    canvas.restore();
  }

  /// Draws the [picture] of a layer with its effects, then its opacity.
  void _compositeEffects(
    Canvas canvas,
    Rect bounds,
    ui.Picture picture, {
    required int alpha,
    required double sigmaX,
    required double sigmaY,
    required LayerShadow? shadow,
    required Color? fill,
  }) {
    var hasBlur = sigmaX > 0.01 || sigmaY > 0.01;
    if (shadow == null) {
      _blurPicture(
        canvas,
        bounds,
        picture,
        sigmaX,
        sigmaY,
        alpha: alpha,
        fill: fill,
      );
      return;
    }

    if (hasBlur && !layerModel.blurPrecedesShadow) {
      // After Effects applies the effect stack top to bottom.
      var shadowed = _record(
        (target) => _shadowThenContent(target, bounds, picture, shadow),
      );
      _blurPicture(
        canvas,
        _boundsIncludingShadow(bounds, shadow),
        shadowed,
        sigmaX,
        sigmaY,
        alpha: alpha,
        fill: fill,
      );
      shadowed.dispose();
      return;
    }

    var contentBounds = bounds;
    ui.Picture? blurred;
    if (hasBlur) {
      blurred = _record(
        (target) => _blurPicture(target, bounds, picture, sigmaX, sigmaY),
      );
      contentBounds = bounds.inflate(max(sigmaX, sigmaY) * 3);
    }
    _drawTranslucent(
      canvas,
      _boundsIncludingShadow(contentBounds, shadow),
      alpha,
      fill,
      () =>
          _shadowThenContent(canvas, contentBounds, blurred ?? picture, shadow),
    );
    blurred?.dispose();
  }

  ui.Picture _record(void Function(Canvas canvas) draw) {
    var recorder = ui.PictureRecorder();
    draw(Canvas(recorder));
    return recorder.endRecording();
  }

  void _blurPicture(
    Canvas canvas,
    Rect bounds,
    ui.Picture picture,
    double sigmaX,
    double sigmaY, {
    int alpha = 255,
    Color? fill,
  }) {
    _effectPaint.setAlpha(alpha);
    LayerEffectCompositor.drawBlurred(
      canvas: canvas,
      contentBounds: bounds,
      spread: max(sigmaX, sigmaY) * 3,
      filter: _blurFilter(sigmaX, sigmaY),
      colorFilter: _fillFilter(fill),
      paint: _effectPaint,
      drawContent: (target) {
        target.drawPicture(picture);
      },
    );
  }

  void _shadowThenContent(
    Canvas canvas,
    Rect bounds,
    ui.Picture picture,
    LayerShadow shadow,
  ) {
    var fill = shadow.contentFill;
    var color = shadow.color;
    LayerEffectCompositor.drawDropShadow(
      canvas: canvas,
      contentBounds: bounds,
      offset: shadow.offset,
      sigma: shadow.sigma,
      color: fill == null ? color : color.withValues(alpha: color.a * fill.a),
      paint: _shadowPaint,
      blurFilter: shadow.sigma > 0.5 ? _shadowFilter(shadow.sigma) : null,
      content: picture,
    );
    _drawTranslucent(
      canvas,
      bounds,
      255,
      fill,
      () => canvas.drawPicture(picture),
    );
  }

  Rect _boundsIncludingShadow(Rect bounds, LayerShadow shadow) {
    var shifted = bounds.shift(shadow.offset).inflate(max(shadow.sigma * 3, 1));
    return bounds.expandToInclude(shifted);
  }

  void _setBlurCallback(LottieValueCallback<double>? callback) {
    var animation = _blurAnimation;
    if (animation != null) {
      animation.setValueCallback(callback);
      return;
    }
    if (callback == null) {
      return;
    }
    // No blur once the delegate is removed: the callback then gives null and
    // the animation falls back to this value.
    _blurAnimation = ValueCallbackKeyframeAnimation<double, double>(callback, 0)
      ..addUpdateListener(invalidateSelf);
    addAnimation(_blurAnimation);
  }

  void _setDropShadowCallback(LottieValueCallback<DropShadow>? callback) {
    if (_dropShadowAnimation == null) {
      if (callback == null) {
        return;
      }
      _dropShadowAnimation = DropShadowKeyframeAnimation(
        invalidateSelf,
        this,
        DropShadowEffect.createEmpty(),
      );
    }
    _dropShadowAnimation!.setCallback(callback);
  }

  DropShadowEffect? get dropShadowEffect => layerModel.dropShadowEffect;

  @override
  void setContents(List<Content> contentsBefore, List<Content> contentsAfter) {
    // Do nothing
  }

  @override
  void resolveKeyPath(
    KeyPath keyPath,
    int depth,
    List<KeyPath> accumulator,
    KeyPath currentPartialKeyPath,
  ) {
    if (keyPath.keys.isEmpty) return;
    var matteLayer = _matteLayer;
    if (matteLayer != null) {
      var matteCurrentPartialKeyPath = currentPartialKeyPath.addKey(
        matteLayer.name,
      );
      if (keyPath.fullyResolvesTo(matteLayer.name, depth)) {
        accumulator.add(matteCurrentPartialKeyPath.resolve(matteLayer));
      }

      if (keyPath.matches(matteLayer.name, depth) &&
          keyPath.propagateToChildren(matteLayer.name, depth)) {
        var newDepth = depth + keyPath.incrementDepthBy(matteLayer.name, depth);
        matteLayer.resolveChildKeyPath(
          keyPath,
          newDepth,
          accumulator,
          matteCurrentPartialKeyPath,
        );
      }
    }

    if (!keyPath.matches(name, depth)) {
      return;
    }

    if (name != '__container') {
      currentPartialKeyPath = currentPartialKeyPath.addKey(name);

      if (keyPath.fullyResolvesTo(name, depth)) {
        accumulator.add(currentPartialKeyPath.resolve(this));
      }
    }

    if (keyPath.propagateToChildren(name, depth)) {
      var newDepth = depth + keyPath.incrementDepthBy(name, depth);
      resolveChildKeyPath(
        keyPath,
        newDepth,
        accumulator,
        currentPartialKeyPath,
      );
    }
  }

  void resolveChildKeyPath(
    KeyPath keyPath,
    int depth,
    List<KeyPath> accumulator,
    KeyPath currentPartialKeyPath,
  ) {}

  @mustCallSuper
  @override
  void addValueCallback<T>(T property, LottieValueCallback<T>? callback) {
    if (property == LottieProperty.blurRadius) {
      _setBlurCallback(callback as LottieValueCallback<double>?);
      return;
    }
    if (property == LottieProperty.dropShadow) {
      _setDropShadowCallback(callback as LottieValueCallback<DropShadow>?);
      return;
    }
    transform.applyValueCallback(this, property, callback);
  }
}
