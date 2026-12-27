import 'dart:ui';

import '../value/scale_xyz.dart';
import 'moshi/json_reader.dart';

Offset scaleXYParser(JsonReader reader) {
  var isArray = reader.peek() == Token.beginArray;
  if (isArray) {
    reader.beginArray();
  }
  var sx = reader.nextDouble();
  var sy = reader.nextDouble();
  var sz = reader.peek() == Token.number ? reader.nextDouble() : 100.0;
  while (reader.hasNext()) {
    reader.skipValue();
  }
  if (isArray) {
    reader.endArray();
  }
  return ScaleXYZ(sx / 100.0, sy / 100.0, sz / 100.0);
}
