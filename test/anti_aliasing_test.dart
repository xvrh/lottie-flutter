import 'dart:convert';
import 'dart:typed_data';
import 'dart:ui';

import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lottie/lottie.dart';
import 'package:lottie/src/lottie_drawable.dart' show RenderCacheContext;

void main() {
  group('The edges are not smoothed without anti-aliasing:', () {
    for (var (name, layer) in [
      ('fill', _shape(_fill)),
      ('linear gradient fill', _shape(_gradient('gf', type: 1))),
      ('radial gradient fill', _shape(_gradient('gf', type: 2))),
      (
        'fill with a shadow',
        {
          ..._shape(_fill),
          'ef': [_shadow],
        },
      ),
      ('stroke', _shape(_stroke)),
      ('gradient stroke', _shape({..._stroke, ..._gradient('gs', type: 1)})),
      (
        'dashed stroke',
        _shape({
          ..._stroke,
          'lc': 2,
          'd': [
            {'n': 'd', 'v': _value(12)},
            {'n': 'g', 'v': _value(14)},
          ],
        }),
      ),
      ('individually trimmed stroke', _shape(_stroke, trim: _trim)),
      ('solid', _solid(60, transform: _rotated)),
      ('image', {..._layer(2, transform: _rotated), 'refId': 'image'}),
      for (var (name, modes) in [
        ('add', 'a'),
        ('subtract', 's'),
        ('add and add', 'aa'),
        ('add and subtract', 'as'),
        ('add and intersect', 'ai'),
      ])
        for (var inverted in [false, true])
          (
            'mask $name${inverted ? ' inverted' : ''}',
            _solid(
              100,
              masks: [
                for (var (i, mode) in modes.split('').indexed)
                  _mask(
                    mode,
                    _triangles[i],
                    inverted: inverted && i == modes.length - 1,
                  ),
              ],
            ),
          ),
      (
        'translucent mask',
        _solid(100, masks: [_mask('a', _triangles.first, opacity: 50)]),
      ),
    ]) {
      test(name, () async {
        await _expectHardEdges(await _drawable(layer));
      });
    }

    for (var (name, strokeWidth) in [('fill', null), ('fill and stroke', 6)]) {
      test('glyph text, $name', () async {
        await _expectHardEdges(
          await _drawable(_text(strokeWidth: strokeWidth), glyphs: true),
        );
      });
    }

    for (var (name, cache) in [
      ('drawingCommands', RenderCache.drawingCommands),
      ('raster', RenderCache.raster),
    ]) {
      test('fill with RenderCache.$name', () async {
        var user = Object();
        addTearDown(() => cache.release(user));
        await _expectHardEdges(
          await _drawable(_shape(_fill)),
          renderCache: RenderCacheContext(
            cache: cache.acquire(user),
            renderBox: _RenderBox(),
            devicePixelRatio: 1,
          ),
        );
      });
    }
  });

  group('The text drawn with a font stays smooth:', () {
    for (var (name, strokeWidth, direction) in [
      ('fill', null, null),
      ('fill and stroke', 6, null),
      ('paragraph', null, TextDirection.ltr),
    ]) {
      test(name, () async {
        var drawable = await _drawable(_text(strokeWidth: strokeWidth));
        drawable.delegates = LottieDelegates(textDirection: direction);

        var smooth = await _draw(drawable, antiAliasing: true);
        expect(_alphas(smooth).length, greaterThan(1));
        expect(await _draw(drawable, antiAliasing: false), smooth);
      });
    }
  });
}

typedef _Json = Map<String, Object?>;

_Json _value(Object value) => {'k': value};

final _rotated = {
  'r': _value(20),
  'p': _value([50, 50]),
  'a': _value([30, 30]),
};

final _fill = {
  'ty': 'fl',
  'c': _value([1, 0, 0, 1]),
  'o': _value(100),
};

final _stroke = {
  'ty': 'st',
  'c': _value([1, 0, 0, 1]),
  'o': _value(100),
  'w': _value(8),
  'lc': 1,
  'lj': 1,
  'ml': 4,
};

final _trim = {
  'ty': 'tm',
  'm': 2,
  's': _value(10),
  'e': _value(70),
  'o': _value(0),
};

_Json _gradient(String shape, {required int type}) => {
  'ty': shape,
  'o': _value(100),
  'r': 1,
  't': type,
  's': _value([15, 50]),
  'e': _value([85, 50]),
  'g': {
    'p': 2,
    'k': _value([0, 1, 0, 0, 1, 0, 0, 1]),
  },
};

final _shadow = {
  'ty': 25,
  'nm': 'Drop Shadow',
  'ef': [
    for (var (name, value) in [
      ('Shadow Color', [0, 0, 1, 1]),
      ('Opacity', 255),
      ('Direction', 135),
      ('Distance', 12),
      ('Softness', 0),
    ])
      {'ty': 0, 'nm': name, 'v': _value(value)},
  ],
};

_Json _triangle(List<List<int>> vertices) => {
  'c': true,
  'v': vertices,
  'i': List.filled(3, [0, 0]),
  'o': List.filled(3, [0, 0]),
};

final _triangles = [
  _triangle([
    [50, 12],
    [88, 80],
    [14, 71],
  ]),
  _triangle([
    [20, 20],
    [90, 33],
    [37, 91],
  ]),
];

_Json _mask(
  String mode,
  _Json path, {
  bool inverted = false,
  int opacity = 100,
}) => {'mode': mode, 'inv': inverted, 'o': _value(opacity), 'pt': _value(path)};

_Json _layer(int type, {_Json transform = const {}}) => {
  'ty': type,
  'ip': 0,
  'op': 60,
  'st': 0,
  'ks': transform,
};

_Json _shape(_Json paint, {_Json? trim}) => {
  ..._layer(4),
  'shapes': [
    {
      'ty': 'el',
      'p': _value([50, 50]),
      's': _value([70, 70]),
    },
    ?trim,
    paint,
  ],
};

_Json _solid(
  int size, {
  _Json transform = const {},
  List<_Json> masks = const [],
}) => {
  ..._layer(1, transform: transform),
  'sw': size,
  'sh': size,
  'sc': '#ff0000',
  'hasMask': masks.isNotEmpty,
  'masksProperties': masks,
};

_Json _text({int? strokeWidth}) => {
  ..._layer(
    5,
    transform: {
      'p': _value([12, 75]),
    },
  ),
  't': {
    'd': _value([
      {
        't': 0,
        's': {
          's': 60,
          'f': 'Roboto',
          't': 'A',
          'j': 0,
          'tr': 0,
          'lh': 60,
          'ls': 0,
          'fc': [1, 0, 0],
          if (strokeWidth != null) ...{
            'sc': [0, 0, 1],
            'sw': strokeWidth,
            'of': true,
          },
        },
      },
    ]),
    'a': <Object>[],
  },
};

final _glyph = {
  'ch': 'A',
  'size': 100,
  'style': 'Regular',
  'w': 100,
  'fFamily': 'Roboto',
  'data': {
    'shapes': [
      {
        'ty': 'gr',
        'it': [
          {
            'ty': 'sh',
            'ks': _value(
              _triangle([
                [30, -90],
                [90, -10],
                [5, -20],
              ]),
            ),
          },
        ],
      },
    ],
  },
};

const _rect = Rect.fromLTWH(0, 0, 100, 100);

class _RenderBox extends RenderConstrainedBox {
  _RenderBox() : super(additionalConstraints: const BoxConstraints());

  @override
  Offset localToGlobal(Offset point, {RenderObject? ancestor}) => point;
}

Future<LottieDrawable> _drawable(_Json layer, {bool glyphs = false}) async {
  var json = {
    'v': '5.7.4',
    'fr': 60,
    'ip': 0,
    'op': 60,
    'w': 100,
    'h': 100,
    'assets': [
      {'id': 'image', 'w': 60, 'h': 60, 'u': '', 'p': 'image.png'},
    ],
    'fonts': {
      'list': [
        {
          'fName': 'Roboto',
          'fFamily': 'Roboto',
          'fStyle': 'Regular',
          'ascent': 75,
        },
      ],
    },
    if (glyphs) 'chars': [_glyph],
    'layers': [layer],
  };
  var composition = await LottieComposition.fromBytes(
    utf8.encode(jsonEncode(json)),
  );

  var recorder = PictureRecorder();
  Canvas(recorder).drawColor(const Color(0xffff0000), BlendMode.src);
  composition.images['image']!.loadedImage = await recorder
      .endRecording()
      .toImage(60, 60);
  return LottieDrawable(composition)..setProgress(0);
}

Future<Uint8List> _draw(
  LottieDrawable drawable, {
  required bool antiAliasing,
  RenderCacheContext? renderCache,
}) async {
  drawable.antiAliasingSuggested = antiAliasing;
  var recorder = PictureRecorder();
  drawable.draw(Canvas(recorder), _rect, renderCache: renderCache);
  var image = await recorder.endRecording().toImage(100, 100);
  return (await image.toByteData())!.buffer.asUint8List();
}

/// The different alphas of the pixels that are drawn.
Set<int> _alphas(Uint8List pixels) => {
  for (var i = 3; i < pixels.length; i += 4)
    if (pixels[i] > 0) pixels[i],
};

Future<void> _expectHardEdges(
  LottieDrawable drawable, {
  RenderCacheContext? renderCache,
}) async {
  Future<Uint8List> draw({required bool antiAliasing}) =>
      _draw(drawable, antiAliasing: antiAliasing, renderCache: renderCache);

  var smooth = await draw(antiAliasing: true);
  expect(_alphas(smooth).length, greaterThan(1));
  expect(_alphas(await draw(antiAliasing: false)), hasLength(1));
  expect(await draw(antiAliasing: true), smooth);
}
