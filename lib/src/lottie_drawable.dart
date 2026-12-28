import 'dart:ui' as ui;

import 'package:flutter/rendering.dart';

import 'composition.dart';
import 'frame_changes.dart';
import 'frame_rate.dart';
import 'lottie_delegates.dart';
import 'lottie_property.dart';
import 'model/key_path.dart';
import 'model/layer/composition_layer.dart';
import 'parser/layer_parser.dart';
import 'render_cache.dart';
import 'utils.dart';
import 'value_delegate.dart';

class LottieDrawable {
  final LottieComposition composition;
  final _matrix = Matrix4.identity();
  late CompositionLayer _compositionLayer;
  final Size size;
  final FrameRate? frameRate;
  LottieDelegates? _delegates;
  bool _isDirty = true;
  FilterQuality? filterQuality;

  /// Gives a suggestion whether to paint with anti-aliasing, or not. Default is true.
  bool antiAliasingSuggested = true;

  LottieDrawable(
    this.composition, {
    LottieDelegates? delegates,
    this.frameRate,
    this._enableMergePaths = false,
  }) : size = Size(
         composition.bounds.width.toDouble(),
         composition.bounds.height.toDouble(),
       ) {
    _compositionLayer = _createCompositionLayer();
    // The value delegates are resolved on the composition layer.
    this.delegates = delegates;
  }

  CompositionLayer get compositionLayer => _compositionLayer;

  CompositionLayer _createCompositionLayer() => CompositionLayer(
    this,
    LayerParser.parse(composition),
    composition.layers,
    composition,
  );

  /// Whether the merge paths are applied. Otherwise, they are ignored.
  ///
  /// The layers are created again when this changes: prefer the parameter of the
  /// constructor for the initial value.
  bool get enableMergePaths => _enableMergePaths;
  bool _enableMergePaths;
  set enableMergePaths(bool value) {
    if (_enableMergePaths == value) return;
    _enableMergePaths = value;

    _progressAliases.clear();
    // If a callback throws, the new layers are still to paint.
    _isNextFrameDirty |= _delegates != null;
    _compositionLayer = _createCompositionLayer();
    _valueDelegates = [];
    _updateValueDelegates(_delegates?.values);
    if (_progress case var progress?) {
      _compositionLayer.setProgress(progress);
    }
  }

  /// Sets whether to apply opacity to the each layer instead of shape.
  ///
  /// Opacity is normally applied directly to a shape. In cases where translucent
  /// shapes overlap, applying opacity to a layer will be more accurate at the
  /// expense of performance.
  ///
  /// The default value is false.
  ///
  /// Note: This process is very expensive. The performance impact will be reduced
  /// when hardware acceleration is enabled.
  bool isApplyingOpacityToLayersEnabled = false;

  void invalidateSelf() {
    _isDirty = true;
  }

  final _progressAliases = <double, double>{};

  double get progress => _progress ?? 0.0;
  double? _progress;
  bool setProgress(double value) {
    var frameRate = this.frameRate ?? FrameRate.composition;
    var roundedProgress = composition.roundProgress(
      value,
      frameRate: frameRate,
    );
    if (roundedProgress != _progress) {
      var isForced = _isNextFrameDirty;
      _isDirty = isForced;
      // If a callback throws, the changes found before it are still to paint.
      _isNextFrameDirty = true;
      var previousProgress = _progress;
      _progress = roundedProgress;
      _compositionLayer.setProgress(roundedProgress);
      if (_valueDelegates.isNotEmpty) {
        _compositionLayer.compareCallbackValues();
      }
      _isNextFrameDirty = false;
      if (!_isDirty && frameRate != FrameRate.max && previousProgress != null) {
        var alias = _progressAliases[previousProgress] ?? previousProgress;
        _progressAliases[roundedProgress] = alias;
      }
      if (previousProgress != null &&
          !isForced &&
          frameRate == FrameRate.composition &&
          _delegates == null) {
        // Nothing but the composition decides what this drawable reports:
        // keep it for the animations that wait for the next change.
        FrameChanges.of(
          composition,
          enableMergePaths: enableMergePaths,
        ).observe(previousProgress, roundedProgress, changed: _isDirty);
      }
      return _isDirty;
    } else {
      return false;
    }
  }

  int _delegatesHash = 0;
  bool _isNextFrameDirty = false;
  LottieDelegates? get delegates => _delegates;
  set delegates(LottieDelegates? delegates) {
    if (_delegates != delegates) {
      _delegates = delegates;
      _updateValueDelegates(delegates?.values);
      var delegatesHash = _computeValueDelegateHash(delegates);
      if (delegatesHash != _delegatesHash) {
        _delegatesHash = delegatesHash;
        _progressAliases.clear();
        // The cache may draw this frame without reading the new values.
        _isNextFrameDirty = true;
      }
    }
  }

  List<Object?> configHash() {
    return [
      enableMergePaths,
      filterQuality,
      frameRate,
      isApplyingOpacityToLayersEnabled,
    ];
  }

  int delegatesHash() => _delegatesHash;

  int _computeValueDelegateHash(LottieDelegates? delegates) {
    if (delegates == null) return 0;

    var valuesHash = <int>[];
    if (delegates.values case var values?) {
      for (var value in values) {
        valuesHash.add(
          Object.hash(
            value.value,
            value.callbackHash,
            value.property,
            Object.hashAll(value.keyPath),
          ),
        );
      }
    }

    return Object.hash(
      delegates.image,
      delegates.text,
      delegates.textStyle,
      delegates.textDirection,
      delegates.textStyleForRange,
      Object.hashAll(valuesHash),
    );
  }

  bool get useTextGlyphs {
    return delegates?.text == null &&
        delegates?.textDirection == null &&
        delegates?.textStyleForRange == null &&
        composition.characters.isNotEmpty;
  }

  ui.Image? getImageAsset(String? ref) {
    var imageAsset = composition.images[ref];
    if (imageAsset != null) {
      var imageDelegate = delegates?.image;
      ui.Image? image;
      if (imageDelegate != null) {
        image = imageDelegate(composition, imageAsset);
      }

      return image ?? imageAsset.loadedImage;
    } else {
      return null;
    }
  }

  TextStyle getTextStyle(String font, String style) {
    return (_delegates?.textStyle ?? defaultTextStyleDelegate)(
      LottieFontStyle(fontFamily: font, style: style),
    );
  }

  List<ValueDelegate> _valueDelegates = <ValueDelegate>[];
  void _updateValueDelegates(List<ValueDelegate>? newDelegates) {
    if (identical(_valueDelegates, newDelegates)) return;

    newDelegates ??= const [];

    var delegates = <ValueDelegate>[];

    for (var newDelegate in newDelegates) {
      var existingDelegate = _valueDelegates.firstWhereOrNull(
        (f) => f.isSameProperty(newDelegate),
      );
      if (existingDelegate != null) {
        var resolved = internalResolved(existingDelegate);
        resolved.updateDelegate(newDelegate);
        delegates.add(existingDelegate);
      } else {
        var keyPaths = _resolveKeyPath(KeyPath(newDelegate.keyPath));
        var resolvedValueDelegate = internalResolve(newDelegate, keyPaths);
        resolvedValueDelegate.addValueCallback(this);
        delegates.add(newDelegate);
      }
    }
    for (var oldDelegate in _valueDelegates) {
      if (delegates.every((c) => !c.isSameProperty(oldDelegate))) {
        var resolved = internalResolved(oldDelegate);
        resolved.clear();
      }
    }
    var isTimeRemapped = [
      ..._valueDelegates,
      ...delegates,
    ].any((d) => d.property == LottieProperty.timeRemap);
    _valueDelegates = delegates;
    if (isTimeRemapped) {
      // Time remapping values are read in setProgress. It has to be called again
      // with the current progress for a change to apply.
      _compositionLayer.setProgress(progress);
    }
  }

  /// Takes a {@link KeyPath}, potentially with wildcards or globstars and resolve it to a list of
  /// zero or more actual {@link KeyPath Keypaths} that exist in the current animation.
  /// <p>
  /// If you want to set value callbacks for any of these values, it is recommend to use the
  /// returned {@link KeyPath} objects because they will be internally resolved to their content
  /// and won't trigger a tree walk of the animation contents when applied.
  List<KeyPath> _resolveKeyPath(KeyPath keyPath) {
    var keyPaths = <KeyPath>[];
    _compositionLayer.resolveKeyPath(keyPath, 0, keyPaths, KeyPath([]));
    return keyPaths;
  }

  void draw(
    ui.Canvas canvas,
    ui.Rect rect, {
    BoxFit? fit,
    Alignment? alignment,
    RenderCacheContext? renderCache,
  }) {
    if (rect.isEmpty) {
      return;
    }

    fit ??= BoxFit.scaleDown;
    alignment ??= Alignment.center;
    var outputSize = rect.size;
    var inputSize = size;
    var fittedSizes = applyBoxFit(fit, inputSize, outputSize);
    var sourceSize = fittedSizes.source;
    var destinationSize = fittedSizes.destination;
    var halfWidthDelta = (outputSize.width - destinationSize.width) / 2.0;
    var halfHeightDelta = (outputSize.height - destinationSize.height) / 2.0;
    var dx = halfWidthDelta + alignment.x * halfWidthDelta;
    var dy = halfHeightDelta + alignment.y * halfHeightDelta;
    var destinationPosition = rect.topLeft.translate(dx, dy);
    var destinationRect = destinationPosition & destinationSize;
    var sourceRect = alignment.inscribe(sourceSize, Offset.zero & inputSize);

    canvas.save();
    if (sourceSize != inputSize) {
      // A fit that crops the composition (e.g. cover) scales it past the
      // destination: only sourceRect must show, as with Image. Otherwise the
      // composition layer already clips to its bounds.
      canvas.clipRect(destinationRect);
    }
    var isNextFrameDirty = _isNextFrameDirty;
    // If a callback throws, this frame is still to paint.
    _isNextFrameDirty |= _delegates != null;
    var cacheUsed = false;
    if (renderCache != null) {
      var progressForCache = _progressAliases[progress] ?? progress;

      cacheUsed = renderCache.cache.draw(
        this,
        progressForCache,
        canvas,
        destinationPosition: destinationPosition,
        destinationRect: destinationRect,
        sourceSize: sourceSize,
        sourceRect: sourceRect,
        renderBox: renderCache.renderBox,
        devicePixelRatio: renderCache.devicePixelRatio,
      );
    }
    if (!cacheUsed) {
      canvas.translate(destinationRect.left, destinationRect.top);
      _matrix.setSourceToDestinationScale(sourceRect, destinationSize);
      _compositionLayer.draw(canvas, _matrix, parentAlpha: 255);
    }
    _isNextFrameDirty = cacheUsed && isNextFrameDirty;
    canvas.restore();
  }
}

class LottieFontStyle {
  final String fontFamily, style;

  LottieFontStyle({required this.fontFamily, required this.style});
}

class RenderCacheContext {
  final AnimationCache cache;
  final RenderBox renderBox;
  final double devicePixelRatio;

  RenderCacheContext({
    required this.cache,
    required this.renderBox,
    required this.devicePixelRatio,
  });
}
