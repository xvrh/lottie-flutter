import 'dart:convert';
import 'dart:math';
import 'dart:typed_data';
import 'dart:ui';

import 'package:flutter_test/flutter_test.dart';
import 'package:lottie/lottie.dart';

const _size = 200;

typedef _Json = Map<String, Object?>;

/// The start and the end, in percents, and the offset, in degrees.
typedef _Trim = (num, num, num);

void main() {
  for (var (name, shape, corners, trims) in [
    ('rectangle', _rectangle, _square, _squareTrims),
    ('closed path', _path(_square, closed: true), _square, _squareTrims),
    ('star', _star, _starCorners, _starTrims),
  ]) {
    group('A $name trimmed across its start', () {
      for (var trim in trims) {
        for (var (styleName, style) in _styles) {
          test('is a single line with $styleName, $trim', () async {
            _expectSamePixels(
              await _draw([shape, _trim(trim), style]),
              await _draw([_path(_section(corners, trim)), style]),
            );
          });
        }
      }
    });
  }

  test('A circle trimmed across its start is filled as one shape', () async {
    var circle = {
      'ty': 'el',
      'd': 1,
      'p': _value([0, 0]),
      's': _value([100, 100]),
    };
    _Json rotated(num degrees) => {
      'p': _value([100, 100]),
      'r': _value(degrees),
    };
    _expectSamePixels(
      await _draw([circle, _trim((0, 50, 270)), _fill], rotated(0)),
      await _draw([circle, _trim((0, 50, 0)), _fill], rotated(270)),
      // The edge of a rotated circle has another antialiasing.
      tolerance: 48,
    );
  });

  test('The line stays continuous while it moves across the start', () async {
    for (var pixels = -4; pixels <= 4; pixels++) {
      var trim = (0, 50, pixels * 360 / 400);
      _expectSamePixels(
        await _draw([_rectangle, _trim(trim), _miter]),
        await _draw([_path(_section(_square, trim)), _miter]),
      );
    }
  });

  test('A closed path trimmed away from its start is the same', () async {
    for (var trim in [(0, 50, 0), (10, 60, 0), (50, 100, 0), (20, 40, 90)]) {
      for (var (_, style) in _styles) {
        _expectSamePixels(
          await _draw([_rectangle, _trim(trim), style]),
          await _draw([_path(_section(_square, trim)), style]),
        );
      }
    }
  });

  test('An open path trimmed across its start stays in two parts', () async {
    // 300 long: from the top right corner to the top left one.
    for (var (_, style) in _styles) {
      _expectSamePixels(
        await _draw([_path(_square), _trim((0, 80, 240)), style]),
        await _draw([
          _path([
            [150, 50],
            [150, 150],
            [110, 150],
          ]),
          _path([
            [50, 150],
            [50, 50],
          ]),
          style,
        ]),
      );
    }
  });

  test('A path trimmed twice is open for the second trim', () async {
    // The first trim keeps 200: 50 before the start and 150 after it. The
    // second one keeps the last 50 and the first 50 of these.
    _expectSamePixels(
      await _draw([
        _rectangle,
        _trim((0, 50, -45)),
        _trim((0, 50, 270)),
        _miter,
      ]),
      await _draw([
        _path([
          [150, 150],
          [100, 150],
        ]),
        _path([
          [100, 50],
          [150, 50],
        ]),
        _miter,
      ]),
    );
  });
}

/// From the top right corner, like a rectangle. Its outline is 400 long.
const _square = [
  [150.0, 50.0],
  [150.0, 150.0],
  [50.0, 150.0],
  [50.0, 50.0],
];

final _rectangle = {
  'ty': 'rc',
  'd': 1,
  'p': _value([100, 100]),
  's': _value([100, 100]),
  'r': _value(0),
};

const _squareTrims = <_Trim>[
  (0, 50, -45),
  (0, 50, 315),
  (0, 50, -405),
  (0, 50, 675),
  (60, 10, 180),
  (0, 95, 45),
  // Only 4 or 1 before the start, then after it.
  (0, 50, -3.6),
  (0, 50, -0.9),
  (26, 76, 90),
  (25.25, 75.25, 90),
];

final _star = {
  'ty': 'sr',
  'sy': 1,
  'd': 1,
  'p': _value([100, 100]),
  'pt': _value(5),
  'r': _value(0),
  'or': _value(70),
  'os': _value(0),
  'ir': _value(40),
  'is': _value(0),
};

final _starCorners = [
  for (var i = 0; i < 10; i++)
    [
      100 + (i.isEven ? 70 : 40) * sin(i * pi / 5),
      100 - (i.isEven ? 70 : 40) * cos(i * pi / 5),
    ],
];

const _starTrims = <_Trim>[(40, 80, 120), (95, 20, 90)];

final _miter = _stroke(cap: 1, join: 1);

final _dashed = _stroke(cap: 1, join: 1, dashes: [24, 12]);

final _styles = [
  ('sharp corners', _miter),
  ('round corners', _stroke(cap: 2, join: 2)),
  ('bevel corners', _stroke(cap: 3, join: 3)),
  ('dashes', _dashed),
  ('a gradient', _gradientStroke),
  ('a fill', _fill),
];

/// The part of the outline of [corners] that [trim] keeps.
List<List<double>> _section(List<List<double>> corners, _Trim trim) {
  var distances = [0.0];
  for (var i = 0; i < corners.length; i++) {
    var [x1, y1] = corners[i];
    var [x2, y2] = corners[(i + 1) % corners.length];
    distances.add(distances.last + Offset(x2 - x1, y2 - y1).distance);
  }
  var length = distances.last;

  List<double> pointAt(double distance) {
    distance %= length;
    var i = distances.lastIndexWhere((d) => d <= distance);
    var t = (distance - distances[i]) / (distances[i + 1] - distances[i]);
    var [x1, y1] = corners[i];
    var [x2, y2] = corners[(i + 1) % corners.length];
    return [x1 + (x2 - x1) * t, y1 + (y2 - y1) * t];
  }

  var (a, b, offset) = trim;
  var start = (min(a, b) / 100 + offset / 360) * length % length;
  var end = start + (a - b).abs() / 100 * length;
  return [
    pointAt(start),
    for (var turn in [0, 1])
      for (var i = 0; i < corners.length; i++)
        if (distances[i] + turn * length case var distance
            when distance > start + 1e-6 && distance < end - 1e-6)
          corners[i],
    pointAt(end),
  ];
}

Future<Uint8List> _draw(
  List<_Json> shapes, [
  _Json transform = const {},
]) async {
  var drawable = LottieDrawable(
    LottieComposition.parseJsonBytes(
      utf8.encode(
        jsonEncode({
          'v': '5.7.4',
          'fr': 60,
          'ip': 0,
          'op': 60,
          'w': _size,
          'h': _size,
          'layers': [
            {
              'ty': 4,
              'nm': 'Layer',
              'ind': 1,
              'ip': 0,
              'op': 60,
              'ks': <String, Object>{},
              'shapes': [
                {
                  'ty': 'gr',
                  'nm': 'Group',
                  'it': [
                    ...shapes,
                    {'ty': 'tr', ...transform},
                  ],
                },
              ],
            },
          ],
        }),
      ),
    ),
  );
  var recorder = PictureRecorder();
  drawable.draw(Canvas(recorder), Rect.fromLTWH(0, 0, _size + .0, _size + .0));
  var image = await recorder.endRecording().toImage(_size, _size);
  return (await image.toByteData())!.buffer.asUint8List();
}

void _expectSamePixels(
  Uint8List actual,
  Uint8List expected, {
  // The ends of a section are rounded differently, which slightly changes the
  // antialiasing of the slanted edges.
  int tolerance = 16,
}) {
  expect(expected.any((e) => e != 0), isTrue);
  var differences = 0;
  for (var i = 0; i < expected.length; i++) {
    if ((actual[i] - expected[i]).abs() > tolerance) {
      differences++;
    }
  }
  expect(differences, 0);
}

_Json _value(Object value) => {'a': 0, 'k': value};

_Json _path(List<List<double>> points, {bool closed = false}) => {
  'ty': 'sh',
  'ks': _value({
    'c': closed,
    'v': points,
    'i': [
      for (var _ in points) [0, 0],
    ],
    'o': [
      for (var _ in points) [0, 0],
    ],
  }),
};

_Json _trim(_Trim trim) => {
  'ty': 'tm',
  's': _value(trim.$1),
  'e': _value(trim.$2),
  'o': _value(trim.$3),
  'm': 1,
};

final _fill = {
  'ty': 'fl',
  'c': _value([0, 0, 1, 1]),
  'o': _value(100),
};

_Json _stroke({
  required int cap,
  required int join,
  List<num> dashes = const [],
}) => {
  'ty': 'st',
  'c': _value([1, 0, 0, 1]),
  ..._line(cap, join, dashes),
};

final _gradientStroke = {
  'ty': 'gs',
  't': 1,
  's': _value([50, 50]),
  'e': _value([150, 150]),
  'g': {
    'p': 2,
    'k': _value([0, 1, 0, 0, 1, 0, 0, 1]),
  },
  ..._line(1, 1, const []),
};

_Json _line(int cap, int join, List<num> dashes) => {
  'o': _value(100),
  'w': _value(20),
  'lc': cap,
  'lj': join,
  'ml': 4,
  if (dashes.isNotEmpty)
    'd': [
      for (var (i, dash) in dashes.indexed)
        {'n': i.isEven ? 'd' : 'g', 'v': _value(dash)},
    ],
};
