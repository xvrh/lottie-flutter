import 'dart:convert';
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lottie/lottie.dart';
import 'package:lottie/src/model/content/shape_path.dart';

void main() {
  for (var version in ['4.4.0', '4.5.3', '4.7.1', '4.7.98']) {
    test('The glyphs of a file of Bodymovin $version are converted', () async {
      var old = _animation(version, _oldGlyphs);
      var current = _animation('4.8.0', _currentGlyphs);

      expect(_outlines(old), _outlines(current));
      expect(await _render(old), await _render(current));
    });
  }

  test('Old glyphs are converted when the version comes after them', () async {
    var old = _animation('4.7.1', _oldGlyphs);
    old['v'] = old.remove('v');
    var current = _animation('4.8.0', _currentGlyphs);

    expect(old.keys.last, 'v');
    expect(_outlines(old), _outlines(current));
    expect(await _render(old), await _render(current));
  });

  // lottie-web leaves the old glyphs as they are when it processes a file.
  for (var flaggedFirst in [true, false]) {
    test('Old glyphs are converted once in a processed file, flagged at the '
        '${flaggedFirst ? 'start' : 'end'}', () async {
      var old = {
        if (flaggedFirst) '__complete': true,
        ..._animation('4.7.1', _oldGlyphs),
        if (!flaggedFirst) '__complete': true,
      };
      var current = _animation('4.8.0', _currentGlyphs);

      expect(_outlines(old), _outlines(current));
      expect(await _render(old), await _render(current));
    });
  }

  for (var version in ['4.7.99', '4.8.0', '4.10.0', '5.0.0', '5.12.2', null]) {
    test('The glyphs of a file of version $version stay as they are', () {
      expect(_outlines(_animation(version, _currentGlyphs)), {
        'O': [
          [_absolute(_outer), _absolute(_inner)],
        ],
        'L': [
          [_absolute(_open)],
        ],
        ' ': <Object>[],
      });
    });

    test('A file of version $version keeps all the shapes of a glyph', () {
      var twoShapes = [
        _glyph('O', [
          _group([_outer]),
          _group([_inner]),
        ]),
      ];
      expect(_outlines(_animation(version, twoShapes)), {
        'O': [
          [_absolute(_outer)],
          [_absolute(_inner)],
        ],
      });
    });
  }
}

const _width = 60.0;

const _outer = _Path(
  [(5, -30), (30, -55), (55, -30), (30, -5)],
  [(0, 14), (-14, 0), (0, -14), (14, 0)],
  [(0, -14), (14, 0), (0, 14), (-14, 0)],
);
const _inner = _Path(
  [(20, -30), (30, -20), (40, -30), (30, -40)],
  [(0, -5), (-5, 0), (0, 5), (5, 0)],
  [(0, 5), (5, 0), (0, -5), (-5, 0)],
);
const _open = _Path(
  [(5, -50), (20, -10), (50, -5)],
  [(0, 0), (-2, -10), (-9, 3)],
  [(3, 12), (4, 6), (0, 0)],
  closed: false,
);

final _currentGlyphs = [
  _glyph('O', [
    _group([_outer, _inner]),
  ]),
  _glyph('L', [
    _group([_open]),
  ]),
  {'ch': ' ', ..._font, 'w': 20, 'data': <String, Object>{}},
];

/// Like Bodymovin exported them before 4.8.0.
final _oldGlyphs = [
  _glyph('O', [
    _group([_absolute(_outer), _absolute(_inner)]),
    _group([_shifted(_outer), _shifted(_inner)], merged: true),
  ]),
  _glyph('L', [
    _group([_absolute(_open)]),
    _group([_shifted(_open)]),
  ]),
  {'ch': ' ', ..._font, 'w': 20, 'data': <String, Object>{}},
];

const _font = {'size': 50, 'style': 'Regular', 'fFamily': 'Test'};

typedef _Point = (double, double);

@immutable
class _Path {
  final List<_Point> vertices;
  final List<_Point> inTangents;
  final List<_Point> outTangents;
  final bool closed;

  const _Path(
    this.vertices,
    this.inTangents,
    this.outTangents, {
    this.closed = true,
  });

  @override
  bool operator ==(Object other) => other is _Path && '$this' == '$other';

  @override
  int get hashCode => '$this'.hashCode;

  @override
  String toString() => '$vertices in $inTangents out $outTangents $closed';
}

List<_Point> _add(List<_Point> a, List<_Point> b) => [
  for (var (i, (x, y)) in a.indexed) (x + b[i].$1, y + b[i].$2),
];

_Path _absolute(_Path path) => _Path(
  path.vertices,
  _add(path.inTangents, path.vertices),
  _add(path.outTangents, path.vertices),
  closed: path.closed,
);

_Path _shifted(_Path path) => _Path(
  [for (var (x, y) in path.vertices) (x + _width, y)],
  path.inTangents,
  path.outTangents,
  closed: path.closed,
);

Map<String, Object> _group(List<_Path> paths, {bool merged = false}) {
  List<Object> points(List<_Point> points) => [
    for (var (x, y) in points) [x, y],
  ];
  return {
    'ty': 'gr',
    'it': [
      for (var path in paths)
        {
          'ty': 'sh',
          'ks': {
            'a': 0,
            'k': {
              'i': points(path.inTangents),
              'o': points(path.outTangents),
              'v': points(path.vertices),
              'c': path.closed,
            },
          },
        },
      if (merged) {'ty': 'mm', 'mm': 1},
    ],
  };
}

Map<String, Object> _glyph(String character, List<Object> shapes) => {
  'ch': character,
  ..._font,
  'w': _width,
  'data': {'shapes': shapes},
};

Map<String, Object?> _animation(String? version, List<Object> glyphs) => {
  'v': ?version,
  'fr': 30,
  'ip': 0,
  'op': 60,
  'w': 100,
  'h': 50,
  'layers': [
    {
      'ty': 5,
      'nm': 'text',
      'ind': 1,
      'ip': 0,
      'op': 60,
      'st': 0,
      'ks': {
        'p': {
          'a': 0,
          'k': [5, 40],
        },
      },
      't': {
        'd': {
          'k': [
            {
              's': {
                's': 50,
                'f': 'Test',
                't': 'O L',
                'j': 0,
                'tr': 0,
                'lh': 50,
                'fc': [1, 0, 0],
              },
              't': 0,
            },
          ],
        },
        'p': <String, Object>{},
        'm': {
          'g': 1,
          'a': {
            'a': 0,
            'k': [0, 0],
          },
        },
        'a': <Object>[],
      },
    },
  ],
  'fonts': {
    'list': [
      {'fName': 'Test', 'fFamily': 'Test', 'fStyle': 'Regular', 'ascent': 70},
    ],
  },
  'chars': glyphs,
};

LottieComposition _parse(Map<String, Object?> animation) =>
    LottieComposition.parseJsonBytes(utf8.encode(jsonEncode(animation)));

/// The shapes of each character, with the absolute position of the tangents.
Map<String, List<List<_Path>>> _outlines(Map<String, Object?> animation) => {
  for (var character in _parse(animation).characters.values)
    character.character: [
      for (var shape in character.shapes)
        [for (var path in shape.items.whereType<ShapePath>()) _pathOf(path)],
    ],
};

_Path _pathOf(ShapePath path) {
  _Point point(ui.Offset offset) => (offset.dx, offset.dy);

  var shape = path.shapePath.keyframes.single.startValue!;
  var curves = shape.curves;
  var vertices = [
    point(shape.initialPoint),
    for (var curve in curves) point(curve.vertex),
  ];
  var inTangents = [for (var curve in curves) point(curve.controlPoint2)];
  var outTangents = [for (var curve in curves) point(curve.controlPoint1)];
  if (shape.isClosed) {
    vertices.removeLast();
    inTangents.insert(0, inTangents.removeLast());
  } else {
    // The ends of an open path have no curve that uses these tangents.
    inTangents.insert(0, vertices.first);
    outTangents.add(vertices.last);
  }
  return _Path(vertices, inTangents, outTangents, closed: shape.isClosed);
}

Future<Uint8List> _render(Map<String, Object?> animation) async {
  var recorder = ui.PictureRecorder();
  LottieDrawable(_parse(animation))
      .draw(ui.Canvas(recorder), const ui.Rect.fromLTWH(0, 0, 400, 200));
  var image = await recorder.endRecording().toImage(400, 200);
  var data = await image.toByteData();
  return data!.buffer.asUint8List();
}
