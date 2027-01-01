import 'dart:ui';

import '../composition.dart';
import '../model/animatable/animatable_color_value.dart';
import '../model/animatable/animatable_double_value.dart';
import '../model/content/layer_fill.dart';
import 'color_parser.dart';
import 'float_parser.dart';
import 'keyframes_parser.dart';
import 'moshi/json_reader.dart';
import 'value_parser.dart';

class LayerFillParser {
  static final JsonReaderOptions _effectNames = JsonReaderOptions.of(['ef']);
  static final JsonReaderOptions _parameterNames = JsonReaderOptions.of(['v']);

  LayerFillParser._();

  /// Returns null if the color or the opacity can't be read.
  static LayerFill? parse(JsonReader reader, LottieComposition composition) {
    List<int>? parameters;
    while (reader.hasNext()) {
      switch (reader.selectName(_effectNames)) {
        case 0:
          parameters = reader.nextSource();
        default:
          reader.skipName();
          reader.skipValue();
      }
    }
    if (parameters == null) {
      return null;
    }
    try {
      return _parseParameters(JsonReader.fromBytes(parameters), composition);
    } catch (_) {
      // A malformed effect must not fail the whole animation.
      return null;
    }
  }

  static LayerFill? _parseParameters(
    JsonReader reader,
    LottieComposition composition,
  ) {
    ParsedKeyframes<Color>? color;
    ParsedKeyframes<double>? opacity;
    reader.beginArray();
    // By position, as in lottie-web: After Effects translates the names.
    for (var index = 0; reader.hasNext(); index++) {
      switch (index) {
        case 2:
          color = _parseValue(reader, composition, colorParser);
        case 6:
          opacity = _parseValue(reader, composition, floatParser);
        default:
          reader.skipValue();
      }
    }

    if (color == null || opacity == null) {
      return null;
    }
    return LayerFill(
      color: AnimatableColorValue.fromKeyframes(
        color.keyframes,
        loop: color.loop,
      ),
      opacity: AnimatableDoubleValue.fromKeyframes(
        opacity.keyframes,
        loop: opacity.loop,
      ),
    );
  }

  static ParsedKeyframes<T>? _parseValue<T>(
    JsonReader reader,
    LottieComposition composition,
    ValueParser<T> valueParser,
  ) {
    ParsedKeyframes<T>? value;
    reader.beginObject();
    while (reader.hasNext()) {
      switch (reader.selectName(_parameterNames)) {
        case 0:
          value = KeyframesParser.parseOptional(
            reader,
            composition,
            valueParser,
          );
        default:
          reader.skipName();
          reader.skipValue();
      }
    }
    reader.endObject();

    if (value == null ||
        value.keyframes.isEmpty ||
        value.keyframes.any(
          (k) => k.startValue == null || k.endValue == null,
        )) {
      return null;
    }
    return value;
  }
}
