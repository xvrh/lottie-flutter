import 'dart:convert';
import 'dart:ui';

import 'package:flutter_test/flutter_test.dart';
import 'package:lottie/lottie.dart';

const _none = Color(0x00000000);
const _red = Color(0xffff0000);
const _green = Color(0xff00ff00);
const _blue = Color(0xff0000ff);

const _video = {'ty': 9, 'td': 1};

void main() {
  for (var (matte, matteType) in [('a matte', 1), ('an inverted matte', 2)]) {
    group('A layer with $matte that is an unsupported layer', () {
      var layer = _solid(10, 10, '#00ff00', {'tt': matteType});

      for (var MapEntry(key: name, value: type) in {
        'audio': 6,
        'video': 9,
        'camera': 13,
        'data': 15,
        'unknown': 99,
      }.entries) {
        test('leaves the layer above the $name layer alone', () async {
          expect(
            await _colors([
              _solid(0, 10, '#ff0000'),
              {'ty': type, 'td': 1},
              layer,
            ]),
            [_red, _red, _green],
          );
        });
      }

      test('is drawn without a matte when it is the top layer', () async {
        expect(await _colors([_video, layer]), [_none, _none, _green]);
      });

      test('is drawn without a matte when the matte has effects', () async {
        expect(
          await _colors([
            {
              ..._video,
              'bm': 1,
              'ef': [
                {
                  'ty': 29,
                  'ef': [
                    {
                      'ty': 0,
                      'v': {'k': 10},
                    },
                  ],
                },
              ],
              'masksProperties': [_mask],
            },
            layer,
          ]),
          [_none, _none, _green],
        );
      });

      test('keeps the matte of the layers above', () async {
        expect(await _colors([..._mattedBlue, _video, layer]), [
          _blue,
          _none,
          _green,
        ]);
      });

      test('keeps the matte of the layers below', () async {
        expect(await _colors([_video, layer, ..._mattedBlue]), [
          _blue,
          _none,
          _green,
        ]);
      });

      test('keeps its matte when the unsupported layer is not one', () async {
        expect(
          await _colors([
            _solid(0, 5, '#ff0000', {'td': 1}),
            {'ty': 6},
            _solid(0, 10, '#00ff00', {'tt': matteType, 'tp': 1}),
          ]),
          matteType == 1 ? [_green, _none, _none] : [_none, _green, _none],
        );
      });

      test('is drawn the same in a pre-composition', () async {
        expect(
          await _colors(
            [
              {'ty': 0, 'refId': 'comp', 'w': 20, 'h': 10},
            ],
            preComposition: [_solid(0, 10, '#ff0000'), _video, layer],
          ),
          [_red, _red, _green],
        );
      });
    });
  }

  for (var td in [null, true, false, '1', <String, Object>{}]) {
    test('A layer loads when its td is $td', () async {
      expect(
        await _colors([
          {..._solid(0, 10, '#ff0000'), 'td': td},
        ]),
        [_red, _red, _none],
      );
    });
  }
}

final _mattedBlue = [
  _solid(0, 5, '#ff0000', {'td': 1}),
  _solid(0, 10, '#0000ff', {'tt': 1}),
];

const _mask = {
  'mode': 'a',
  'inv': true,
  'pt': {
    'k': {
      'i': [
        [0, 0],
        [0, 0],
        [0, 0],
      ],
      'o': [
        [0, 0],
        [0, 0],
        [0, 0],
      ],
      'v': [
        [0, 0],
        [1, 0],
        [0, 1],
      ],
      'c': true,
    },
  },
  'o': {'k': 100},
};

Map<String, Object> _solid(
  int x,
  int width,
  String color, [
  Map<String, Object> properties = const {},
]) => {
  'ty': 1,
  'sw': width,
  'sh': 10,
  'sc': color,
  'ks': {
    'p': {
      'k': [x, 0, 0],
    },
  },
  ...properties,
};

List<Map<String, Object?>> _layers(List<Map<String, Object?>> layers) => [
  for (var (index, layer) in layers.indexed)
    {'ind': index + 1, 'ip': 0, 'op': 60, ...layer},
];

/// The colors in the left and the right half of the first 10 pixels, and in the
/// next 10 pixels.
Future<List<Color>> _colors(
  List<Map<String, Object?>> layers, {
  List<Map<String, Object?>> preComposition = const [],
}) async {
  var composition = await LottieComposition.fromBytes(
    utf8.encode(
      jsonEncode({
        'v': '5.7.4',
        'fr': 60,
        'ip': 0,
        'op': 60,
        'w': 20,
        'h': 10,
        'assets': [
          {'id': 'comp', 'layers': _layers(preComposition)},
        ],
        'layers': _layers(layers),
      }),
    ),
  );
  var recorder = PictureRecorder();
  (LottieDrawable(composition)..setProgress(0.5)).draw(
    Canvas(recorder),
    const Rect.fromLTWH(0, 0, 20, 10),
  );
  var picture = recorder.endRecording();
  var image = await picture.toImage(20, 10);
  picture.dispose();
  var pixels = (await image.toByteData())!;
  image.dispose();
  return [
    for (var x in [2, 7, 15])
      Color.fromARGB(
        pixels.getUint8((5 * 20 + x) * 4 + 3),
        pixels.getUint8((5 * 20 + x) * 4),
        pixels.getUint8((5 * 20 + x) * 4 + 1),
        pixels.getUint8((5 * 20 + x) * 4 + 2),
      ),
  ];
}
