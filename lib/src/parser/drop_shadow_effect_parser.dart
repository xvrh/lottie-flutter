import '../composition.dart';
import '../model/animatable/animatable_color_value.dart';
import '../model/animatable/animatable_double_value.dart';
import '../model/content/drop_shadow_effect.dart';
import 'animatable_value_parser.dart';
import 'effect_parameters_parser.dart';
import 'moshi/json_reader.dart';

class DropShadowEffectParser {
  static final JsonReaderOptions _innerEffectNames = JsonReaderOptions.of([
    'nm',
    'v',
  ]);

  AnimatableColorValue? _color;
  AnimatableDoubleValue? _opacity;
  AnimatableDoubleValue? _direction;
  AnimatableDoubleValue? _distance;
  AnimatableDoubleValue? _radius;

  /// Returns null if a parameter is missing or can't be read.
  DropShadowEffect? parse(JsonReader reader, LottieComposition composition) {
    return parseEffectParameters(
      reader,
      (reader) => _parseParameters(reader, composition),
    );
  }

  DropShadowEffect? _parseParameters(
    JsonReader reader,
    LottieComposition composition,
  ) {
    reader.beginArray();
    while (reader.hasNext()) {
      _maybeParseInnerEffect(reader, composition);
    }

    var color = _color;
    var opacity = _opacity;
    var direction = _direction;
    var distance = _distance;
    var radius = _radius;
    if (color != null &&
        opacity != null &&
        direction != null &&
        distance != null &&
        radius != null &&
        hasAllValues(color.keyframes) &&
        hasAllValues(opacity.keyframes) &&
        hasAllValues(direction.keyframes) &&
        hasAllValues(distance.keyframes) &&
        hasAllValues(radius.keyframes)) {
      return DropShadowEffect(
        color: color,
        opacity: opacity,
        direction: direction,
        distance: distance,
        radius: radius,
      );
    }
    return null;
  }

  void _maybeParseInnerEffect(
    JsonReader reader,
    LottieComposition composition,
  ) {
    var currentEffectName = '';
    reader.beginObject();
    while (reader.hasNext()) {
      switch (reader.selectName(_innerEffectNames)) {
        case 0:
          currentEffectName = reader.nextString();
        case 1:
          switch (currentEffectName) {
            case 'Shadow Color':
              _color = AnimatableValueParser.parseColor(reader, composition);
            case 'Opacity':
              _opacity = AnimatableValueParser.parseFloat(reader, composition);
            case 'Direction':
              _direction = AnimatableValueParser.parseFloat(
                reader,
                composition,
              );
            case 'Distance':
              _distance = AnimatableValueParser.parseFloat(reader, composition);
            case 'Softness':
              _radius = AnimatableValueParser.parseFloat(reader, composition);
            default:
              reader.skipValue();
          }
        default:
          reader.skipName();
          reader.skipValue();
      }
    }
    reader.endObject();
  }
}
