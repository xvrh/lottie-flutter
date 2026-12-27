import 'dart:ui';

import 'package:vector_math/vector_math_64.dart';

import '../../animation/content/content.dart';
import '../../animation/content/content_group.dart';
import '../../animation/content/drawing_content.dart';
import '../../animation/content/fill_content.dart';
import '../../lottie_drawable.dart';
import '../content/shape_group.dart';
import '../key_path.dart';
import 'base_layer.dart';
import 'layer.dart';

class ShapeLayer extends BaseLayer {
  late ContentGroup _contentGroup;

  ShapeLayer(LottieDrawable lottieDrawable, Layer layerModel)
    : super(lottieDrawable, layerModel) {
    // Naming this __container allows it to be ignored in KeyPath matching.
    var shapeGroup = ShapeGroup(
      '__container',
      layerModel.shapes,
      hidden: false,
    );
    _contentGroup = ContentGroup(lottieDrawable, this, shapeGroup)
      ..setContents(<Content>[], <Content>[]);
  }

  @override
  late final FillContent? onlyFill = _findOnlyFill();

  FillContent? _findOnlyFill() {
    var drawings = <DrawingContent>[];
    _contentGroup.collectDrawings(drawings);
    if (drawings case [FillContent fill]) {
      return fill;
    }
    return null;
  }

  @override
  void drawLayer(
    Canvas canvas,
    Matrix4 parentMatrix, {
    required int parentAlpha,
  }) {
    _contentGroup.draw(canvas, parentMatrix, parentAlpha: parentAlpha);
  }

  @override
  Rect getBounds(Matrix4 parentMatrix, {required bool applyParents}) {
    var bounds = super.getBounds(parentMatrix, applyParents: applyParents);
    bounds = bounds.expandToInclude(
      _contentGroup.getBounds(boundsMatrix, applyParents: applyParents),
    );
    return bounds;
  }

  @override
  void resolveChildKeyPath(
    KeyPath keyPath,
    int depth,
    List<KeyPath> accumulator,
    KeyPath currentPartialKeyPath,
  ) {
    _contentGroup.resolveKeyPath(
      keyPath,
      depth,
      accumulator,
      currentPartialKeyPath,
    );
  }
}
