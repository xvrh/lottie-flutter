import 'dart:ui';

import 'package:flutter/painting.dart';
import 'package:vector_math/vector_math_64.dart';

import '../../animation/keyframe/base_keyframe_animation.dart';
import '../../animation/keyframe/value_callback_keyframe_animation.dart';
import '../../lottie_property.dart';
import '../../utils.dart';
import '../../value/lottie_value_callback.dart';
import 'base_layer.dart';

class ImageLayer extends BaseLayer {
  final Paint paint = Paint();
  BaseKeyframeAnimation<ColorFilter, ColorFilter?>? _colorFilterAnimation;

  ImageLayer(super.lottieDrawable, super.layerModel);

  @override
  Paint? get onlyPaint => _colorFilterAnimation == null ? paint : null;

  @override
  void drawLayer(
    Canvas canvas,
    Matrix4 parentMatrix, {
    required int parentAlpha,
  }) {
    var bitmap = getBitmap();
    if (bitmap == null) {
      return;
    }

    paint.filterQuality = lottieDrawable.filterQuality ?? FilterQuality.low;
    paint.isAntiAlias = lottieDrawable.antiAliasingSuggested;
    paint.setAlpha(parentAlpha);
    if (_colorFilterAnimation != null) {
      paint.colorFilter = _colorFilterAnimation!.value;
    }
    canvas.save();
    canvas.transform(parentMatrix.storage);
    var bitmapSize = Size(bitmap.width.toDouble(), bitmap.height.toDouble());
    var size = _drawnSize(bitmap);
    var src = Offset.zero & bitmapSize;
    if (size != bitmapSize) {
      var visible = applyBoxFit(BoxFit.cover, bitmapSize, size).source;
      src = Alignment.center.inscribe(visible, src);
    }
    canvas.drawImageRect(bitmap, src, Offset.zero & size, paint);
    canvas.restore();
  }

  @override
  Rect getBounds(Matrix4 parentMatrix, {required bool applyParents}) {
    var superBounds = super.getBounds(parentMatrix, applyParents: applyParents);
    var bitmap = getBitmap();
    if (bitmap != null) {
      return boundsMatrix.mapRect(Offset.zero & _drawnSize(bitmap));
    }
    return superBounds;
  }

  /// The size in the JSON, whatever the resolution of the [bitmap], unless it
  /// was replaced by `LottieDelegates.image`.
  Size _drawnSize(Image bitmap) {
    var asset = lottieDrawable.composition.images[layerModel.refId];
    if (asset != null &&
        asset.width > 0 &&
        asset.height > 0 &&
        identical(bitmap, asset.loadedImage)) {
      return Size(asset.width.toDouble(), asset.height.toDouble());
    }
    return Size(bitmap.width.toDouble(), bitmap.height.toDouble());
  }

  Image? getBitmap() {
    var refId = layerModel.refId;
    return lottieDrawable.getImageAsset(refId);
  }

  @override
  void addValueCallback<T>(T property, LottieValueCallback<T>? callback) {
    super.addValueCallback(property, callback);
    if (property == LottieProperty.colorFilter) {
      if (_colorFilterAnimation != null) {
        removeAnimation(_colorFilterAnimation);
      }

      if (callback == null) {
        _colorFilterAnimation = null;
      } else {
        _colorFilterAnimation = ValueCallbackKeyframeAnimation(
          callback as LottieValueCallback<ColorFilter>,
          null,
        )..addUpdateListener(invalidateSelf);
        addAnimation(_colorFilterAnimation);
      }
    }
  }
}
