import 'dart:convert';
import 'dart:ui';

import 'package:flutter_test/flutter_test.dart';
import 'package:lottie/lottie.dart';

void main() {
  group('The opacity of a solid layer is applied once', () {
    for (var (name, layers, alpha) in [
      ('alone', [_solid(opacity: 50)], 0.5),
      (
        'when it is animated',
        [
          _solid(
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
      (
        'with a mask',
        [
          _solid(
            opacity: 50,
            extra: {
              'hasMask': true,
              'masksProperties': [_mask],
            },
          ),
        ],
        0.5,
      ),
      (
        'with a matte',
        [
          _solid(opacity: 100, extra: {'td': 1}),
          _solid(opacity: 50, extra: {'tt': 1}),
        ],
        0.5,
      ),
      (
        'as a matte',
        [
          _solid(opacity: 50, extra: {'td': 1}),
          _solid(opacity: 100, extra: {'tt': 1}),
        ],
        0.5,
      ),
      (
        'as an inverted matte',
        [
          _solid(opacity: 20, extra: {'td': 1}),
          _solid(opacity: 100, extra: {'tt': 2}),
        ],
        0.8,
      ),
      (
        'with an effect',
        [
          _solid(
            opacity: 50,
            extra: {
              'ef': [_blur],
            },
          ),
        ],
        0.5,
      ),
      (
        'with an effect and a mask',
        [
          _solid(
            opacity: 50,
            extra: {
              'ef': [_blur],
              'hasMask': true,
              'masksProperties': [_mask],
            },
          ),
        ],
        0.5,
      ),
      (
        'with a blend mode',
        [
          _solid(opacity: 50, extra: {'bm': 1}),
        ],
        0.5,
      ),
    ]) {
      test(name, () async {
        expect(await _alpha(layers), closeTo(alpha, 0.01));
      });

      test('$name, in a pre-composition', () async {
        expect(
          await _alpha([_precomp(opacity: 100)], precomp: layers),
          closeTo(alpha, 0.01),
        );
      });
    }

    test('in a translucent pre-composition', () async {
      expect(
        await _alpha([_precomp(opacity: 50)], precomp: [_solid(opacity: 50)]),
        closeTo(0.25, 0.01),
      );
    });

    test('with a translucent color', () async {
      expect(
        await _alpha([
          _solid(opacity: 50, extra: {'sc': '#80ff0000'}),
        ]),
        closeTo(0.25, 0.01),
      );
    });

    test('with a delegate', () async {
      expect(
        await _alpha(
          [_solid(opacity: 100)],
          delegates: [
            ValueDelegate.transformOpacity(['Solid'], value: 50),
          ],
        ),
        closeTo(0.5, 0.01),
      );
    });
  });
}

typedef _Json = Map<String, Object?>;

const _mask = {
  'mode': 'a',
  'o': {'k': 100},
  'pt': {
    'k': {
      'c': true,
      'v': [
        [0, 0],
        [100, 0],
        [100, 100],
        [0, 100],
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
    },
  },
};

const _blur = {
  'ty': 29,
  'nm': 'Gaussian Blur',
  'ef': [
    {
      'ty': 0,
      'nm': 'Blurriness',
      'v': {'k': 5},
    },
  ],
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

_Json _solid({required Object opacity, _Json extra = const {}}) => {
  ..._layer(1, 'Solid', opacity),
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

/// The alpha in the middle of the animation, half way through it.
Future<double> _alpha(
  List<_Json> layers, {
  List<_Json> precomp = const [],
  List<ValueDelegate>? delegates,
}) async {
  var json = {
    'v': '5.7.4',
    'fr': 60,
    'ip': 0,
    'op': 60,
    'w': 100,
    'h': 100,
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
    ..delegates = LottieDelegates(values: delegates)
    ..setProgress(0.5);

  var recorder = PictureRecorder();
  drawable.draw(Canvas(recorder), const Rect.fromLTWH(0, 0, 100, 100));
  var image = await recorder.endRecording().toImage(100, 100);
  var bytes = (await image.toByteData())!;
  return bytes.getUint8((50 * 100 + 50) * 4 + 3) / 255;
}
