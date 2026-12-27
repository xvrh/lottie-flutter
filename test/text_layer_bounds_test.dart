import 'dart:convert';
import 'dart:typed_data';
import 'dart:ui' hide TextStyle;

import 'package:flutter/rendering.dart';
import 'package:flutter/widgets.dart' hide Image;
import 'package:flutter_test/flutter_test.dart';
import 'package:lottie/lottie.dart';

const _center = {
  'p': {
    'k': [50, 50],
  },
  'a': {
    'k': [50, 50],
  },
};

/// A black text near the bottom right corner of the composition.
const _text = <String, Object>{
  'ty': 5,
  'ks': {
    'p': {
      'k': [60, 85],
    },
  },
  't': {
    'd': {
      'k': [
        {
          't': 0,
          's': {
            's': 20,
            'f': 'Font',
            't': 'ab',
            'j': 0,
            'tr': 0,
            'lh': 20,
            'ls': 0,
            'fc': [0, 0, 0],
          },
        },
      ],
    },
  },
};

const _solid = <String, Object>{
  'ty': 1,
  'sw': 100,
  'sh': 100,
  'sc': '#000000',
  'ks': _center,
};

/// Covers the text, and nothing near the top left corner.
final _solidOverText = <String, Object>{
  ..._solid,
  'sw': 40,
  'sh': 40,
  'ks': {
    'p': {
      'k': [60, 60],
    },
  },
};

const _preComp = <String, Object>{
  'ty': 0,
  'refId': 'text',
  'w': 100,
  'h': 100,
  'ks': _center,
};

Map<String, Object> _mask(List<List<num>> vertices, {bool inverted = false}) {
  const noTangents = [
    [0, 0],
    [0, 0],
    [0, 0],
    [0, 0],
  ];
  return {
    'masksProperties': [
      {
        'mode': 'a',
        'inv': inverted,
        'pt': {
          'k': {'i': noTangents, 'o': noTangents, 'v': vertices, 'c': true},
        },
        'o': {'k': 100},
      },
    ],
  };
}

// In the coordinates of the text: over it, and away from it.
final _maskOverText = _mask([
  [-10, -40],
  [60, -40],
  [60, 20],
  [-10, 20],
]);
final _invertedMaskAwayFromText = _mask([
  [-60, -80],
  [-50, -80],
  [-50, -70],
  [-60, -70],
], inverted: true);

/// Each of them draws the text through an offscreen buffer as large as its
/// bounds, and must look like the text alone.
final _animations = <String, List<Map<String, Object>>>{
  'with a blend mode': [
    {..._text, 'bm': 1},
  ],
  'with a mask': [
    {..._text, ..._maskOverText},
  ],
  'with an inverted mask': [
    {..._text, ..._invertedMaskAwayFromText},
  ],
  'with a matte': [
    {..._solid, 'td': 1},
    {..._text, 'tt': 1},
  ],
  'used as a matte': [
    {..._text, 'td': 1},
    {..._solidOverText, 'tt': 1},
  ],
  'in a pre-composition with a blend mode': [
    {..._preComp, 'bm': 1},
  ],
  'in a pre-composition with a matte': [
    {..._solid, 'td': 1},
    {..._preComp, 'tt': 1},
  ],
  'in a pre-composition used as a matte': [
    {..._preComp, 'td': 1},
    {..._solidOverText, 'tt': 1},
  ],
};

void main() {
  for (var MapEntry(key: name, value: layers) in _animations.entries) {
    group('A text $name', () {
      for (var (size, fit) in const [
        (Size(50, 50), BoxFit.contain),
        (Size(100, 100), BoxFit.contain),
        (Size(150, 150), BoxFit.contain),
        (Size(400, 400), BoxFit.contain),
        (Size(300, 150), BoxFit.fill),
        (Size(400, 300), BoxFit.cover),
      ]) {
        test(
          'is drawn at ${size.width}x${size.height} (${fit.name})',
          () async {
            var expected = await _render([_text], size, fit);
            expect(expected.any((channel) => channel != 0), isTrue);
            _expectSamePixels(await _render(layers, size, fit), expected, size);
          },
        );
      }

      test('is drawn at each size of a same drawable', () async {
        var drawable = _drawable(layers);
        for (var side in const [400.0, 100.0, 200.0]) {
          var size = Size(side, side);
          _expectSamePixels(
            await _draw(drawable, size, BoxFit.contain),
            await _render([_text], size, BoxFit.contain),
            size,
          );
        }
      });
    });
  }

  for (var (name, renderCache) in const [
    ('raster', RenderCache.raster),
    ('drawing', RenderCache.drawingCommands),
  ]) {
    testWidgets('A text with a mask is drawn by the $name cache', (
      tester,
    ) async {
      const size = Size(400, 400);
      tester.view
        ..physicalSize = size
        ..devicePixelRatio = 1;
      addTearDown(tester.view.reset);

      Future<Uint8List> render(Map<String, Object> layer) async {
        await tester.pumpWidget(
          RepaintBoundary(
            child: RawLottie(
              composition: _composition([layer]),
              renderCache: renderCache,
              fit: BoxFit.contain,
            ),
          ),
        );
        var boundary = tester.renderObject<RenderRepaintBoundary>(
          find.byType(RepaintBoundary).first,
        );
        return (await tester.runAsync(() async {
          var image = await boundary.toImage();
          var pixels = (await image.toByteData())!;
          image.dispose();
          return pixels.buffer.asUint8List();
        }))!;
      }

      var expected = await render(_text);
      expect(expected.any((channel) => channel != 0), isTrue);
      _expectSamePixels(
        await render({..._text, ..._maskOverText}),
        expected,
        size,
      );
    });
  }
}

LottieDrawable _drawable(List<Map<String, Object>> layers) =>
    LottieDrawable(_composition(layers));

LottieComposition _composition(List<Map<String, Object>> layers) =>
    LottieComposition.parseJsonBytes(
      utf8.encode(
        jsonEncode({
          'v': '5.7.4',
          'fr': 30,
          'ip': 0,
          'op': 30,
          'w': 100,
          'h': 100,
          'fonts': {
            'list': [
              {
                'fName': 'Font',
                'fFamily': 'Roboto',
                'fStyle': 'Regular',
                'ascent': 75,
              },
            ],
          },
          'assets': [
            {
              'id': 'text',
              'layers': [
                {'ind': 1, 'ip': 0, 'op': 30, ..._text},
              ],
            },
          ],
          'layers': [
            for (var (i, layer) in layers.indexed)
              {'ind': i + 1, 'ip': 0, 'op': 30, ...layer},
          ],
        }),
      ),
    );

Future<Uint8List> _render(
  List<Map<String, Object>> layers,
  Size size,
  BoxFit fit,
) => _draw(_drawable(layers), size, fit);

Future<Uint8List> _draw(LottieDrawable drawable, Size size, BoxFit fit) async {
  var recorder = PictureRecorder();
  drawable.draw(Canvas(recorder), Offset.zero & size, fit: fit);
  var picture = recorder.endRecording();
  var image = await picture.toImage(size.width.toInt(), size.height.toInt());
  var pixels = (await image.toByteData())!;
  image.dispose();
  picture.dispose();
  return pixels.buffer.asUint8List();
}

void _expectSamePixels(Uint8List actual, Uint8List expected, Size size) {
  var width = size.width.toInt();
  for (var i = 0; i < expected.length; i++) {
    // The offscreen buffers can round a channel differently.
    if ((actual[i] - expected[i]).abs() > 2) {
      var pixel = i ~/ 4;
      fail(
        'Pixel (${pixel % width}, ${pixel ~/ width}) at $size: '
        '${actual.sublist(pixel * 4, pixel * 4 + 4)} instead of '
        '${expected.sublist(pixel * 4, pixel * 4 + 4)}',
      );
    }
  }
}
