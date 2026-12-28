import 'dart:convert';
import 'dart:typed_data';
import 'dart:ui';

import 'package:flutter_test/flutter_test.dart';
import 'package:lottie/lottie.dart';

const _red = Color(0xffff0000);
const _blue = Color(0xff0000ff);

const _layerTypes = <String, Map<String, Object>>{
  'pre-composition': {'ty': 0, 'refId': 'comp', 'w': 10, 'h': 10},
  'solid': {'ty': 1, 'sw': 10, 'sh': 10, 'sc': '#0000ff'},
  'image': {'ty': 2, 'refId': 'image'},
  'null': {'ty': 3},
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
          'k': [0, 0, 1, 1],
        },
        'o': {'k': 100},
      },
    ],
  },
  'text': {
    'ty': 5,
    't': {
      'd': {
        'k': [
          {
            't': 0,
            's': {
              's': 40,
              'f': 'Font',
              't': 'A',
              'j': 0,
              'tr': 0,
              'lh': 10,
              'ls': 0,
              'fc': [0, 0, 1],
              'ps': [0, 0],
              'sz': [40, 40],
            },
          },
        ],
      },
    },
  },
  'video': {'ty': 9},
};

const _layersDrawingNothing = {'null', 'video'};

void main() {
  for (var MapEntry(key: name, value: layer) in _layerTypes.entries) {
    group('A $name layer without a transform', () {
      test('is drawn at the origin', () async {
        expect(
          _centerPixel(await _render([layer, _solid()])),
          _layersDrawingNothing.contains(name) ? _red : _blue,
        );
      });

      for (var MapEntry(key: role, value: layers) in {
        'alone': (Map<String, Object?> layer) => [layer],
        'auto-oriented': (Map<String, Object?> layer) => [
          {...layer, 'ao': 1},
        ],
        'as a parent': (Map<String, Object?> layer) => [
          _solid({'parent': 1}),
          layer,
        ],
        'with a parent': (Map<String, Object?> layer) => [
          {...layer, 'parent': 2},
          _solid(),
        ],
        'as a matte': (Map<String, Object?> layer) => [
          {...layer, 'td': 1},
          _solid({'tt': 1}),
          _solid({'sc': '#00ff00'}),
        ],
        'as an inverted matte': (Map<String, Object?> layer) => [
          {...layer, 'td': 1},
          _solid({'tt': 2}),
          _solid({'sc': '#00ff00'}),
        ],
        'with a matte': (Map<String, Object?> layer) => [
          _solid({'td': 1}),
          {...layer, 'tt': 1},
        ],
        'with a mask': (Map<String, Object?> layer) => [
          {
            ...layer,
            'masksProperties': [_mask],
          },
        ],
      }.entries) {
        test('$role renders like with an empty transform', () async {
          expect(
            await _render(layers(layer)),
            await _render(layers({...layer, 'ks': <String, Object>{}})),
          );
        });

        test('$role renders the same with a null transform', () async {
          var withoutTransform = await _render(layers(layer));
          expect(
            await _render(layers({'ks': null, ...layer})),
            withoutTransform,
          );
          expect(
            await _render(layers({...layer, 'ks': null})),
            withoutTransform,
          );
        });
      }
    });
  }

  test('An unsupported layer without a transform still warns', () async {
    var video = _layerTypes['video']!;
    for (var layer in [
      video,
      {...video, 'ks': null},
    ]) {
      var composition = await _composition([layer, _solid()]);
      LottieDrawable(composition);

      expect(composition.warnings, ['Unknown layer type LayerType.unknown']);
    }
  });
}

const _mask = {
  'mode': 'a',
  'inv': false,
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
        [10, 0],
        [0, 10],
      ],
      'c': true,
    },
  },
  'o': {'k': 100},
};

Map<String, Object?> _solid([Map<String, Object?> properties = const {}]) => {
  'ty': 1,
  'ind': 2,
  'sw': 6,
  'sh': 6,
  'sc': '#ff0000',
  'ks': {
    'p': {
      'k': [3, 3, 0],
    },
  },
  ...properties,
};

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
            'layers': [
              {..._layerTypes['solid']!, 'ks': <String, Object>{}},
            ],
          },
          {'id': 'image', 'w': 10, 'h': 10, 'p': 'image.png'},
        ],
        'fonts': {
          'list': [
            {
              'fName': 'Font',
              'fFamily': 'Font',
              'fStyle': 'Regular',
              'ascent': 75,
            },
          ],
        },
        'layers': [
          for (var layer in layers) {'ind': 1, 'ip': 0, 'op': 60, ...layer},
        ],
      }),
    ),
  );
}

Future<Uint8List> _render(List<Map<String, Object?>> layers) async {
  var composition = await _composition(layers);
  composition.images['image']!.loadedImage = await _toImage(
    (canvas) => canvas.drawColor(_blue, BlendMode.src),
  );
  var drawable = LottieDrawable(composition)..setProgress(0.5);
  var image = await _toImage(
    (canvas) => drawable.draw(canvas, const Rect.fromLTWH(0, 0, 10, 10)),
  );
  var pixels = (await image.toByteData())!;
  image.dispose();
  return pixels.buffer.asUint8List();
}

Future<Image> _toImage(void Function(Canvas) draw) async {
  var recorder = PictureRecorder();
  draw(Canvas(recorder));
  var picture = recorder.endRecording();
  var image = await picture.toImage(10, 10);
  picture.dispose();
  return image;
}

Color _centerPixel(Uint8List pixels) {
  var offset = (5 * 10 + 5) * 4;
  return Color.fromARGB(
    pixels[offset + 3],
    pixels[offset],
    pixels[offset + 1],
    pixels[offset + 2],
  );
}
