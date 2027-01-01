import '../animatable/animatable_color_value.dart';
import '../animatable/animatable_double_value.dart';

/// After Effects Fill, which recolors the whole layer.
class LayerFill {
  /// Its alpha is not used.
  final AnimatableColorValue color;

  /// From 0 to 1.
  final AnimatableDoubleValue opacity;

  LayerFill({required this.color, required this.opacity});
}
