import '../value/keyframe.dart';
import 'moshi/json_reader.dart';

final JsonReaderOptions _effectNames = JsonReaderOptions.of(['ef']);

/// Reads the rest of an effect, and its parameters with [parse]. Returns null
/// if they are missing or can't be read.
T? parseEffectParameters<T>(
  JsonReader reader,
  T? Function(JsonReader reader) parse,
) {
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
    return parse(JsonReader.fromBytes(parameters));
  } catch (_) {
    // A malformed effect must not fail the whole animation.
    return null;
  }
}

/// Whether a parameter with these [keyframes] has a value on each frame.
bool hasAllValues(List<Keyframe<Object?>> keyframes) =>
    keyframes.isNotEmpty &&
    keyframes.every((k) => k.startValue != null && k.endValue != null);
