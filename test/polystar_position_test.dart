import 'dart:convert';
import 'dart:typed_data';
import 'dart:ui';

import 'package:flutter_test/flutter_test.dart';
import 'package:lottie/lottie.dart';

const _transparent = Color(0x00000000);
const _red = Color(0xffff0000);

const _fill =
    '{"ty": "fl", "c": {"a": 0, "k": [1, 0, 0, 1]}, "o": {"a": 0, "k": 100}, "r": 1}';
const _stroke =
    '{"ty": "st", "c": {"a": 0, "k": [1, 0, 0, 1]}, "o": {"a": 0, "k": 100}, '
    '"w": {"a": 0, "k": 4}, "lc": 1, "lj": 1}';
const _trim =
    '{"ty": "tm", "s": {"a": 0, "k": 0}, "e": {"a": 0, "k": 50}, '
    '"o": {"a": 0, "k": 0}, "m": 1}';

const _animatedPosition =
    '{"a": 1, "k": [{"t": 0, "s": [20, 20], '
    '"o": {"x": 0, "y": 0}, "i": {"x": 1, "y": 1}}, {"t": 20, "s": [80, 60]}]}';

void main() {
  // The middle of the first edge, clockwise from the top vertex.
  for (var (name, type, edge) in const [
    ('star', 1, Offset(1.5, -8.5)),
    ('polygon', 2, Offset(5.5, -7.5)),
  ]) {
    test('a $name without a position is centered on its origin', () async {
      var drawable = _drawable(type, '{"a": 0, "k": [0, 0]}');
      expect(await _pixel(drawable, 0, 2, 2), _red);
      expect(await _pixel(drawable, 0, 60, 40), _transparent);
    });

    test('a $name is drawn at its position', () async {
      var drawable = _drawable(type, '{"a": 0, "k": [60, 40]}');
      expect(await _pixel(drawable, 0, 60, 40), _red);
      expect(await _pixel(drawable, 0, 2, 2), _transparent);
    });

    test('a $name follows its animated position', () async {
      var drawable = _drawable(type, _animatedPosition);
      for (var progress in const [0.0, 1.0, 0.5, 0.5, 0.0, 1.0]) {
        var center = Offset.lerp(
          const Offset(20, 20),
          const Offset(80, 60),
          progress,
        )!;
        for (var (point, color) in [
          (center, _red),
          (center + const Offset(25, 0), _transparent),
          (center - const Offset(0, 18), _transparent),
        ]) {
          expect(
            await _pixel(drawable, progress, point.dx, point.dy),
            color,
            reason: '$point at $progress',
          );
        }
        // Nothing is left from the frames drawn before.
        var fresh = _drawable(type, _animatedPosition);
        expect(
          (await _render(drawable, progress)).buffer.asUint8List(),
          (await _render(fresh, progress)).buffer.asUint8List(),
          reason: 'at $progress',
        );
      }
    });

    test('the trimmed stroke of a $name follows its position', () async {
      var drawable = _drawable(
        type,
        '{"a": 0, "k": [60, 40]}',
        contents: '$_trim, $_stroke',
      );
      expect(await _pixel(drawable, 0, 60 + edge.dx, 40 + edge.dy), _red);
      expect(
        await _pixel(drawable, 0, 60 - edge.dx, 40 + edge.dy),
        _transparent,
      );
    });
  }
}

/// A star or a polygon of radius 12 in a 100x100 composition of 20 frames.
LottieDrawable _drawable(int type, String position, {String contents = _fill}) {
  var composition = LottieComposition.parseJsonBytes(
    utf8.encode('''
{"v": "5.7.0", "fr": 10, "ip": 0, "op": 20, "w": 100, "h": 100, "layers": [
  {"ty": 4, "ind": 1, "ip": 0, "op": 20, "st": 0, "sr": 1,
   "ks": {"o": {"a": 0, "k": 100}, "p": {"a": 0, "k": [0, 0, 0]},
          "a": {"a": 0, "k": [0, 0, 0]}, "s": {"a": 0, "k": [100, 100, 100]},
          "r": {"a": 0, "k": 0}},
   "shapes": [
     {"ty": "sr", "sy": $type, "d": 1, "p": $position,
      "pt": {"a": 0, "k": 5}, "r": {"a": 0, "k": 0},
      "or": {"a": 0, "k": 12}, "os": {"a": 0, "k": 0},
      "ir": {"a": 0, "k": 6}, "is": {"a": 0, "k": 0}},
     $contents]}
]}'''),
  );
  return LottieDrawable(composition);
}

Future<ByteData> _render(LottieDrawable drawable, double progress) async {
  var recorder = PictureRecorder();
  drawable
    ..setProgress(progress)
    ..draw(Canvas(recorder), const Rect.fromLTWH(0, 0, 100, 100));
  var image = await recorder.endRecording().toImage(100, 100);
  return (await image.toByteData())!;
}

Future<Color> _pixel(
  LottieDrawable drawable,
  double progress,
  double x,
  double y,
) async {
  var data = await _render(drawable, progress);
  var offset = (y.floor() * 100 + x.floor()) * 4;
  return Color.fromARGB(
    data.getUint8(offset + 3),
    data.getUint8(offset),
    data.getUint8(offset + 1),
    data.getUint8(offset + 2),
  );
}
