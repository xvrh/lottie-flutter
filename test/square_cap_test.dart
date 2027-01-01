import 'dart:convert';
import 'dart:math';
import 'dart:typed_data';
import 'dart:ui';

import 'package:flutter_test/flutter_test.dart';
import 'package:lottie/lottie.dart';

const _size = 200;
const _width = 40;

typedef _Json = Map<String, Object?>;

void main() {
  for (var (kind, stroke) in [
    ('stroke', _stroke),
    ('gradient stroke', _gradientStroke),
  ]) {
    group('A $kind with square caps', () {
      test('goes past both ends of its line by half its width', () async {
        expect(
          await _drawnArea([_horizontal, stroke(cap: 3)]),
          const Rect.fromLTRB(40, 80, 160, 120),
        );
      });

      test('keeps its corners when the line is slanted', () async {
        var reach = _width / 2 * sqrt2;
        _expectArea(
          await _drawnArea([_diagonal, stroke(cap: 3)]),
          const Rect.fromLTRB(60, 60, 140, 140).inflate(reach),
        );
      });

      test('is scaled with its line', () async {
        _expectArea(
          await _drawnArea(
            [_horizontal, stroke(cap: 3)],
            transform: {
              'a': _value([100, 100]),
              'p': _value([100, 100]),
              's': _value([150, 50]),
            },
          ),
          const Rect.fromLTRB(10, 90, 190, 110),
        );
      });

      test('has caps on each of its dashes', () async {
        var pixels = await _draw([
          _path([
            [20, 100],
            [170, 100],
          ]),
          stroke(cap: 3, width: 20, dashes: [30, 50]),
        ]);
        expect(_drawnColumns(pixels), [(10, 60), (90, 140)]);
      });

      test('has caps where a trim path cuts its line', () async {
        expect(
          await _drawnArea([
            _path([
              [20, 100],
              [180, 100],
            ]),
            _trim(25, 75),
            stroke(cap: 3),
          ]),
          const Rect.fromLTRB(40, 80, 160, 120),
        );
      });

      test('has caps where an individual trim path cuts its lines', () async {
        // The two lines are trimmed as if they were a single one.
        expect(
          await _drawnArea([
            _path([
              [40, 50],
              [160, 50],
            ]),
            _path([
              [40, 150],
              [160, 150],
            ]),
            _trim(25, 75, individually: true),
            stroke(cap: 3),
          ]),
          const Rect.fromLTRB(20, 30, 180, 170),
        );
      });

      test('is a square when its line has no length', () async {
        expect(
          await _drawnArea([
            _path([
              [100, 100],
              [100, 100],
            ]),
            stroke(cap: 3),
          ]),
          const Rect.fromLTRB(80, 80, 120, 120),
        );
      });

      test('has no cap on a closed path', () async {
        var square = _path([
          [60, 60],
          [140, 60],
          [140, 140],
          [60, 140],
        ], closed: true);
        expect(
          await _draw([square, stroke(cap: 3)]),
          await _draw([square, stroke(cap: 1)]),
        );
      });

      for (var (name, scene) in _offscreenScenes) {
        test('is not cut off $name', () async {
          var shapes = [_diagonal, stroke(cap: 3)];
          var actual = await _render(scene(shapes));
          var expected = await _render(scene([...shapes, _invisible]));
          expect(_areaOf(expected), isNot(Rect.zero));
          _expectSamePixels(actual, expected);
        });
      }
    });

    group('A $kind', () {
      for (var cap in [null, 1]) {
        test('ends with its line when its cap is $cap', () async {
          expect(
            await _drawnArea([_horizontal, stroke(cap: cap)]),
            const Rect.fromLTRB(60, 80, 140, 120),
          );
        });
      }

      test('keeps its round caps', () async {
        var pixels = await _draw([_horizontal, stroke(cap: 2)]);
        expect(_areaOf(pixels), const Rect.fromLTRB(40, 80, 160, 120));
        expect(_alphaAt(pixels, 42, 82), 0);
      });
    });
  }
}

final _offscreenScenes = <(String, _Json Function(List<_Json>))>[
  (
    'in a layer with a mask',
    (shapes) => _composition([
      _layer(
        [_group(shapes)],
        {
          'hasMask': true,
          'masksProperties': [
            {
              'inv': false,
              'mode': 'a',
              'o': _value(100),
              'pt': _value(_wholeCanvas),
            },
          ],
        },
      ),
    ]),
  ),
  (
    'in a layer with a track matte',
    (shapes) => _composition([
      _layer(
        [
          _group([
            {'ty': 'sh', 'ks': _value(_wholeCanvas)},
            _fill(100),
          ]),
        ],
        {'td': 1},
      ),
      _layer([_group(shapes)], {'tt': 1}),
    ]),
  ),
  (
    'in a layer with a blend mode',
    (shapes) => _composition([
      _layer([_group(shapes)], {'bm': 1}),
    ]),
  ),
  (
    'in a layer with a blur',
    (shapes) => _composition([
      _layer(
        [_group(shapes)],
        {
          'ef': [
            {
              'ty': 29,
              'nm': 'Gaussian Blur',
              'en': 1,
              'ef': [
                {'ty': 0, 'nm': 'Blurriness', 'v': _value(4)},
                {'ty': 7, 'nm': 'Blur Dimensions', 'v': _value(1)},
              ],
            },
          ],
        },
      ),
    ]),
  ),
  (
    'in a layer with a drop shadow',
    (shapes) => _composition([
      _layer(
        [_group(shapes)],
        {
          'ef': [
            {
              'ty': 25,
              'nm': 'Drop Shadow',
              'en': 1,
              'ef': [
                {
                  'ty': 2,
                  'nm': 'Shadow Color',
                  'v': _value([0, 0, 0]),
                },
                {'ty': 0, 'nm': 'Opacity', 'v': _value(255)},
                {'ty': 1, 'nm': 'Direction', 'v': _value(135)},
                {'ty': 0, 'nm': 'Distance', 'v': _value(10)},
                {'ty': 0, 'nm': 'Softness', 'v': _value(0)},
              ],
            },
          ],
        },
      ),
    ]),
  ),
  (
    'in a translucent group',
    (shapes) => _composition([
      _layer([
        _group(
          [
            ...shapes,
            _group([_diagonal, _stroke(cap: 1, width: 4)]),
          ],
          {'o': _value(50)},
        ),
      ]),
    ]),
  ),
];

/// A transparent shape that is larger than the canvas, so that the buffer its
/// layer is drawn in can't cut anything off.
final _invisible = _group([
  {'ty': 'sh', 'ks': _value(_wholeCanvas)},
  _fill(0),
]);

Future<Rect> _drawnArea(
  List<_Json> shapes, {
  _Json transform = const {},
}) async => _areaOf(await _draw(shapes, transform: transform));

Future<Uint8List> _draw(List<_Json> shapes, {_Json transform = const {}}) =>
    _render(
      _composition([
        _layer([_group(shapes, transform)]),
      ]),
    );

Future<Uint8List> _render(_Json json) async {
  var drawable = LottieDrawable(
    LottieComposition.parseJsonBytes(utf8.encode(jsonEncode(json))),
  )..isApplyingOpacityToLayersEnabled = true;
  var recorder = PictureRecorder();
  drawable.draw(Canvas(recorder), Rect.fromLTWH(0, 0, _size + .0, _size + .0));
  var image = await recorder.endRecording().toImage(_size, _size);
  return (await image.toByteData())!.buffer.asUint8List();
}

int _alphaAt(Uint8List pixels, int x, int y) => pixels[(y * _size + x) * 4 + 3];

Rect _areaOf(Uint8List pixels) {
  Rect? area;
  for (var y = 0; y < _size; y++) {
    for (var x = 0; x < _size; x++) {
      if (_alphaAt(pixels, x, y) >= 128) {
        var pixel = Rect.fromLTWH(x + .0, y + .0, 1, 1);
        area = area?.expandToInclude(pixel) ?? pixel;
      }
    }
  }
  return area ?? Rect.zero;
}

/// The start and the end of each part drawn on the row in the middle.
List<(int, int)> _drawnColumns(Uint8List pixels) {
  var parts = <(int, int)>[];
  int? start;
  for (var x = 0; x <= _size; x++) {
    var drawn = x < _size && _alphaAt(pixels, x, _size ~/ 2) >= 128;
    if (drawn) {
      start ??= x;
    } else if (start != null) {
      parts.add((start, x));
      start = null;
    }
  }
  return parts;
}

void _expectArea(Rect actual, Rect expected) {
  expect(actual.left, closeTo(expected.left, 1));
  expect(actual.top, closeTo(expected.top, 1));
  expect(actual.right, closeTo(expected.right, 1));
  expect(actual.bottom, closeTo(expected.bottom, 1));
}

void _expectSamePixels(Uint8List actual, Uint8List expected) {
  var differences = 0;
  for (var i = 0; i < expected.length; i++) {
    // The size of a buffer slightly changes the antialiasing of slanted edges.
    if ((actual[i] - expected[i]).abs() > 8) {
      differences++;
    }
  }
  expect(differences, 0);
}

_Json _value(Object value) => {'a': 0, 'k': value};

final _horizontal = _path([
  [60, 100],
  [140, 100],
]);

final _diagonal = _path([
  [60, 60],
  [140, 140],
]);

final _wholeCanvas = _bezier([
  [-_size, -_size],
  [2 * _size, -_size],
  [2 * _size, 2 * _size],
  [-_size, 2 * _size],
], closed: true);

_Json _composition(List<_Json> layers) => {
  'v': '5.7.4',
  'fr': 60,
  'ip': 0,
  'op': 60,
  'w': _size,
  'h': _size,
  'layers': [
    for (var (i, layer) in layers.indexed) {...layer, 'ind': i + 1},
  ],
};

_Json _layer(List<_Json> shapes, [_Json properties = const {}]) => {
  'ty': 4,
  'nm': 'Layer',
  'ip': 0,
  'op': 60,
  'ks': <String, Object>{},
  'shapes': shapes,
  ...properties,
};

_Json _group(List<_Json> items, [_Json transform = const {}]) => {
  'ty': 'gr',
  'nm': 'Group',
  'it': [
    ...items,
    {'ty': 'tr', ...transform},
  ],
};

_Json _path(List<List<num>> points, {bool closed = false}) => {
  'ty': 'sh',
  'ks': _value(_bezier(points, closed: closed)),
};

_Json _bezier(List<List<num>> points, {required bool closed}) => {
  'c': closed,
  'v': points,
  'i': [
    for (var _ in points) [0, 0],
  ],
  'o': [
    for (var _ in points) [0, 0],
  ],
};

_Json _trim(num start, num end, {bool individually = false}) => {
  'ty': 'tm',
  's': _value(start),
  'e': _value(end),
  'o': _value(0),
  'm': individually ? 2 : 1,
};

_Json _fill(num opacity) => {
  'ty': 'fl',
  'c': _value([0, 0, 1, 1]),
  'o': _value(opacity),
};

_Json _stroke({
  required int? cap,
  num width = _width,
  List<num> dashes = const [],
}) => {
  'ty': 'st',
  'c': _value([1, 0, 0, 1]),
  ..._line(cap, width, dashes),
};

_Json _gradientStroke({
  required int? cap,
  num width = _width,
  List<num> dashes = const [],
}) => {
  'ty': 'gs',
  't': 1,
  's': _value([0, 0]),
  'e': _value([_size, 0]),
  'g': {
    'p': 2,
    'k': _value([0, 1, 0, 0, 1, 0, 0, 1]),
  },
  ..._line(cap, width, dashes),
};

// With a round join, the bounds of the stroke have no room for a miter.
_Json _line(int? cap, num width, List<num> dashes) => {
  'o': _value(100),
  'w': _value(width),
  'lc': ?cap,
  'lj': 2,
  if (dashes.isNotEmpty)
    'd': [
      for (var (i, length) in dashes.indexed)
        {'n': i.isEven ? 'd' : 'g', 'v': _value(length)},
      {'n': 'o', 'v': _value(0)},
    ],
};
