import '../composition.dart';
import '../model/content/content_model.dart';
import 'animatable_transform_parser.dart';
import 'circle_shape_parser.dart';
import 'gradient_fill_parser.dart';
import 'gradient_stroke_parser.dart';
import 'merge_paths_parser.dart';
import 'moshi/json_reader.dart';
import 'polysar_shape_parser.dart';
import 'rectangle_shape_parser.dart';
import 'repeat_parser.dart';
import 'rounded_corners_parser.dart';
import 'shape_fill_parser.dart';
import 'shape_group_parser.dart';
import 'shape_path_parser.dart';
import 'shape_stroke_parser.dart';
import 'shape_trim_path_parser.dart';

class ContentModelParser {
  static final JsonReaderOptions _firstNames = JsonReaderOptions.of([
    'ty',
    'ind',
  ]);
  static final JsonReaderOptions _names = JsonReaderOptions.of(['ty', 'it']);

  ContentModelParser._();

  static ContentModel? parse(JsonReader reader, LottieComposition composition) {
    reader.beginObject();
    var type = _parseType(reader);

    ContentModel? model;
    switch (type) {
      case null:
        break;
      case 'gr':
        model = ShapeGroupParser.parse(reader, composition);
      case 'st':
        model = ShapeStrokeParser.parse(reader, composition);
      case 'gs':
        model = GradientStrokeParser.parse(reader, composition);
      case 'fl':
        model = ShapeFillParser.parse(reader, composition);
      case 'gf':
        model = GradientFillParser.parse(reader, composition);
      case 'tr':
        model = AnimatableTransformParser.parse(reader, composition);
      case 'sh':
        model = ShapePathParser.parse(reader, composition);
      case 'el':
        model = CircleShapeParser.parse(reader, composition);
      case 'rc':
        model = RectangleShapeParser.parse(reader, composition);
      case 'tm':
        model = ShapeTrimPathParser.parse(reader, composition);
      case 'sr':
        model = PolystarShapeParser.parse(reader, composition);
      case 'mm':
        model = MergePathsParser.parse(reader);
      case 'rp':
        model = RepeaterParser.parse(reader, composition);
      case 'rd':
        model = RoundedCornersParser.parse(reader, composition);
      default:
        composition.addWarning('Unknown shape type $type');
    }

    while (reader.hasNext()) {
      reader.skipValue();
    }
    reader.endObject();

    return model;
  }

  static String? _parseType(JsonReader reader) {
    var typeAhead = reader.typesAhead.remove(reader.position);
    while (reader.hasNext()) {
      switch (reader.selectName(_firstNames)) {
        case 0:
          return reader.nextString();
        case 1:
          reader.skipValue();
        default:
          return typeAhead ??
              reader.lookAhead(() => _skipToType(reader), reader.nextString);
      }
    }
    return null;
  }

  static bool _skipToType(JsonReader reader) {
    while (reader.hasNext()) {
      switch (reader.selectName(_names)) {
        case 0:
          return true;
        case 1:
          _findTypesOfItems(reader);
        default:
          reader.skipName();
          reader.skipValue();
      }
    }
    return false;
  }

  static void _findTypesOfItems(JsonReader reader) {
    if (reader.peek() != Token.beginArray) {
      reader.skipValue();
      return;
    }
    reader.beginArray();
    while (reader.hasNext()) {
      if (reader.peek() != Token.beginObject) {
        reader.skipValue();
        continue;
      }
      reader.beginObject();
      var position = reader.position;
      for (var isFirst = true; _skipToType(reader); isFirst = false) {
        if (isFirst && reader.peek() == Token.string) {
          reader.typesAhead[position] = reader.nextString();
        } else {
          reader.skipValue();
        }
      }
      reader.endObject();
    }
    reader.endArray();
  }
}
