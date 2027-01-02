import 'dart:ui';

import 'package:vector_math/vector_math_64.dart';

import '../../animation/keyframe/base_keyframe_animation.dart';
import '../../composition.dart';
import '../../l.dart';
import '../../lottie_drawable.dart';
import '../../lottie_property.dart';
import '../../utils.dart';
import '../../utils/misc.dart';
import '../../value/lottie_value_callback.dart';
import '../key_path.dart';
import 'base_layer.dart';
import 'layer.dart';
import 'null_layer.dart';
import 'shape_layer.dart';

class CompositionLayer extends BaseLayer {
  BaseKeyframeAnimation<double, double>? _timeRemapping;

  /// The callback of [LottieProperty.timeRemap] when the layer has no
  /// [_timeRemapping].
  LottieValueCallback<double>? _timeRemapCallback;
  final List<BaseLayer> _layers = <BaseLayer>[];

  /// The mattes that no layer uses: they are not drawn, but can be the parent of
  /// another layer.
  final Set<Layer> _unusedMattes = {};
  final Paint _layerPaint = Paint();

  /// The rectangle of the canvas that the layers were last clipped to.
  Rect get clipRect => _clipRect;
  Rect _clipRect = Rect.zero;

  bool? _hasMatte;
  bool? _hasMasks;

  /// The unsupported layers that are the parent of another one: they are not
  /// drawn, but their transform applies to their children.
  final List<BaseLayer> _unsupportedParents = <BaseLayer>[];

  CompositionLayer(
    LottieDrawable lottieDrawable,
    Layer layerModel,
    List<Layer> layerModels,
    LottieComposition composition,
  ) : super(lottieDrawable, layerModel) {
    var timeRemapping = layerModel.timeRemapping;
    if (timeRemapping != null) {
      _timeRemapping = timeRemapping.createAnimation();
      addAnimation(_timeRemapping);
      _timeRemapping!.addUpdateListener(invalidateSelf);
    }

    var layerMap = <int, BaseLayer>{};

    BaseLayer? mattedLayer;
    for (var i = layerModels.length - 1; i >= 0; i--) {
      var lm = layerModels[i];
      var layer = BaseLayer.forModel(lm, lottieDrawable, composition);
      if (layer == null) {
        if (lm.isMatte) {
          // The matte can't be drawn: the layer that uses it has none.
          mattedLayer = null;
        }
        continue;
      }
      layerMap[layer.layerModel.id] = layer;
      if (mattedLayer != null) {
        mattedLayer.setMatteLayer(layer);
        mattedLayer = null;
      } else if (lm.isMatte && !_isMatteUsed(layerModels, i)) {
        _layers.insert(0, layer);
        _unusedMattes.add(lm);
      } else {
        _layers.insert(0, layer);
        switch (lm.matteType) {
          case MatteType.add:
          case MatteType.invert:
            mattedLayer = layer;
          case MatteType.luma:
          case MatteType.lumaInverted:
          case MatteType.none:
          case MatteType.unknown:
            break;
        }
      }
    }

    late final parentIds = {for (var lm in layerModels) lm.parentId};
    late final modelsById = {
      for (var lm in layerModels.reversed) lm.id: lm,
      for (var layer in layerMap.values) layer.layerModel.id: layer.layerModel,
    };
    bool hasRoot(Layer lm) {
      Layer? ancestor = lm;
      for (var i = 0; ancestor != null && i < modelsById.length; i++) {
        ancestor = modelsById[ancestor.parentId];
      }
      return ancestor == null;
    }

    for (var lm in layerModels) {
      if (lm.layerType == LayerType.unknown &&
          !layerMap.containsKey(lm.id) &&
          parentIds.contains(lm.id) &&
          hasRoot(lm)) {
        var layer = NullLayer(lottieDrawable, lm);
        layerMap[lm.id] = layer;
        _unsupportedParents.add(layer);
      }
    }

    for (var key in layerMap.keys) {
      var layerView = layerMap[key];
      // This shouldn't happen but it appears as if sometimes on pre-lollipop devices when
      // compiled with d8, layerView is null sometimes.
      // https://github.com/airbnb/lottie-android/issues/524
      if (layerView == null) {
        continue;
      }
      var parentLayer = layerMap[layerView.layerModel.parentId];
      if (parentLayer != null) {
        layerView.setParentLayer(parentLayer);
      }
    }
  }

  /// Whether a supported layer has the layer at [index] as its matte, even if it
  /// is drawn without it, e.g. because luma mattes are not supported.
  bool _isMatteUsed(List<Layer> layerModels, int index) {
    for (var (i, lm) in layerModels.indexed) {
      if (lm.matteType != MatteType.none &&
          lm.layerType != LayerType.unknown &&
          !_unusedMattes.contains(lm) &&
          (lm.matteId == null
              ? i == index + 1
              : lm.matteId == layerModels[index].id)) {
        return true;
      }
    }
    return false;
  }

  /// The layers that have a blend mode, or that contain one that does.
  late final List<BaseLayer> _blendedLayers = [
    for (var layer in _layers)
      if (!_unusedMattes.contains(layer.layerModel) &&
          (layer.blendMode != null ||
              layer is CompositionLayer && layer._blendedLayers.isNotEmpty))
        layer,
  ];

  bool get _hasVisibleBlendMode => _blendedLayers.any(
    (layer) =>
        layer.isVisible &&
        (layer.blendMode != null ||
            layer is CompositionLayer && layer._hasVisibleBlendMode),
  );

  /// Draws the animation without blending its layers with what the [canvas]
  /// already shows.
  void drawIsolated(Canvas canvas, Matrix4 matrix) {
    var isIsolated = _hasVisibleBlendMode;
    if (isIsolated) {
      canvas.saveLayer(_clipRectFor(matrix), Paint());
    }
    draw(canvas, matrix, parentAlpha: 255);
    if (isIsolated) {
      canvas.restore();
    }
  }

  @override
  void drawLayer(
    Canvas canvas,
    Matrix4 parentMatrix, {
    required int parentAlpha,
  }) {
    L.beginSection('CompositionLayer#draw');
    var newClipRect = _clipRectFor(parentMatrix);
    _clipRect = newClipRect;

    // Apply off-screen rendering only when needed in order to improve rendering performance.
    var isDrawingWithOffScreen =
        lottieDrawable.isApplyingOpacityToLayersEnabled &&
        _layers.length > 1 &&
        parentAlpha != 255;
    if (isDrawingWithOffScreen) {
      _layerPaint.setAlpha(parentAlpha);
      canvas.saveLayer(newClipRect, _layerPaint);
    } else {
      canvas.save();
    }

    var childAlpha = isDrawingWithOffScreen ? 255 : parentAlpha;
    for (var i = _layers.length - 1; i >= 0; i--) {
      if (!newClipRect.isEmpty) {
        canvas.clipRect(newClipRect);
      }

      var layer = _layers[i];
      if (_unusedMattes.contains(layer.layerModel)) {
        continue;
      }
      layer.draw(canvas, parentMatrix, parentAlpha: childAlpha);
    }
    canvas.restore();
    L.endSection('CompositionLayer#draw');
  }

  Rect _clipRectFor(Matrix4 matrix) => matrix.mapRect(
    Rect.fromLTWH(
      0,
      0,
      layerModel.preCompWidth.toDouble(),
      layerModel.preCompHeight.toDouble(),
    ),
  );

  @override
  Rect bufferBounds(Rect contentBounds, Matrix4 matrix) {
    var clip = _clipRectFor(matrix);
    // The layers are not clipped when the pre-composition has no size.
    return clip.isEmpty ? lottieDrawable.compositionLayer.clipRect : clip;
  }

  @override
  Rect getBounds(Matrix4 parentMatrix, {required bool applyParents}) {
    var bounds = super.getBounds(parentMatrix, applyParents: applyParents);
    for (var i = _layers.length - 1; i >= 0; i--) {
      var layerBounds = _layers[i].getBounds(boundsMatrix, applyParents: true);
      bounds = bounds.expandToInclude(layerBounds);
    }
    return bounds;
  }

  @override
  void setProgress(double progress) {
    super.setProgress(progress);
    var remappedTime = _timeRemapping?.value ?? _timeFromCallback(progress);
    if (remappedTime != null) {
      var composition = layerModel.composition;
      var frame = MiscUtils.wholeFrame(remappedTime * composition.frameRate);
      // Like lottie-web: the remapped frame exactly, or the frame before the
      // layer's out point when the remap reaches it. lottie-android plays the
      // remap a hair early instead, which leaves a trim path that closes on a
      // keyframe slightly open.
      if (frame == layerModel.outFrame) {
        frame -= 1;
      }
      // The remapped value is already the child time, so the time stretch is
      // not applied on top of it. lottie-android does, lottie-web/ios don't.
      progress = (frame - composition.startFrame) / composition.durationFrames;
    } else {
      progress = _childProgress(progress);
    }
    for (var i = _layers.length - 1; i >= 0; i--) {
      _layers[i].setProgress(progress);
    }
    for (var layer in _unsupportedParents) {
      layer.setProgress(progress);
    }
  }

  /// The progress of the children when their time is not remapped.
  double _childProgress(double progress) {
    if (layerModel.name == '__container') {
      return progress;
    }
    // Work in frames: the children's keyframes sit on whole frames, and
    // subtracting the start frame keeps a whole frame whole, where
    // subtracting progresses leaves it a few ulps off the keyframe.
    var durationFrames = layerModel.composition.durationFrames;
    var frame =
        MiscUtils.wholeFrame(progress * durationFrames) - layerModel.startFrame;
    if (layerModel.timeStretch != 0) {
      frame = MiscUtils.wholeFrame(frame / layerModel.timeStretch);
    }
    return frame / durationFrames;
  }

  /// The time of the children in seconds given by [_timeRemapCallback], which
  /// receives the time they would play, or null if it gives none.
  double? _timeFromCallback(double progress) {
    var callback = _timeRemapCallback;
    if (callback == null) {
      return null;
    }
    var composition = layerModel.composition;
    var frame =
        _childProgress(progress) * composition.durationFrames +
        composition.startFrame;
    var time = frame / composition.frameRate;
    return callback.getValueInternal(
      0,
      0,
      time,
      time,
      progress,
      progress,
      progress,
    );
  }

  bool? get hasMasks {
    if (_hasMasks == null) {
      for (var i = _layers.length - 1; i >= 0; i--) {
        var layer = _layers[i];
        if (layer is ShapeLayer) {
          if (layer.hasMasksOnThisLayer()) {
            _hasMasks = true;
            return true;
          }
        } else if (layer is CompositionLayer && layer.hasMasks!) {
          _hasMasks = true;
          return true;
        }
      }
      _hasMasks = false;
    }
    return _hasMasks;
  }

  bool get hasMatte {
    if (_hasMatte == null) {
      if (hasMatteOnThisLayer()) {
        _hasMatte = true;
        return true;
      }

      for (var i = _layers.length - 1; i >= 0; i--) {
        if (_layers[i].hasMatteOnThisLayer()) {
          _hasMatte = true;
          return true;
        }
      }
      _hasMatte = false;
    }
    return _hasMatte!;
  }

  @override
  void resolveChildKeyPath(
    KeyPath keyPath,
    int depth,
    List<KeyPath> accumulator,
    KeyPath currentPartialKeyPath,
  ) {
    for (var i = 0; i < _layers.length; i++) {
      _layers[i].resolveKeyPath(
        keyPath,
        depth,
        accumulator,
        currentPartialKeyPath,
      );
    }
  }

  @override
  void addValueCallback<T>(T property, LottieValueCallback<T>? callback) {
    if (property == LottieProperty.blurRadius ||
        property == LottieProperty.dropShadow) {
      // A wildcard delegate is also delivered to each child. Applying it again
      // on the precomp would blur or shadow the layer twice.
      return;
    }
    super.addValueCallback(property, callback);

    if (property == LottieProperty.timeRemap) {
      if (_timeRemapping != null) {
        _timeRemapping!.setValueCallback(
          callback as LottieValueCallback<double>?,
        );
      } else {
        _timeRemapCallback = callback as LottieValueCallback<double>?;
      }
    }
  }
}
