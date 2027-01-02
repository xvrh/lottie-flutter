import 'dart:convert';
import 'dart:typed_data';
import 'dart:ui';

import 'package:flutter_test/flutter_test.dart';
import 'package:lottie/lottie.dart';

const _size = 100;

typedef _Json = Map<String, Object?>;

void main() {
  group('A path shorter than 1 that is trimmed to nothing is not drawn', () {
    for (var individually in [false, true]) {
      var mode = individually ? 'individually' : 'simultaneously';
      for (var length in [0, 0.3, 0.8]) {
        test('$mode, when its length is $length', () async {
          for (var cap in [1, 2, 3]) {
            for (var offset in [0, 90]) {
              for (var value in [0, 50, 100]) {
                var pixels = await _draw([
                  _line(length),
                  _trim(
                    value,
                    value,
                    offset: offset,
                    individually: individually,
                  ),
                  _stroke(cap: cap),
                ]);
                expect(
                  _count(pixels),
                  0,
                  reason: 'cap $cap, trim $value-$value, offset $offset',
                );
              }
            }
          }
        });
      }

      for (var (name, lines) in [
        ('before a long one', [_line(0.8), _line(30, y: 20)]),
        ('after a long one', [_line(30, y: 20), _line(0.8)]),
        ('between long ones', [_line(30, y: 20), _line(0.8), _line(30, y: 80)]),
        ('without length, before a long one', [_line(0), _line(30, y: 20)]),
        (
          'without length, between long ones',
          [_line(30, y: 20), _line(0), _line(30, y: 80)],
        ),
        ('next to another short one', [_line(0.8), _line(0.8, y: 20)]),
      ]) {
        test('$mode, $name', () async {
          for (var value in [0, 50, 100]) {
            var pixels = await _draw([
              ...lines,
              _trim(value, value, individually: individually),
              _stroke(width: 10),
            ]);
            expect(_count(pixels), 0, reason: 'trim $value-$value');
          }
        });
      }

      for (var MapEntry(key: name, value: shape) in _shapes.entries) {
        test('$mode, on $name', () async {
          for (var value in [0, 50]) {
            var pixels = await _draw([
              shape,
              _trim(value, value, individually: individually),
              _stroke(),
            ]);
            expect(_count(pixels), 0, reason: 'trim $value-$value');
          }
        });
      }

      for (var (name, stroke) in [
        ('a dashed stroke', _stroke(dashes: [10, 10])),
        ('a gradient stroke', _gradientStroke()),
      ]) {
        test('$mode, with $name', () async {
          var pixels = await _draw([
            _line(0.8),
            _trim(50, 50, individually: individually),
            stroke,
          ]);
          expect(_count(pixels), 0);
        });
      }

      for (var length in [0, 0.8]) {
        test('$mode, merged, when its length is $length', () async {
          for (var value in [0, 50]) {
            var pixels = await _draw([
              _line(length),
              _line(length, y: 20),
              {'ty': 'mm', 'mm': 1},
              _trim(value, value, individually: individually),
              _stroke(),
            ], mergePaths: true);
            expect(_count(pixels), 0, reason: 'trim $value-$value');
          }
        });
      }
    }

    for (var MapEntry(key: name, value: shape) in _shapes.entries) {
      test('when it is $name with a fill, scaled up', () async {
        expect(_count(await _draw([shape, _fill], scale: 5000)), isPositive);
        for (var value in [0, 50]) {
          var pixels = await _draw([
            shape,
            _trim(value, value),
            _fill,
          ], scale: 5000);
          expect(_count(pixels), 0, reason: 'trim $value-$value');
        }
      });
    }

    for (var (name, trims) in [
      ('first', [_trim(0, 0), _trim(0, 50)]),
      ('last', [_trim(0, 50), _trim(0, 0)]),
    ]) {
      for (var length in [0, 0.8]) {
        test('by the $name of two trim paths, at length $length', () async {
          var pixels = await _draw([_line(length), ...trims, _stroke()]);
          expect(_count(pixels), 0);
        });
      }
    }

    test('only on the frames where the trim path is empty', () async {
      var shapes = [
        _line(0.8),
        _trim(0, 0)
          ..['e'] = {
            'a': 1,
            'k': [
              {
                't': 0,
                's': [0],
                'o': {
                  'x': [0],
                  'y': [0],
                },
                'i': {
                  'x': [1],
                  'y': [1],
                },
              },
              {
                't': 60,
                's': [100],
              },
            ],
          },
        _stroke(),
      ];
      expect(_count(await _draw(shapes)), 0);
      for (var progress in [0.05, 0.5, 1.0]) {
        expect(
          _count(await _draw(shapes, progress: progress)),
          isPositive,
          reason: 'progress $progress',
        );
      }
    });
  });

  group('An individual trim path that ends', () {
    test('where a short path starts does not draw that path', () async {
      var pixels = await _draw([
        _line(16, y: 20),
        _line(0.5),
        _line(15.5, y: 80),
        _trim(0, 50, individually: true),
        _stroke(width: 10),
      ]);
      expect(pixels, await _draw([_line(16, y: 20), _stroke(width: 10)]));
    });

    test('where a short path ends does not draw that path', () async {
      var pixels = await _draw([
        _line(15.5, y: 20),
        _line(0.5),
        _line(16, y: 80),
        _trim(50, 100, individually: true),
        _stroke(width: 10),
      ]);
      expect(pixels, await _draw([_line(16, y: 80), _stroke(width: 10)]));
    });
  });

  test('Long paths that are trimmed individually to nothing are not drawn '
      'when the offset goes past their end', () async {
    for (var (value, offset) in [(75, 360), (100, 315), (50, 450)]) {
      var pixels = await _draw([
        _line(20, y: 30),
        _line(20, y: 70),
        _trim(value, value, offset: offset, individually: true),
        _stroke(width: 10),
      ]);
      expect(_count(pixels), 0, reason: 'trim $value-$value, offset $offset');
    }
  });

  test(
    'A merged path is not drawn when its offset hides the difference between '
    'the start and the end of its trim path',
    () async {
      var pixels = await _draw([
        _line(30),
        {'ty': 'mm', 'mm': 1},
        _trim(30, 30.000000000000004, offset: 360),
        _stroke(width: 10),
      ], mergePaths: true);
      expect(_count(pixels), 0);
    },
  );

  for (var length in [0, 0.8]) {
    for (var cap in [2, 3]) {
      test('A path of length $length with cap $cap is still drawn '
          'when it is not trimmed', () async {
        var untrimmed = await _draw([_line(length), _stroke(cap: cap)]);
        expect(_count(untrimmed), greaterThan(1200));
        for (var (start, end) in [(0, 100), (100, 0)]) {
          expect(
            await _draw([_line(length), _trim(start, end), _stroke(cap: cap)]),
            untrimmed,
            reason: 'trim $start-$end',
          );
        }
      });
    }
  }
}

_Json _value(Object value) => {'a': 0, 'k': value};

_Json _path(List<List<num>> points, {bool closed = false}) => {
  'ty': 'sh',
  'ks': _value({
    'c': closed,
    'v': points,
    'i': [
      for (var _ in points) const [0, 0],
    ],
    'o': [
      for (var _ in points) const [0, 0],
    ],
  }),
};

_Json _line(num length, {num y = 50}) => _path([
  [50, y],
  [50 + length, y],
]);

final _shapes = {
  'a rectangle': {
    'ty': 'rc',
    'd': 1,
    'p': _value([50, 50]),
    's': _value([0.2, 0.2]),
    'r': _value(0),
  },
  'an ellipse': {
    'ty': 'el',
    'd': 1,
    'p': _value([50, 50]),
    's': _value([0.25, 0.25]),
  },
  'a star': {
    'ty': 'sr',
    'sy': 1,
    'd': 1,
    'p': _value([50, 50]),
    'pt': _value(5),
    'r': _value(0),
    'or': _value(0.1),
    'os': _value(0),
    'ir': _value(0.05),
    'is': _value(0),
  },
  'a polygon': {
    'ty': 'sr',
    'sy': 2,
    'd': 1,
    'p': _value([50, 50]),
    'pt': _value(5),
    'r': _value(0),
    'or': _value(0.1),
    'os': _value(0),
  },
  'a closed path': _path([
    [49.9, 49.9],
    [50.1, 49.9],
    [50.1, 50.1],
    [49.9, 50.1],
  ], closed: true),
};

_Json _trim(num start, num end, {num offset = 0, bool individually = false}) =>
    {
      'ty': 'tm',
      's': _value(start),
      'e': _value(end),
      'o': _value(offset),
      'm': individually ? 2 : 1,
    };

final _fill = {
  'ty': 'fl',
  'c': _value([1, 0, 0, 1]),
  'o': _value(100),
};

_Json _stroke({int cap = 2, num width = 40, List<num>? dashes}) => {
  'ty': 'st',
  'c': _value([1, 0, 0, 1]),
  'o': _value(100),
  'w': _value(width),
  'lc': cap,
  'lj': 2,
  if (dashes != null)
    'd': [
      {'n': 'd', 'v': _value(dashes[0])},
      {'n': 'g', 'v': _value(dashes[1])},
      {'n': 'o', 'v': _value(0)},
    ],
};

_Json _gradientStroke() => {
  ..._stroke(),
  'ty': 'gs',
  't': 1,
  's': _value([0, 0]),
  'e': _value([100, 0]),
  'g': {
    'p': 2,
    'k': _value([0, 1, 0, 0, 1, 0, 0, 1]),
  },
}..remove('c');

/// Draws the [shapes] of a layer that is scaled around its center, and returns
/// the RGBA pixels.
Future<Uint8List> _draw(
  List<_Json> shapes, {
  num scale = 100,
  double progress = 0,
  bool mergePaths = false,
}) async {
  var composition = await LottieComposition.fromBytes(
    utf8.encode(
      jsonEncode({
        'v': '5.5.7',
        'fr': 60,
        'ip': 0,
        'op': 60,
        'w': _size,
        'h': _size,
        'layers': [
          {
            'ty': 4,
            'ind': 1,
            'ip': 0,
            'op': 60,
            'st': 0,
            'ks': {
              'a': _value([50, 50]),
              'p': _value([50, 50]),
              's': _value([scale, scale]),
            },
            'shapes': shapes,
          },
        ],
      }),
    ),
  );
  var recorder = PictureRecorder();
  LottieDrawable(composition, enableMergePaths: mergePaths)
    ..setProgress(progress)
    ..draw(
      Canvas(recorder),
      Rect.fromLTWH(0, 0, _size.toDouble(), _size.toDouble()),
    );
  var picture = recorder.endRecording();
  var image = await picture.toImage(_size, _size);
  var pixels = (await image.toByteData())!.buffer.asUint8List();
  picture.dispose();
  image.dispose();
  return pixels;
}

/// The number of pixels that are not transparent.
int _count(Uint8List pixels) {
  var count = 0;
  for (var i = 3; i < pixels.length; i += 4) {
    if (pixels[i] > 0) count++;
  }
  return count;
}
