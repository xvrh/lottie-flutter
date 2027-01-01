import '../composition.dart';
import '../model/content/shape_group.dart';
import '../model/content/shape_path.dart';
import '../model/font_character.dart';
import 'content_model_parser.dart';
import 'moshi/json_reader.dart';

class FontCharacterParser {
  static final JsonReaderOptions _names = JsonReaderOptions.of([
    'ch',
    'size',
    'w',
    'style',
    'fFamily',
    'data',
  ]);
  static final JsonReaderOptions _dataNames = JsonReaderOptions.of(['shapes']);

  FontCharacterParser._();

  static FontCharacter parse(JsonReader reader, LottieComposition composition) {
    String? character = '';
    var size = 0.0;
    var width = 0.0;
    String? style;
    String? fontFamily;
    var shapes = <ShapeGroup>[];

    reader.beginObject();
    while (reader.hasNext()) {
      switch (reader.selectName(_names)) {
        case 0:
          character = reader.nextString();
        case 1:
          size = reader.nextDouble();
        case 2:
          width = reader.nextDouble();
        case 3:
          style = reader.nextString();
        case 4:
          fontFamily = reader.nextString();
        case 5:
          reader.beginObject();
          while (reader.hasNext()) {
            switch (reader.selectName(_dataNames)) {
              case 0:
                reader.beginArray();
                while (reader.hasNext()) {
                  if (ContentModelParser.parse(reader, composition)
                      case var shape?) {
                    shapes.add(shape as ShapeGroup);
                  }
                }
                reader.endArray();
              default:
                reader.skipName();
                reader.skipValue();
            }
          }
          reader.endObject();
        default:
          reader.skipName();
          reader.skipValue();
      }
    }
    reader.endObject();

    return FontCharacter(
      shapes: shapes,
      character: character!,
      size: size,
      width: width,
      style: style ?? '',
      fontFamily: fontFamily ?? '',
    );
  }

  /// Before 4.8.0, Bodymovin exported each character twice, side by side, and
  /// the tangents of the first one were absolute. With [hasRelativeTangents],
  /// they are already converted.
  static void convertOldCharacter(
    FontCharacter character, {
    required bool hasRelativeTangents,
  }) {
    var shapes = character.shapes;
    if (shapes.isEmpty) return;
    shapes.removeRange(1, shapes.length);
    if (hasRelativeTangents) return;
    for (var path in shapes.first.items.whereType<ShapePath>()) {
      for (var keyframe in path.shapePath.keyframes) {
        keyframe.startValue?.convertAbsoluteTangents();
      }
    }
  }
}
