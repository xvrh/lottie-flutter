import 'dart:convert';
import 'dart:typed_data';
import 'dart:ui';

import 'package:flutter/painting.dart' show BoxFit;
import 'package:flutter_test/flutter_test.dart';
import 'package:lottie/lottie.dart';

typedef _Json = Map<String, Object?>;

// Like all the rectangles, they start from their top right corner, clockwise.
final _first = _rect(25, 50, 30, 30);
final _second = _rect(75, 50, 30, 30);

// The halves of these rectangles.
final _firstStart = _path([(40, 35), (40, 65), (10, 65)]);
final _firstEnd = _path([(10, 65), (10, 35), (40, 35)]);
final _secondStart = _path([(90, 35), (90, 65), (60, 65)]);
final _secondEnd = _path([(60, 65), (60, 35), (90, 35)]);

final _trims = <(String, _Json, List<_Json>)>[
  ('0-50%', _trim(0, 50), [_first]),
  ('0-25%', _trim(0, 25), [_firstStart]),
  ('25-75%', _trim(25, 75), [_firstEnd, _secondStart]),
  ('75-25%', _trim(75, 25), [_firstEnd, _secondStart]),
  ('75-100%', _trim(75, 100), [_secondEnd]),
  ('0-0%', _trim(0, 0), []),
  ('50-50%', _trim(50, 50), []),
  ('100-100%', _trim(100, 100), []),
  ('0-100%', _trim(0, 100), [_first, _second]),
  ('100-0%', _trim(100, 0), [_first, _second]),
  ('0-100%, offset 90', _trim(0, 100, 90), [_first, _second]),
  ('0-50%, offset -90', _trim(0, 50, -90), [_secondEnd, _firstStart]),
  ('0-50%, offset 270', _trim(0, 50, 270), [_secondEnd, _firstStart]),
  ('0-50%, offset 990', _trim(0, 50, 990), [_secondEnd, _firstStart]),
  ('0-50%, offset -450', _trim(0, 50, -450), [_secondEnd, _firstStart]),
];

void main() {
  for (var (paint, fill) in [
    ('fill', _fill()),
    ('linear gradient', _gradient(1)),
    ('radial gradient', _gradient(2)),
  ]) {
    for (var (name, trim, expected) in _trims) {
      test('Two shapes with a $paint, trimmed individually: $name', () async {
        await _expectSame([_first, _second, trim, fill], [...expected, fill]);
      });
    }
  }

  group('A single shape is trimmed like by a simultaneous trim path:', () {
    const square = [(20, 20), (80, 20), (80, 80), (20, 80)];
    for (var (name, shapes) in [
      ('a rectangle', [_rect(50, 50, 60, 40)]),
      ('a rounded rectangle', [_rect(50, 50, 60, 40, radius: 10)]),
      ('an ellipse', [_ellipse]),
      ('a star', [_star]),
      ('a closed path', [_path(square)]),
      ('an open path', [_path(square, closed: false)]),
      ('rounded corners', [_path(square), _roundedCorners]),
      (
        'a shape in a scaled group',
        [
          _group([_rect(25, 25, 30, 20)], scale: 200),
        ],
      ),
    ]) {
      for (var (start, end, offset) in [
        (0, 50, 0),
        (25, 75, 0),
        (75, 25, 0),
        (0, 0, 0),
        (10, 60, 300),
        (20, 60, 990),
        (0, 40, -468),
      ]) {
        test('$name, $start-$end%, offset $offset', () async {
          await _expectSame(
            [...shapes, _trim(start, end, offset), _fill()],
            [
              ...shapes,
              {..._trim(start, end, offset), 'm': 1},
              _fill(),
            ],
          );
        });
      }
    }
  });

  group('The fill rule applies to the trimmed shapes:', () {
    // Both have a length of 240 and 120: the trim paths end in the second one.
    final outer = _rect(50, 50, 60, 60);
    final inner = _rect(50, 50, 30, 30);
    final reversedInner = _path([(65, 35), (35, 35), (35, 65), (65, 65)]);
    for (var (name, hole, half, rule) in [
      (
        'non-zero, same direction',
        inner,
        _path([(65, 35), (65, 65), (35, 65)]),
        1,
      ),
      (
        'non-zero, opposite directions',
        reversedInner,
        _path([(65, 35), (35, 35), (35, 65)]),
        1,
      ),
      ('even-odd', inner, _path([(65, 35), (65, 65), (35, 65)]), 2),
    ]) {
      test(name, () async {
        var fill = _fill(rule: rule);
        await _expectSame(
          [outer, hole, _trim(0, 250 / 3), fill],
          [outer, half, fill],
        );
        await _expectSame(
          [outer, hole, _trim(0, 200 / 3), fill],
          [outer, fill],
        );
      });
    }
  });

  group('The trim path applies', () {
    final trim = _trim(25, 75);
    for (var (name, shapes) in [
      ('below the fill', [_first, _second, _fill(), trim]),
      (
        'to the shapes of a group',
        [
          _group([_first, _second]),
          trim,
          _fill(),
        ],
      ),
      (
        'to the shapes of several groups',
        [
          _group([_first]),
          _group([
            _group([_second]),
          ]),
          trim,
          _fill(),
        ],
      ),
      (
        'outside of the group of the fill',
        [
          _group([_first, _second, _fill()]),
          trim,
        ],
      ),
      ('when it is hidden', [_first, _second, _hidden(trim), _fill()]),
      (
        'without the shapes of a hidden group',
        [
          _hidden(_group([_ellipse])),
          _first,
          _second,
          trim,
          _fill(),
        ],
      ),
    ]) {
      test(name, () async {
        await _expectSame(shapes, [_firstEnd, _secondStart, _fill()]);
      });
    }

    test('to the shapes above it', () async {
      await _expectSame(
        [_first, _trim(0, 50), _second, _fill()],
        [_firstStart, _second, _fill()],
      );
    });

    test('to each copy of a repeater', () async {
      var first = _rect(25, 20, 30, 30);
      await _expectSame(
        [first, _trim(0, 50), _fill(), _repeater],
        [
          _path([(40, 5), (40, 35), (10, 35)]),
          _path([(40, 50), (40, 80), (10, 80)]),
          _fill(),
        ],
      );
    });
  });

  group('An animated trim path is followed by', () {
    final trim = {
      ..._trim(0, 0),
      'e': {
        'a': 1,
        'k': [
          {
            't': 0,
            's': [0],
            'o': {'x': 0, 'y': 0},
            'i': {'x': 1, 'y': 1},
          },
          {
            't': 20,
            's': [100],
          },
        ],
      },
    };
    for (var (name, fill, paints) in [
      ('a fill', _fill(), [trim, _fill()]),
      ('a fill above it', _fill(), [_fill(), trim]),
      ('a gradient fill', _gradient(1), [trim, _gradient(1)]),
      ('a gradient fill above it', _gradient(1), [_gradient(1), trim]),
    ]) {
      test(name, () async {
        var drawable = await _drawable([_first, _second, ...paints]);
        for (var frame = 0; frame < 20; frame++) {
          var isDirty = drawable.setProgress(frame / 20);
          if (frame > 0) expect(isDirty, isTrue, reason: 'frame $frame');
          var expected = await _drawable([
            _first,
            _second,
            _trim(0, frame * 5),
            fill,
          ]);
          expect(
            _difference(await _pixels(drawable), await _pixels(expected)),
            0,
            reason: 'frame $frame',
          );
        }
      });
    }
  });

  group('A trimmed fill is drawn in a layer with', () {
    for (var (name, extra) in <(String, _Json)>[
      ('a mask', _mask),
      (
        'a blur',
        {
          'ef': [_blur],
        },
      ),
      (
        'a shadow',
        {
          'ef': [_shadow],
        },
      ),
      (
        'a Fill effect',
        {
          'ef': [_fillEffect],
        },
      ),
      ('a blend mode', {'bm': 1}),
    ]) {
      for (var (trimName, trim, expected) in [_trims[2], _trims[5]]) {
        test('$name: $trimName', () async {
          await _expectSame(
            [_first, _second, trim, _fill()],
            [...expected, _fill()],
            layer: extra,
          );
        });
      }
    }

    for (var (name, fill, delegate) in [
      (
        'a color delegate',
        _fill(),
        ValueDelegate.color(const ['**'], value: const Color(0xFF00FF00)),
      ),
      (
        'a gradient delegate',
        _gradient(1),
        ValueDelegate.gradientColor(
          const ['**'],
          value: const [Color(0xFF00FF00), Color(0xFF0000FF)],
        ),
      ),
    ]) {
      test(name, () async {
        await _expectSame(
          [_first, _second, _trim(25, 75), fill],
          [_firstEnd, _secondStart, fill],
          delegates: LottieDelegates(values: [delegate]),
        );
      });
    }
  });

  group('With merge paths,', () {
    for (var mode in [1, 2, 3, 4, 5]) {
      test('a trim path above is applied once (mode $mode)', () async {
        // The trim path leaves the first rectangle alone: nothing to combine.
        await _expectSame(
          [_first, _second, _trim(0, 50), _merge(mode), _fill()],
          [_first, _fill()],
          enableMergePaths: true,
        );
      });
    }

    test('a trim path below applies to their result', () async {
      await _expectSame(
        [_first, _second, _merge(1), _trim(25, 75), _fill()],
        [_firstEnd, _secondStart, _fill()],
        enableMergePaths: true,
      );
    });

    test('a hidden simultaneous trim path still has no effect', () async {
      await _expectSame(
        [
          _first,
          _second,
          _merge(1),
          _hidden({..._trim(0, 25), 'm': 1}),
          _fill(),
        ],
        [_first, _second, _fill()],
        enableMergePaths: true,
      );
    });
  });
}

Future<void> _expectSame(
  List<_Json> shapes,
  List<_Json> expected, {
  _Json layer = const {},
  LottieDelegates? delegates,
  bool enableMergePaths = false,
}) async {
  Future<Uint8List> render(List<_Json> shapes) async {
    var drawable = await _drawable(
      shapes,
      layer: layer,
      enableMergePaths: enableMergePaths,
    );
    drawable
      ..delegates = delegates
      ..setProgress(0);
    return _pixels(drawable);
  }

  expect(_difference(await render(shapes), await render(expected)), 0);
}

Future<LottieDrawable> _drawable(
  List<_Json> shapes, {
  _Json layer = const {},
  bool enableMergePaths = false,
}) async => LottieDrawable(
  await LottieComposition.fromBytes(
    utf8.encode(
      jsonEncode({
        'v': '5.5.7',
        'fr': 20,
        'ip': 0,
        'op': 20,
        'w': 100,
        'h': 100,
        'assets': <Object>[],
        'layers': [
          {
            'ty': 4,
            'nm': 'Layer',
            'ind': 1,
            'ip': 0,
            'op': 20,
            'st': 0,
            'ks': <String, Object>{},
            'shapes': shapes,
            ...layer,
          },
        ],
      }),
    ),
  ),
  enableMergePaths: enableMergePaths,
);

Future<Uint8List> _pixels(LottieDrawable drawable) async {
  var recorder = PictureRecorder();
  drawable.draw(
    Canvas(recorder),
    const Rect.fromLTWH(0, 0, 200, 200),
    fit: BoxFit.fill,
  );
  var picture = recorder.endRecording();
  var image = await picture.toImage(200, 200);
  var bytes = (await image.toByteData())!.buffer.asUint8List();
  picture.dispose();
  image.dispose();
  return bytes;
}

/// The number of pixels that are not the same, without the small differences of
/// the smoothed edges.
int _difference(Uint8List a, Uint8List b) {
  var count = 0;
  for (var i = 0; i < a.length; i += 4) {
    if ([0, 1, 2, 3].any((c) => (a[i + c] - b[i + c]).abs() > 32)) count++;
  }
  return count;
}

_Json _value(Object value) => {'a': 0, 'k': value};

_Json _rect(num x, num y, num width, num height, {num radius = 0}) => {
  'ty': 'rc',
  'd': 1,
  'p': _value([x, y]),
  's': _value([width, height]),
  'r': _value(radius),
};

final _ellipse = {
  'ty': 'el',
  'd': 1,
  'p': _value([50, 50]),
  's': _value([70, 50]),
};

final _star = {
  'ty': 'sr',
  'sy': 1,
  'd': 1,
  'p': _value([50, 50]),
  'pt': _value(5),
  'r': _value(0),
  'ir': _value(20),
  'or': _value(45),
  'is': _value(0),
  'os': _value(0),
};

_Json _path(List<(num, num)> points, {bool closed = true}) => {
  'ty': 'sh',
  'ks': _value({
    'c': closed,
    'v': [
      for (var (x, y) in points) [x, y],
    ],
    'i': [
      for (var _ in points) [0, 0],
    ],
    'o': [
      for (var _ in points) [0, 0],
    ],
  }),
};

_Json _trim(num start, num end, [num offset = 0]) => {
  'ty': 'tm',
  's': _value(start),
  'e': _value(end),
  'o': _value(offset),
  'm': 2,
};

_Json _fill({int rule = 1}) => {
  'ty': 'fl',
  'nm': 'Fill',
  'c': _value([1, 0, 0, 1]),
  'o': _value(100),
  'r': rule,
};

_Json _gradient(int type) => {
  'ty': 'gf',
  'nm': 'Fill',
  't': type,
  'o': _value(100),
  'r': 1,
  's': _value([10, 50]),
  'e': _value([90, 50]),
  'g': {
    'p': 2,
    'k': _value([0, 1, 0, 0, 1, 0, 0, 1]),
  },
};

_Json _transform({num scale = 100, num y = 0}) => {
  'ty': 'tr',
  'p': _value([0, y]),
  'a': _value([0, 0]),
  's': _value([scale, scale]),
  'r': _value(0),
  'o': _value(100),
  'so': _value(100),
  'eo': _value(100),
};

_Json _group(List<_Json> items, {num scale = 100}) => {
  'ty': 'gr',
  'nm': 'Group',
  'it': [...items, _transform(scale: scale)],
};

final _repeater = {
  'ty': 'rp',
  'c': _value(2),
  'o': _value(0),
  'm': 1,
  'tr': _transform(y: 45),
};

final _roundedCorners = {'ty': 'rd', 'r': _value(15)};

_Json _merge(int mode) => {'ty': 'mm', 'mm': mode};

_Json _hidden(_Json shape) => {...shape, 'hd': true};

final _mask = {
  'hasMask': true,
  'masksProperties': [
    {
      'mode': 'a',
      'inv': false,
      'o': _value(100),
      'pt': (_path([(0, 0), (100, 0), (100, 50), (0, 50)])['ks']! as _Json),
    },
  ],
};

_Json _effect(int type, List<(int, Object)> values) => {
  'ty': type,
  'nm': 'Effect',
  'en': 1,
  'ef': [
    for (var (type, value) in values)
      {'ty': type, 'nm': '', 'v': _value(value)},
  ],
};

final _blur = _effect(29, [(0, 10), (7, 1), (7, 0)]);
final _shadow = {
  ..._effect(25, []),
  'ef': [
    for (var (name, type, value) in <(String, int, Object)>[
      ('Shadow Color', 2, [0, 0, 1, 1]),
      ('Opacity', 0, 255),
      ('Direction', 1, 180),
      ('Distance', 0, 10),
      ('Softness', 0, 0),
    ])
      {'ty': type, 'nm': name, 'v': _value(value)},
  ],
};
final _fillEffect = _effect(21, [
  (10, 0),
  (7, 0),
  (2, [0, 0.5, 0, 1]),
  (7, 0),
  (0, 0),
  (0, 0),
  (0, 1),
]);
