import 'dart:convert';
import 'dart:ui' as ui;

import 'package:flutter/painting.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lottie/lottie.dart';

void main() {
  for (var (kind, glyphs, delegates) in [
    ('text drawn with a font', false, null),
    ('text drawn with glyphs', true, null),
    (
      'text drawn as a paragraph',
      true,
      const LottieDelegates(textDirection: TextDirection.ltr),
    ),
    (
      'text drawn as a paragraph with styled ranges',
      true,
      LottieDelegates(
        textStyleForRange: (text, start, end) =>
            const TextStyle(color: Color(0xff0000ff)),
      ),
    ),
  ]) {
    Future<double> alpha(
      List<_Json> layers, {
      List<_Json> precomp = const [],
      Offset at = const Offset(50, 50),
    }) => _alpha(
      layers,
      precomp: precomp,
      glyphs: glyphs,
      delegates: delegates,
      at: at,
    );

    group('The opacity of a $kind is applied once', () {
      for (var (name, layers, expected) in [
        ('alone', [_text(opacity: 50)], 0.5),
        (
          'when it is animated',
          [
            _text(
              opacity: [
                {
                  't': 0,
                  's': [0],
                  'o': {'x': 0, 'y': 0},
                  'i': {'x': 1, 'y': 1},
                },
                {
                  't': 60,
                  's': [100],
                },
              ],
            ),
          ],
          0.5,
        ),
        ('with a mask', [_text(opacity: 50, extra: _mask)], 0.5),
        (
          'with a matte',
          [
            _solid(extra: {'td': 1}),
            _text(opacity: 50, extra: {'tt': 1}),
          ],
          0.5,
        ),
        (
          'as a matte',
          [
            _text(opacity: 50, extra: {'td': 1}),
            _solid(extra: {'tt': 1}),
          ],
          0.5,
        ),
        (
          'as an inverted matte',
          [
            _text(opacity: 20, extra: {'td': 1}),
            _solid(extra: {'tt': 2}),
          ],
          0.8,
        ),
        ('with an effect', [_text(opacity: 50, extra: _blur)], 0.5),
        (
          'with an effect and a mask',
          [
            _text(opacity: 50, extra: {..._blur, ..._mask}),
          ],
          0.5,
        ),
        (
          'with a blend mode',
          [
            _text(opacity: 50, extra: {'bm': 1}),
          ],
          0.5,
        ),
      ]) {
        test(name, () async {
          expect(await alpha(layers), closeTo(expected, 0.01));
        });

        test('$name, in a pre-composition', () async {
          expect(
            await alpha([_precomp(opacity: 100)], precomp: layers),
            closeTo(expected, 0.01),
          );
        });
      }

      test('in a translucent pre-composition', () async {
        expect(
          await alpha([_precomp(opacity: 50)], precomp: [_text(opacity: 50)]),
          closeTo(0.25, 0.01),
        );
      });

      test('with a stroke', () async {
        var layers = [
          _text(
            opacity: 50,
            size: 50,
            position: [25, 75],
            document: {
              'sc': [0, 1, 0],
              'sw': 20,
            },
          ),
        ];
        // Beside the character, where only its stroke is drawn.
        expect(
          await alpha(layers, at: const Offset(20, 60)),
          closeTo(0.5, 0.01),
        );
      });

      test('with the opacity of a text range', () async {
        var layers = [
          _text(
            text: 'HH',
            size: 50,
            position: [0, 75],
            opacity: 50,
            animators: [_secondCharacterAt40],
          ),
        ];
        expect(
          await alpha(layers, at: const Offset(25, 50)),
          closeTo(0.5, 0.01),
        );
        expect(
          await alpha(layers, at: const Offset(75, 50)),
          closeTo(0.2, 0.01),
        );
      });
    });
  }

  test('The opacity of a delegate is applied once to a text layer', () async {
    expect(
      await _alpha(
        [_text(opacity: 100)],
        delegates: LottieDelegates(
          values: [
            ValueDelegate.transformOpacity(['Text'], value: 50),
          ],
        ),
      ),
      closeTo(0.5, 0.01),
    );
  });
}

typedef _Json = Map<String, Object?>;

/// Covers the composition when its layer is at (0, 100), like the text.
const _square = {
  'c': true,
  'v': [
    [0, -100],
    [100, -100],
    [100, 0],
    [0, 0],
  ],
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
};

const _mask = {
  'hasMask': true,
  'masksProperties': [
    {
      'mode': 'a',
      'o': {'k': 100},
      'pt': {'k': _square},
    },
  ],
};

const _blur = {
  'ef': [
    {
      'ty': 29,
      'nm': 'Gaussian Blur',
      'ef': [
        {
          'ty': 0,
          'nm': 'Blurriness',
          'v': {'k': 5},
        },
      ],
    },
  ],
};

const _secondCharacterAt40 = {
  's': {
    's': {'k': 1},
    'e': {'k': 2},
    'r': 2,
  },
  'a': {
    'o': {'k': 40},
  },
};

/// Like the characters of the test font: a square as large as the text size.
const _glyph = {
  'ch': 'H',
  'size': 100,
  'style': 'Regular',
  'w': 100,
  'fFamily': 'Test',
  'data': {
    'shapes': [
      {
        'ty': 'gr',
        'nm': 'H',
        'it': [
          {
            'ty': 'sh',
            'nm': 'H',
            'ks': {'k': _square},
          },
        ],
      },
    ],
  },
};

_Json _layer(int type, String name, Object opacity) => {
  'ty': type,
  'nm': name,
  'ip': 0,
  'op': 60,
  'st': 0,
  'ks': {
    'o': {'k': opacity},
  },
};

_Json _text({
  required Object opacity,
  String text = 'H',
  int size = 100,
  List<int> position = const [0, 100],
  _Json document = const {},
  List<_Json> animators = const [],
  _Json extra = const {},
}) => {
  ..._layer(5, 'Text', opacity),
  'ks': {
    'o': {'k': opacity},
    'p': {'k': position},
  },
  't': {
    'd': {
      'k': [
        {
          't': 0,
          's': {
            's': size,
            'f': 'Test',
            't': text,
            'j': 0,
            'tr': 0,
            'lh': size,
            'ls': 0,
            'fc': [1, 0, 0],
            ...document,
          },
        },
      ],
    },
    'a': animators,
  },
  ...extra,
};

_Json _solid({_Json extra = const {}}) => {
  ..._layer(1, 'Solid', 100),
  'sw': 100,
  'sh': 100,
  'sc': '#ff0000',
  ...extra,
};

_Json _precomp({required int opacity}) => {
  ..._layer(0, 'Precomp', opacity),
  'refId': 'precomp',
  'w': 100,
  'h': 100,
};

/// The alpha of the animation at a point, half way through it.
Future<double> _alpha(
  List<_Json> layers, {
  List<_Json> precomp = const [],
  bool glyphs = false,
  LottieDelegates? delegates,
  Offset at = const Offset(50, 50),
}) async {
  var json = {
    'v': '5.7.4',
    'fr': 60,
    'ip': 0,
    'op': 60,
    'w': 100,
    'h': 100,
    'fonts': {
      'list': [
        {'fName': 'Test', 'fFamily': 'Test', 'fStyle': 'Regular', 'ascent': 75},
      ],
    },
    'chars': [if (glyphs) _glyph],
    'assets': [
      {'id': 'precomp', 'layers': precomp},
    ],
    'layers': layers,
  };
  var composition = await LottieComposition.fromBytes(
    utf8.encode(jsonEncode(json)),
  );
  expect(composition.warnings, isEmpty);
  var drawable = LottieDrawable(composition)
    ..delegates = delegates
    ..setProgress(0.5);

  var recorder = ui.PictureRecorder();
  drawable.draw(Canvas(recorder), const Rect.fromLTWH(0, 0, 100, 100));
  var image = await recorder.endRecording().toImage(100, 100);
  var bytes = (await image.toByteData())!;
  return bytes.getUint8((at.dy.toInt() * 100 + at.dx.toInt()) * 4 + 3) / 255;
}
