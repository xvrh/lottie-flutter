import 'dart:convert';
import 'dart:typed_data';
import 'dart:ui';

import 'package:flutter_test/flutter_test.dart';
import 'package:lottie/lottie.dart';

const _red = Color(0xffff0000);
const _transparent = Color(0x00000000);

const _solid = <String, Object?>{'ty': 1, 'sw': 10, 'sh': 10, 'sc': '#ff0000'};

const _layers = <String, Map<String, Object?>>{
  'solid': _solid,
  'pre-composition': {'ty': 0, 'refId': 'comp', 'w': 10, 'h': 10},
  'shape': {
    'ty': 4,
    'shapes': [
      {
        'ty': 'rc',
        'p': {
          'k': [5, 5],
        },
        's': {
          'k': [10, 10],
        },
        'r': {'k': 0},
      },
      {
        'ty': 'fl',
        'c': {
          'k': [1, 0, 0, 1],
        },
        'o': {'k': 100},
      },
    ],
  },
};

const _leftHalfMask = {
  'mode': 'a',
  'pt': {
    'k': {
      'i': [
        [0, 0],
        [0, 0],
        [0, 0],
        [0, 0],
      ],
      'o': [
        [0, 0],
        [0, 0],
        [0, 0],
        [0, 0],
      ],
      'v': [
        [0, 0],
        [5, 0],
        [5, 10],
        [0, 10],
      ],
      'c': true,
    },
  },
  'o': {'k': 100},
};

void main() {
  for (var MapEntry(key: type, value: layer) in _layers.entries) {
    for (var MapEntry(key: name, value: hasMask) in {
      'hasMask: false': {'hasMask': false},
      'hasMask: true': {'hasMask': true},
      'hasMask: null': {'hasMask': null},
      'no hasMask': <String, Object?>{},
    }.entries) {
      test('A $type layer with null masks and $name has no masks', () async {
        var composition = await _composition([
          {...hasMask, 'masksProperties': null, ...layer},
        ]);

        expect(composition.warnings, isEmpty);
        var pixels = await _render(composition);
        expect(_pixel(pixels, 2, 5), _red);
        expect(pixels, await _render(await _composition([layer])));
      });
    }
  }

  test('The masks of the other layers still apply', () async {
    var pixels = await _render(
      await _composition([
        {..._solid, 'sw': 1, 'masksProperties': null},
        {
          ..._solid,
          'masksProperties': [_leftHalfMask],
        },
      ]),
    );

    expect(_pixel(pixels, 2, 5), _red);
    expect(_pixel(pixels, 7, 5), _transparent);
  });
}

Future<LottieComposition> _composition(List<Map<String, Object?>> layers) {
  return LottieComposition.fromBytes(
    utf8.encode(
      jsonEncode({
        'v': '5.7.4',
        'fr': 60,
        'ip': 0,
        'op': 60,
        'w': 10,
        'h': 10,
        'assets': [
          {
            'id': 'comp',
            'layers': [_solid],
          },
        ],
        'layers': layers,
      }),
    ),
  );
}

Future<Uint8List> _render(LottieComposition composition) async {
  var recorder = PictureRecorder();
  LottieDrawable(composition)
      .draw(Canvas(recorder), const Rect.fromLTWH(0, 0, 10, 10));
  var picture = recorder.endRecording();
  var image = await picture.toImage(10, 10);
  var bytes = await image.toByteData();
  image.dispose();
  picture.dispose();
  return bytes!.buffer.asUint8List();
}

Color _pixel(Uint8List pixels, int x, int y) {
  var i = (y * 10 + x) * 4;
  return Color.fromARGB(pixels[i + 3], pixels[i], pixels[i + 1], pixels[i + 2]);
}
