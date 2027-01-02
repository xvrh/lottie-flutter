import '../composition.dart';
import '../model/animatable/animatable_color_value.dart';
import '../model/animatable/animatable_double_value.dart';
import '../model/animatable/animatable_integer_value.dart';
import '../model/animatable/animatable_path_value.dart';
import '../model/animatable/animatable_text_properties.dart';
import '../model/animatable/animatable_text_range_selector.dart';
import '../model/animatable/animatable_text_style.dart';
import '../model/content/text_range_basis.dart';
import '../model/content/text_range_units.dart';
import '../value/keyframe.dart';
import 'animatable_path_value_parser.dart';
import 'animatable_value_parser.dart';
import 'moshi/json_reader.dart';

class AnimatableTextPropertiesParser {
  static final JsonReaderOptions _propertiesNames = JsonReaderOptions.of([
    's', // Range selector
    'a', // Text style for this range
  ]);
  static final JsonReaderOptions _animatableRangePropertiesNames =
      JsonReaderOptions.of([
        's', // start
        'e', // end
        'o', // offset
        'r', // text range units (percent or index)
        'b', // what the range counts
        'rn', // random order
        'sm', // smoothness
        'a', // amount
        'xe', // ease high
        'ne', // ease low
      ]);
  static final JsonReaderOptions _animatablePropertiesNames =
      JsonReaderOptions.of([
        'fc',
        'sc',
        'sw',
        't',
        'o', // opacity
        'p', // position
      ]);

  AnimatableTextPropertiesParser();

  static AnimatableTextProperties parse(
    JsonReader reader,
    LottieComposition composition,
  ) {
    AnimatableTextStyle? textStyle;
    AnimatableTextRangeSelector? rangeSelector;

    reader.beginObject();
    while (reader.hasNext()) {
      switch (reader.selectName(_propertiesNames)) {
        case 0: // Range selector
          rangeSelector = _parseAnimatableTextRangeSelector(
            reader,
            composition,
          );
        case 1: // Text style for this range
          textStyle = _parseAnimatableTextStyle(reader, composition);
        default:
          reader.skipName();
          reader.skipValue();
      }
    }
    reader.endObject();

    if (textStyle?.position == null) {
      // The position moves a character in proportion to the part of it that is
      // inside of the range, the other properties apply to whole characters.
      rangeSelector = rangeSelector?.rounded();
    }

    return AnimatableTextProperties(
      textStyle: textStyle,
      rangeSelector: rangeSelector,
    );
  }

  static AnimatableTextRangeSelector _parseAnimatableTextRangeSelector(
    JsonReader reader,
    LottieComposition composition,
  ) {
    AnimatableDoubleValue? start;
    AnimatableDoubleValue? end;
    AnimatableDoubleValue? offset;
    var units = TextRangeUnits.charIndex;
    var basis = TextRangeBasis.characters;
    var isRandom = false;
    AnimatableDoubleValue? smoothness;
    AnimatableDoubleValue? amount;
    AnimatableDoubleValue? easeHigh;
    AnimatableDoubleValue? easeLow;

    reader.beginObject();
    while (reader.hasNext()) {
      switch (reader.selectName(_animatableRangePropertiesNames)) {
        case 0: // start
          start = _parseRangeValue(reader, composition);
        case 1: // end
          end = _parseRangeValue(reader, composition);
        case 2: // offset
          offset = _parseRangeValue(reader, composition);
        case 3: // text range units (percent or index)
          var textRangeUnits = reader.nextInt();
          if (textRangeUnits != 1 && textRangeUnits != 2) {
            composition.addWarning(
              'Unsupported text range units: $textRangeUnits',
            );
            units = TextRangeUnits.charIndex;
          } else {
            units = textRangeUnits == 1
                ? TextRangeUnits.percent
                : TextRangeUnits.charIndex;
          }
        case 4: // what the range counts
          if (reader.peek() == Token.nullToken) {
            reader.skipValue();
          } else {
            basis = switch (reader.nextInt()) {
              2 => TextRangeBasis.charactersWithoutSpaces,
              3 => TextRangeBasis.words,
              4 => TextRangeBasis.lines,
              _ => TextRangeBasis.characters,
            };
          }
        case 5: // random order
          if (reader.peek() == Token.number) {
            isRandom = num.tryParse(reader.nextString()) == 1;
          } else {
            reader.skipValue();
          }
        case 6: // smoothness
          smoothness = _parseRangeSetting(reader, composition);
        case 7: // amount
          amount = _parseRangeSetting(reader, composition);
        case 8: // ease high
          easeHigh = _parseRangeSetting(reader, composition);
        case 9: // ease low
          easeLow = _parseRangeSetting(reader, composition);
        default:
          reader.skipName();
          reader.skipValue();
      }
    }
    reader.endObject();

    // If no start value is provided, default to a non-animated value of 0 to match
    // After Effects/Bodymovin.
    if (start == null && end != null) {
      start = AnimatableDoubleValue.fromKeyframes([Keyframe.nonAnimated(0)]);
    }

    return AnimatableTextRangeSelector(
      start: start,
      end: end,
      offset: offset,
      units: units,
      basis: basis,
      isRandom: isRandom,
      smoothness: smoothness,
      amount: amount,
      easeHigh: easeHigh,
      easeLow: easeLow,
    );
  }

  /// Parses a value that the range can do without. Returns null if it can't be
  /// read: it must not prevent the animation from loading.
  static AnimatableDoubleValue? _parseRangeSetting(
    JsonReader reader,
    LottieComposition composition,
  ) {
    // Read from a copy, as an error leaves the reader in the middle of the value.
    var json = reader.nextSource();
    if (json == null) {
      return null;
    }
    try {
      var value = _parseRangeValue(JsonReader.fromBytes(json), composition);
      if (value.keyframes.isNotEmpty &&
          value.keyframes.every((keyframe) => keyframe.startValue != null)) {
        return value;
      }
    } catch (_) {
      return null;
    }
    return null;
  }

  static AnimatableDoubleValue _parseRangeValue(
    JsonReader reader,
    LottieComposition composition,
  ) {
    var value = AnimatableValueParser.parseFloat(reader, composition);
    for (var keyframe in value.keyframes) {
      // The last keyframe can have no value.
      keyframe.endValue ??= keyframe.startValue;
    }
    return value;
  }

  static AnimatableTextStyle _parseAnimatableTextStyle(
    JsonReader reader,
    LottieComposition composition,
  ) {
    AnimatableColorValue? color;
    AnimatableColorValue? stroke;
    AnimatableDoubleValue? strokeWidth;
    AnimatableDoubleValue? tracking;
    AnimatableIntegerValue? opacity;
    AnimatablePathValue? position;

    reader.beginObject();
    while (reader.hasNext()) {
      switch (reader.selectName(_animatablePropertiesNames)) {
        case 0:
          color = AnimatableValueParser.parseColor(reader, composition);
        case 1:
          stroke = AnimatableValueParser.parseColor(reader, composition);
        case 2:
          strokeWidth = AnimatableValueParser.parseFloat(reader, composition);
        case 3:
          tracking = AnimatableValueParser.parseFloat(reader, composition);
        case 4: // opacity
          opacity = AnimatableValueParser.parseInteger(reader, composition);
        case 5: // position
          if (reader.peek() == Token.nullToken) {
            reader.skipValue();
          } else {
            position = AnimatablePathValueParser.parseProperty(
              reader,
              composition,
            );
          }
        default:
          reader.skipName();
          reader.skipValue();
      }
    }
    reader.endObject();

    return AnimatableTextStyle(
      color: color,
      stroke: stroke,
      strokeWidth: strokeWidth,
      tracking: tracking,
      opacity: opacity,
      position: position,
    );
  }
}
