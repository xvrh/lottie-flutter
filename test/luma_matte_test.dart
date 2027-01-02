import 'dart:convert';
import 'dart:ui';

import 'package:flutter_test/flutter_test.dart';
import 'package:lottie/lottie.dart';

const _gray = 0x80 / 0xff;

void main() {
  /// The matte covers the left half of the layer: [luma] is how much of the
  /// layer it shows there, and [opacity] the one of the layer without a matte.
  void check(
    String name,
    List<_Json> Function(int matteType) layers, {
    required double luma,
    double opacity = 1,
    bool groupOpacity = false,
  }) {
    for (var (matteType, left, right) in [
      (3, luma * opacity, 0.0),
      (4, (1 - luma) * opacity, opacity),
    ]) {
      test('$name, ${matteType == 3 ? 'luma' : 'inverted luma'}', () async {
        var alpha = await _alpha(layers(matteType), groupOpacity: groupOpacity);
        expect(alpha.left, closeTo(left, 0.01));
        expect(alpha.right, closeTo(right, 0.01));
      });
    }
  }

  group('The luminance of a matte is the opacity of its layer', () {
    for (var (name, color, luma) in [
      ('white', '#ffffff', 1.0),
      ('gray', '#808080', _gray),
      ('red', '#ff0000', 0.2126),
      ('green', '#00ff00', 0.7152),
      ('blue', '#0000ff', 0.0722),
      ('black', '#000000', 0.0),
    ]) {
      check(name, (type) => [_matte(color), _content(type)], luma: luma);
    }

    check(
      'translucent white',
      (type) => [
        _matte('#ffffff', {'ks': _opacity(40)}),
        _content(type),
      ],
      luma: 0.4,
    );
    check(
      'translucent gray',
      (type) => [
        _matte('#808080', {'ks': _opacity(40)}),
        _content(type),
      ],
      luma: _gray * 0.4,
    );
    check(
      'a translucent pre-composition',
      (type) => [
        _precomp('gray', {'td': 1, 'ks': _opacity(40)}),
        _content(type),
      ],
      luma: _gray * 0.4,
    );
  });

  group('A luma matte with a blend mode has nothing to blend with', () {
    for (var (name, blendMode) in [
      ('multiply', 1),
      ('screen', 2),
      ('difference', 10),
    ]) {
      check(
        name,
        (type) => [
          _matte('#808080', {'bm': blendMode}),
          _content(type),
        ],
        luma: _gray,
      );
    }
  });

  group('A luma matte applies to', () {
    for (var (name, extra, opacity) in [
      ('a translucent layer', {'ks': _opacity(50)}, 0.5),
      ('a layer with a blur', _blur, 1.0),
      ('a layer with a mask', _mask, 1.0),
      ('a layer with a blend mode', {'bm': 1}, 1.0),
    ]) {
      check(
        name,
        (type) => [_matte('#808080'), _content(type, extra)],
        luma: _gray,
        opacity: opacity,
      );
    }
    check(
      'a pre-composition',
      (type) => [
        _matte('#808080'),
        _precomp('full', {'tt': type}),
      ],
      luma: _gray,
    );
    for (var groupOpacity in [false, true]) {
      check(
        'a layer of a translucent pre-composition, '
        'enableApplyingOpacityToLayers: $groupOpacity',
        (type) => [
          _precomp('matted$type', {'ks': _opacity(50)}),
        ],
        luma: _gray,
        opacity: 0.5,
        groupOpacity: groupOpacity,
      );
    }
  });

  group(
    'A luma matte that is not visible hides the layer, unless inverted:',
    () {
      for (var (name, extra) in <(String, _Json)>[
        ('hidden', {'hd': true}),
        ('out of its time range', {'ip': 50}),
        ('transparent', {'ks': _opacity(0)}),
        (
          'next to the layer',
          {
            'ks': {
              'p': {
                'k': [200, 0],
              },
            },
          },
        ),
      ]) {
        check(
          name,
          (type) => [_matte('#ffffff', extra), _content(type)],
          luma: 0,
        );
      }
    },
  );

  for (var matteType in [3, 4]) {
    test('A matte of type $matteType has no warning', () async {
      var composition = await _composition([
        _matte('#808080'),
        _content(matteType),
      ]);
      expect(composition.warnings, isEmpty);
    });
  }
}

typedef _Json = Map<String, Object>;

_Json _opacity(int value) => {
  'o': {'k': value},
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
          'v': {'k': 12},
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

_Json _layer(int type, _Json extra) => {
  'ty': type,
  'nm': 'Layer',
  'ip': 0,
  'op': 60,
  'st': 0,
  'ks': <String, Object>{},
  ...extra,
};

_Json _solid(int width, String color, [_Json extra = const {}]) =>
    _layer(1, {'sw': width, 'sh': 100, 'sc': color, ...extra});

_Json _precomp(String id, _Json extra) =>
    _layer(0, {'refId': id, 'w': 100, 'h': 100, ...extra});

_Json _matte(String color, [_Json extra = const {}]) =>
    _solid(50, color, {'td': 1, ...extra});

_Json _content(int matteType, [_Json extra = const {}]) =>
    _solid(100, '#ff0000', {'tt': matteType, ...extra});

Future<LottieComposition> _composition(List<_Json> layers) {
  var json = {
    'v': '5.7.4',
    'fr': 60,
    'ip': 0,
    'op': 60,
    'w': 100,
    'h': 100,
    'assets': [
      {
        'id': 'gray',
        'layers': [_solid(50, '#808080')],
      },
      {
        'id': 'full',
        'layers': [_solid(100, '#ff0000')],
      },
      for (var matteType in [3, 4])
        {
          'id': 'matted$matteType',
          'layers': [_matte('#808080'), _content(matteType)],
        },
    ],
    'layers': layers,
  };
  return LottieComposition.fromBytes(utf8.encode(jsonEncode(json)));
}

/// The alpha in the middle of the left and right halves, half way through the
/// animation.
Future<({double left, double right})> _alpha(
  List<_Json> layers, {
  required bool groupOpacity,
}) async {
  var drawable = LottieDrawable(await _composition(layers))
    ..isApplyingOpacityToLayersEnabled = groupOpacity
    ..setProgress(0.5);
  var recorder = PictureRecorder();
  drawable.draw(Canvas(recorder), const Rect.fromLTWH(0, 0, 100, 100));
  var image = await recorder.endRecording().toImage(100, 100);
  var bytes = (await image.toByteData())!;

  double alphaAt(int x) {
    var offset = (50 * 100 + x) * 4;
    var [red, green, blue, alpha] = [
      for (var i = 0; i < 4; i++) bytes.getUint8(offset + i),
    ];
    expect(
      (red, green, blue),
      (alpha, 0, 0),
      reason: 'The colors of the matte are not drawn',
    );
    return alpha / 255;
  }

  return (left: alphaAt(25), right: alphaAt(75));
}
