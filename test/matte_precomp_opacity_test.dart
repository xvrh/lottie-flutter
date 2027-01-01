import 'dart:convert';
import 'dart:ui';

import 'package:flutter_test/flutter_test.dart';
import 'package:lottie/lottie.dart';

void main() {
  for (var groupOpacity in [false, true]) {
    group('The opacity of a pre-composition is applied once to a matted layer, '
        'enableApplyingOpacityToLayers: $groupOpacity', () {
      // The matte covers the left half of the layer.
      void check(
        String name,
        List<_Json> Function(int matteType) layers, {
        Object opacity = 50,
        double expected = 0.5,
        double matteOpacity = 1,
        int? outerOpacity,
        List<ValueDelegate>? delegates,
      }) {
        for (var (matteType, left, right) in [
          (1, expected * matteOpacity, 0.0),
          (2, expected * (1 - matteOpacity), expected),
        ]) {
          test(
            '$name, ${matteType == 1 ? 'alpha' : 'inverted'} matte',
            () async {
              var drawable = await _drawable(
                layers(matteType),
                opacity: opacity,
                outerOpacity: outerOpacity,
                delegates: delegates,
                groupOpacity: groupOpacity,
              );
              var alpha = await _alpha(drawable);
              expect(alpha.left, closeTo(left, 0.01));
              expect(alpha.right, closeTo(right, 0.01));
            },
          );
        }
      }

      List<_Json> plain(int matteType) => [_matte(), _content(matteType)];

      for (var opacity in [0, 20, 50, 100]) {
        check('$opacity%', plain, opacity: opacity, expected: opacity / 100);
      }
      check('animated', plain, opacity: _fadeIn);
      check('nested', plain, outerOpacity: 50, expected: 0.25);

      for (var (name, extra) in [
        ('a blur', _blur),
        ('a drop shadow', _dropShadow),
        ('a mask', _mask),
        ('a blend mode', _multiply),
        ('a blur, a mask and a blend mode', {..._blur, ..._mask, ..._multiply}),
      ]) {
        check('with $name', (type) => [_matte(), _content(type, extra: extra)]);
        check(
          'the matte has $name',
          (type) => [_matte(extra: extra), _content(type)],
        );
      }

      check(
        'translucent layer',
        (type) => [_matte(), _content(type, opacity: 50)],
        expected: 0.25,
      );
      check(
        'translucent matte',
        (type) => [_matte(opacity: 40), _content(type)],
        matteOpacity: 0.4,
      );
      check(
        'the matte is a translucent pre-composition',
        (type) => [
          _precomp('solid', opacity: 40, extra: {'td': 1}),
          _content(type),
        ],
        matteOpacity: 0.4,
      );
      check(
        'the layer is a pre-composition',
        (type) => [
          _matte(),
          _precomp('full', extra: {'tt': type}),
        ],
      );
      check(
        'with another layer',
        (type) => [..._besides, _matte(), _content(type)],
      );

      for (var opacity in [0, 50, 100]) {
        check(
          'set to $opacity% by a delegate',
          plain,
          opacity: 70,
          expected: opacity / 100,
          delegates: [
            ValueDelegate.transformOpacity(['Precomp'], value: opacity),
          ],
        );
      }
    });
  }

  test(
    'a matted layer needs no offscreen buffer when it is invisible',
    () async {
      Future<int> buffers(Object opacity) async {
        var drawable = await _drawable([
          _matte(),
          _content(1),
        ], opacity: opacity);
        var canvas = TestRecordingCanvas();
        drawable.draw(canvas, const Rect.fromLTWH(0, 0, 100, 100));
        return canvas.invocations
            .where((i) => i.invocation.memberName == #saveLayer)
            .length;
      }

      expect(await buffers(50), 2);
      expect(await buffers(0), 0);
    },
  );

  test(
    'a color filter can show a matted layer that is itself invisible',
    () async {
      var drawable = await _drawable(
        [
          _matte(),
          _shape(opacity: 0, extra: {'tt': 1}),
        ],
        opacity: 100,
        delegates: [
          ValueDelegate.colorFilter([
            'Precomp',
            'Shape',
            '**',
          ], value: const ColorFilter.mode(Color(0xff00ff00), BlendMode.src)),
        ],
      );
      var alpha = await _alpha(drawable);
      expect(alpha.left, 1);
      expect(alpha.right, 0);
    },
  );
}

typedef _Json = Map<String, Object?>;

const _fadeIn = [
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
];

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

const _dropShadow = {
  'ef': [
    {
      'ty': 25,
      'nm': 'Drop Shadow',
      'ef': [
        {
          'ty': 2,
          'nm': 'Shadow Color',
          'v': {
            'k': [0, 0, 0, 1],
          },
        },
        {
          'ty': 0,
          'nm': 'Opacity',
          'v': {'k': 255},
        },
        {
          'ty': 0,
          'nm': 'Direction',
          'v': {'k': 180},
        },
        {
          'ty': 0,
          'nm': 'Distance',
          'v': {'k': 5},
        },
        {
          'ty': 0,
          'nm': 'Softness',
          'v': {'k': 0},
        },
      ],
    },
  ],
};

const _mask = {
  'hasMask': true,
  'masksProperties': [
    {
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
    },
  ],
};

const _multiply = {'bm': 1};

_Json _layer(int type, String name, Object opacity, _Json extra) => {
  'ty': type,
  'nm': name,
  'ip': 0,
  'op': 60,
  'st': 0,
  'ks': {
    'o': {'k': opacity},
  },
  ...extra,
};

_Json _solid(
  int width, {
  int height = 100,
  Object opacity = 100,
  _Json extra = const {},
}) => _layer(1, 'Solid', opacity, {
  'sw': width,
  'sh': height,
  'sc': '#ff0000',
  ...extra,
});

_Json _matte({Object opacity = 100, _Json extra = const {}}) =>
    _solid(50, opacity: opacity, extra: {'td': 1, ...extra});

_Json _content(int matteType, {Object opacity = 100, _Json extra = const {}}) =>
    _solid(100, opacity: opacity, extra: {'tt': matteType, ...extra});

_Json _shape({required Object opacity, _Json extra = const {}}) =>
    _layer(4, 'Shape', opacity, {
      'shapes': [
        {
          'ty': 'rc',
          'nm': 'Rectangle',
          'p': {
            'k': [50, 50],
          },
          's': {
            'k': [100, 100],
          },
          'r': {'k': 0},
        },
        {
          'ty': 'fl',
          'nm': 'Fill',
          'c': {
            'k': [1, 0, 0, 1],
          },
          'o': {'k': 100},
        },
      ],
      ...extra,
    });

/// A layer that is not where the alpha is read.
final _besides = [_solid(100, height: 10)];

_Json _precomp(
  String id, {
  String name = 'Layer',
  Object opacity = 100,
  _Json extra = const {},
}) => _layer(0, name, opacity, {'refId': id, 'w': 100, 'h': 100, ...extra});

/// The [layers] in a pre-composition, half way through the animation.
Future<LottieDrawable> _drawable(
  List<_Json> layers, {
  required Object opacity,
  int? outerOpacity,
  List<ValueDelegate>? delegates,
  bool groupOpacity = false,
}) async {
  var precomp = _precomp('layers', name: 'Precomp', opacity: opacity);
  var json = {
    'v': '5.7.4',
    'fr': 60,
    'ip': 0,
    'op': 60,
    'w': 100,
    'h': 100,
    'assets': [
      {'id': 'layers', 'layers': layers},
      {
        'id': 'solid',
        'layers': [_solid(50)],
      },
      {
        'id': 'full',
        'layers': [_solid(100)],
      },
      {
        'id': 'outer',
        'layers': [precomp],
      },
    ],
    'layers': [
      if (outerOpacity == null)
        precomp
      else
        _precomp('outer', opacity: outerOpacity),
    ],
  };
  var composition = await LottieComposition.fromBytes(
    utf8.encode(jsonEncode(json)),
  );
  expect(composition.warnings, isEmpty);
  return LottieDrawable(composition)
    ..isApplyingOpacityToLayersEnabled = groupOpacity
    ..delegates = LottieDelegates(values: delegates)
    ..setProgress(0.5);
}

/// The alpha in the middle of the left and right halves.
Future<({double left, double right})> _alpha(LottieDrawable drawable) async {
  var recorder = PictureRecorder();
  drawable.draw(Canvas(recorder), const Rect.fromLTWH(0, 0, 100, 100));
  var image = await recorder.endRecording().toImage(100, 100);
  var bytes = (await image.toByteData())!;
  double alphaAt(int x) => bytes.getUint8((50 * 100 + x) * 4 + 3) / 255;
  return (left: alphaAt(25), right: alphaAt(75));
}
