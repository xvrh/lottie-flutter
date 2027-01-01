import 'dart:ui';

import '../../composition.dart';
import '../../value/keyframe.dart';
import '../animatable/animatable_double_value.dart';
import '../animatable/animatable_text_frame.dart';
import '../animatable/animatable_text_properties.dart';
import '../animatable/animatable_transform.dart';
import '../content/blur_effect.dart';
import '../content/content_model.dart';
import '../content/drop_shadow_effect.dart';
import '../content/layer_fill.dart';
import '../content/mask.dart';

enum LayerType { preComp, solid, image, nullLayer, shape, text, unknown }

enum MatteType { none, add, invert, luma, lumaInverted, unknown }

class Layer {
  final List<ContentModel> shapes;
  final LottieComposition composition;
  final String name;
  final int id;
  final LayerType layerType;
  final int parentId;
  final String? refId;
  final List<Mask> masks;
  final AnimatableTransform transform;
  final int solidWidth;
  final int solidHeight;
  final Color solidColor;
  final double timeStretch;
  final double startFrame;

  /// The frame the layer ends on, in its parent's time (`op`).
  final double outFrame;
  final int preCompWidth;
  final int preCompHeight;
  final AnimatableTextFrame? text;
  final AnimatableTextProperties? textProperties;
  final List<Keyframe<double>> inOutKeyframes;
  final MatteType matteType;

  /// Whether the layer is the matte of another one (`td`).
  final bool isMatte;

  /// The [id] of the matte (`tp`), or null if it is the layer above.
  final double? matteId;
  final AnimatableDoubleValue? timeRemapping;
  final bool isHidden;
  final BlurEffect? blurEffect;
  final DropShadowEffect? dropShadowEffect;

  /// True when Gaussian blur is listed before drop shadow in the effect stack.
  final bool blurPrecedesShadow;
  final List<LayerFill> fills;

  /// How many of the [fills] are listed before drop shadow in the effect stack:
  /// all of them without [dropShadowEffect].
  final int fillsBeforeShadow;
  final BlendMode? blendMode;

  Layer({
    required this.shapes,
    required this.composition,
    required this.name,
    required this.id,
    required this.layerType,
    required this.parentId,
    this.refId,
    required this.masks,
    required this.transform,
    required this.solidWidth,
    required this.solidHeight,
    required this.solidColor,
    required this.timeStretch,
    required this.startFrame,
    required this.outFrame,
    required this.preCompWidth,
    required this.preCompHeight,
    this.text,
    this.textProperties,
    required this.inOutKeyframes,
    required this.matteType,
    this.isMatte = false,
    this.matteId,
    this.timeRemapping,
    required this.isHidden,
    this.blurEffect,
    this.dropShadowEffect,
    this.blurPrecedesShadow = false,
    this.fills = const [],
    this.fillsBeforeShadow = 0,
    this.blendMode,
  });

  @override
  String toString() {
    return toStringWithPrefix('');
  }

  String toStringWithPrefix(String prefix) {
    var sb = StringBuffer()
      ..write(prefix)
      ..write(name)
      ..write('\n');
    var parent = composition.layerModelForId(parentId);
    if (parent != null) {
      sb
        ..write('\t\tParents: ')
        ..write(parent.name);
      parent = composition.layerModelForId(parent.parentId);
      while (parent != null) {
        sb
          ..write('->')
          ..write(parent.name);
        parent = composition.layerModelForId(parent.parentId);
      }
      sb
        ..write(prefix)
        ..write('\n');
    }
    if (masks.isNotEmpty) {
      sb
        ..write(prefix)
        ..write('\tMasks: ')
        ..write(masks.length)
        ..write('\n');
    }
    if (solidWidth != 0 && solidHeight != 0) {
      sb
        ..write(prefix)
        ..write('\tBackground: ')
        ..write('${solidWidth}x$solidHeight $solidColor');
    }
    if (shapes.isNotEmpty) {
      sb
        ..write(prefix)
        ..write('\tShapes:\n');
      for (Object shape in shapes) {
        sb
          ..write(prefix)
          ..write('\t\t')
          ..write(shape)
          ..write('\n');
      }
    }
    return sb.toString();
  }
}
