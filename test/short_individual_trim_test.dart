import 'dart:convert';
import 'dart:typed_data';
import 'dart:ui';

import 'package:flutter_test/flutter_test.dart';
import 'package:lottie/lottie.dart';

const _size = 100;

typedef _Json = Map<String, Object?>;

void main() {
  group('Paths of 1 or less in total that are trimmed individually', () {
    for (var length in [0.3, 0.8, 1]) {
      test('are drawn when a part is left, at length $length', () async {
        for (var cap in [2, 3]) {
          for (var (start, end, offset) in [
            (0, 10, 0),
            (0, 50, 0),
            (0, 90, 0),
            (10, 100, 0),
            (50, 100, 0),
            (0, 50, 90),
          ]) {
            var pixels = await _draw([
              _line(length),
              _trim(start, end, offset: offset),
              _stroke(cap: cap),
            ]);
            expect(
              _count(pixels),
              greaterThan(1200),
              reason: 'cap $cap, trim $start-$end, offset $offset',
            );
          }
        }
      });

      test('are drawn whatever the offset is, at length $length', () async {
        for (var offset = -1080; offset <= 1080; offset += 90) {
          var pixels = await _draw([
            _line(length),
            _trim(0, 50, offset: offset),
            _stroke(),
          ]);
          expect(_count(pixels), greaterThan(1200), reason: 'offset $offset');
        }
      });

      test('are not drawn when nothing is left, at length $length', () async {
        for (var cap in [1, 2, 3]) {
          for (var value in [0, 50, 100]) {
            for (var offset in [0, 90]) {
              var pixels = await _draw([
                _line(length),
                _trim(value, value, offset: offset),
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

    test('are drawn up to the end of the trim path, at length 1', () async {
      for (var (start, end) in [(0, 50), (0, 90), (10, 100), (50, 100)]) {
        var pixels = await _draw([
          _line(1),
          _trim(start, end),
          _stroke(cap: 1, width: 0.2),
        ], scale: 4000);
        expect(_drawnColumns(pixels), (
          50 + start * 0.4,
          50 + end * 0.4,
        ), reason: 'trim $start-$end');
      }
    });

    for (var (name, shapes) in [
      ('two lines', [_line(0.4), _line(0.4, y: 51)]),
      ('a closed path', [_square(0.2)]),
    ]) {
      test('are drawn when they are $name', () async {
        for (var (start, end) in [(0, 50), (0, 90), (50, 100)]) {
          var pixels = await _draw([...shapes, _trim(start, end), _stroke()]);
          expect(_count(pixels), greaterThan(1200), reason: 'trim $start-$end');
        }
      });
    }

    for (var (name, stroke) in [
      ('a dashed stroke', _stroke(dashes: [10, 10])),
      ('a gradient stroke', _gradientStroke()),
    ]) {
      test('are drawn with $name', () async {
        var pixels = await _draw([_line(0.8), _trim(0, 50), stroke]);
        expect(_count(pixels), greaterThan(1200));
      });
    }

    test('are drawn while a path grows', () async {
      var shapes = [
        _line(0)
          ..['ks'] = {
            'a': 1,
            'k': [
              _keyframe(0, [_line(0)['ks']]),
              _keyframe(60, [_line(1)['ks']]),
            ],
          },
        _trim(0, 50),
        _stroke(),
      ];
      for (var progress in [0.1, 0.3, 0.5, 0.7, 0.9, 1.0]) {
        expect(
          _count(await _draw(shapes, progress: progress)),
          greaterThan(1200),
          reason: 'progress $progress',
        );
      }
    });
  });

  group('Paths of more than 1 in total that are trimmed individually', () {
    test('still end 1 before a full turn', () async {
      var pixels = await _draw([
        _line(5),
        _trim(2, 100),
        _stroke(cap: 1, width: 1),
      ], scale: 1000);
      expect(_drawnColumns(pixels), (51, 91));
    });

    for (var (name, lines, value, offset) in [
      ('one of them is short', [_line(0.5), _line(5, y: 20)], 0, 0),
      ('the last one is short', [_line(30, y: 20), _line(0.5)], 100, 0),
      (
        'the offset goes past their end',
        [_line(20, y: 30), _line(20, y: 70)],
        75,
        360,
      ),
    ]) {
      test('are not drawn when nothing is left and $name', () async {
        var pixels = await _draw([
          ...lines,
          _trim(value, value, offset: offset),
          _stroke(width: 10),
        ]);
        expect(_count(pixels), 0);
      });
    }
  });
}

_Json _value(Object value) => {'a': 0, 'k': value};

_Json _keyframe(num time, List<Object?> value) => {
  't': time,
  's': [for (var path in value) (path! as Map)['k']],
  'o': {'x': 0, 'y': 0},
  'i': {'x': 1, 'y': 1},
};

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

_Json _square(num side) => _path([
  [50, 50],
  [50 + side, 50],
  [50 + side, 50 + side],
  [50, 50 + side],
], closed: true);

_Json _trim(num start, num end, {num offset = 0}) => {
  'ty': 'tm',
  's': _value(start),
  'e': _value(end),
  'o': _value(offset),
  'm': 2,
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
            'op': 61,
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
  LottieDrawable(composition)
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

/// The first column that is drawn in the middle row, and the one after the last.
(int, int) _drawnColumns(Uint8List pixels) {
  var columns = [
    for (var x = 0; x < _size; x++)
      if (pixels[(50 * _size + x) * 4 + 3] > 128) x,
  ];
  return columns.isEmpty ? (0, 0) : (columns.first, columns.last + 1);
}
