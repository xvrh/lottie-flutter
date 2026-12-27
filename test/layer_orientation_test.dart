import 'dart:convert';
import 'dart:typed_data';
import 'dart:ui';

import 'package:flutter_test/flutter_test.dart';
import 'package:lottie/lottie.dart';

const _zero = '{"a": 0, "k": [0, 0, 0]}';

void main() {
  // The matrices [a, b, c, d, e, f] are the ones lottie-web 5.13.0 gives to the
  // layer with the shape, by frame.
  group('is drawn like lottie-web:', () {
    void testLayers(
      String name,
      List<String> layers,
      Map<int, List<double>> matrices, {
      List<String> precomp = const [],
    }) {
      test(name, () async {
        var drawable = _drawable(layers, precomp: precomp);
        for (var MapEntry(key: frame, value: matrix) in matrices.entries) {
          _expectSameImage(
            await _render(drawable, frame),
            await _renderShape(matrix),
            reason: 'frame $frame',
          );
        }
      });
    }

    testLayers(
      'an orientation around X',
      [_shape(_transform(or: _static(60, 0, 0)))],
      {
        0: [1, 0, 0, 0.5, 100, 100],
      },
    );
    testLayers(
      'an orientation around Y',
      [_shape(_transform(or: _static(0, 130, 0)))],
      {
        0: [-0.642788, 0, 0, 1, 100, 100],
      },
    );
    testLayers(
      'an orientation around Z',
      [_shape(_transform(or: _static(0, 0, 40)))],
      {
        0: [0.766044, 0.642788, -0.642788, 0.766044, 100, 100],
      },
    );
    testLayers(
      'an orientation around the three axes',
      [_shape(_transform(or: _static(35, 50, 70)))],
      {
        0: [0.219846, 0.92003, -0.604023, -0.13272, 100, 100],
      },
    );
    testLayers(
      'an animated orientation',
      [
        _shape(
          _transform(
            or: _animated({
              0: [10, 20, 30],
              20: [80, 40, 120],
              40: [200, 100, 10],
            }),
          ),
        ),
      ],
      {
        0: [0.813798, 0.543838, -0.469846, 0.823173, 100, 100],
        10: [0.221396, 0.69682, -0.934196, -0.04914, 100, 100],
        20: [-0.383022, -0.166127, -0.663414, -0.635037, 100, 100],
        30: [-0.311849, -0.353261, -0.341838, -0.824435, 100, 100],
      },
    );
    testLayers(
      'an animated orientation, the short way around',
      [
        _shape(
          _transform(
            or: _animated({
              0: [0, 0, 350],
              40: [0, 0, 10],
            }),
          ),
        ),
      ],
      {
        10: [0.996195, -0.087156, 0.087156, 0.996195, 100, 100],
        20: [1, 0, 0, 1, 100, 100],
        30: [0.996195, 0.087156, -0.087156, 0.996195, 100, 100],
      },
    );
    testLayers(
      'an animated orientation, without its easing',
      [
        _shape(
          _transform(
            or: _animated({
              0: [0, 0, 0],
              40: [120, 30, 0],
            }, easing: '"o": {"x": 0.8, "y": 0}, "i": {"x": 0.2, "y": 1}'),
          ),
        ),
      ],
      {
        10: [0.987864, 0.149762, -0.110539, 0.864127, 100, 100],
        20: [0.954829, 0.297142, -0.151146, 0.494256, 100, 100],
        30: [0.910071, 0.401194, -0.110539, -0.006859, 100, 100],
      },
    );
    testLayers(
      'an orientation with hold keyframes',
      [
        _shape(
          _transform(
            or: _animated({
              0: [0, 60, 0],
              20: [0, 120, 45],
              40: [0, 0, 0],
            }, easing: '"h": 1'),
          ),
        ),
      ],
      {
        0: [0.5, 0, 0, 1, 100, 100],
        10: [0.5, 0, 0, 1, 100, 100],
        30: [-0.353553, 0.707107, 0.353553, 0.707107, 100, 100],
      },
    );
    testLayers(
      'an orientation with rotations',
      [_shape(_transform(or: _static(25, 35, 45), rx: 20, ry: 40, rz: 60))],
      {
        0: [-0.316522, 0.746768, -0.148011, -0.647969, 100, 100],
      },
    );
    testLayers(
      'an orientation with an anchor point and a scale',
      [
        _shape(
          _transform(
            or: _static(40, 50, 10),
            rz: 25,
            a: '[15, -10, 0]',
            s: '[-120, 60, 100]',
          ),
        ),
      ],
      {
        0: [-0.631849, -1.011286, -0.221213, 0.207045, 107.26561, 117.239746],
      },
    );
    testLayers(
      'the orientation of a parent',
      [
        _shape(_transform(p: '[20, 10, 0]', rz: 30), parent: 2),
        _null(_transform(or: _static(0, 60, 20)), 2),
      ],
      {
        0: [0.321394, 0.766044, -0.383022, 0.642788, 107.686829, 116.237328],
      },
    );
    testLayers(
      'an orientation in the one of a parent',
      [
        _shape(
          _transform(or: _static(30, 60, 0), p: '[20, 10, 0]', rz: 45),
          parent: 2,
        ),
        _null(_transform(or: _static(0, 70, 20)), 2),
      ],
      {
        0: [-0.159937, 0.984085, 0.681132, 0.166799, 105.258102, 116.237328],
      },
    );
    testLayers(
      'an orientation in a pre-composition with one',
      [_precomp(_transform(or: _static(0, 50, 10), a: '[100, 100, 0]'))],
      precomp: [_shape(_transform(or: _static(0, 60, 0)))],
      {
        0: [0.316511, 0.086824, -0.111619, 0.984808, 100, 100],
      },
    );
    testLayers(
      'an orientation in a masked pre-composition with one',
      [
        _precomp(
          _transform(or: _static(0, 50, 10), a: '[100, 100, 0]'),
          more: _mask,
        ),
      ],
      precomp: [_shape(_transform(or: _static(0, 60, 0)))],
      {
        0: [0.316511, 0.086824, -0.111619, 0.984808, 100, 100],
      },
    );
    testLayers(
      'an orientation in a pre-composition with one and a shadow',
      [
        _precomp(
          _transform(or: _static(0, 50, 10), a: '[100, 100, 0]'),
          more: _shadow,
        ),
      ],
      precomp: [_shape(_transform(or: _static(0, 60, 0)))],
      {
        0: [0.316511, 0.086824, -0.111619, 0.984808, 100, 100],
      },
    );
    testLayers(
      'rotations around X and Y',
      [_shape(_transform(rx: 50, ry: 40))],
      {
        0: [0.766044, 0.492404, 0, 0.642788, 100, 100],
      },
    );
    testLayers(
      'rotations around X and Z',
      [_shape(_transform(rx: 50, rz: 40))],
      {
        0: [0.766044, 0.413176, -0.642788, 0.492404, 100, 100],
      },
    );
    testLayers(
      'rotations around Y and Z',
      [_shape(_transform(ry: 50, rz: 40))],
      {
        0: [0.492404, 0.642788, -0.413176, 0.766044, 100, 100],
      },
    );
    testLayers(
      'a rotation in the one of a parent',
      [
        _shape(_transform(p: '[0, 0, 0]', ry: 50), parent: 2),
        _null(_transform(ry: 30), 2),
      ],
      {
        0: [0.173648, 0, 0, 1, 100, 100],
      },
    );
    testLayers(
      'a rotation in the one of a flipped parent',
      [
        _shape(_transform(p: '[0, 0, 0]', ry: 50), parent: 2),
        _null(_transform(ry: 30, s: '[-100, 100, 100]'), 2),
      ],
      {
        0: [-0.939693, 0, 0, 1, 100, 100],
      },
    );
    testLayers(
      'a rotation in the one of a parent with another Z scale',
      [
        _shape(_transform(p: '[0, 0, 0]', ry: 50), parent: 2),
        _null(_transform(ry: 30, s: '[30, 30, 100]'), 2),
      ],
      {
        0: [-0.216021, 0, 0, 0.3, 100, 100],
      },
    );
    testLayers(
      'a rotation in the one of a parent with an animated Z scale',
      _animatedZScale,
      {
        10: [0.250253, 0, 0, 1, 100, 100],
        30: [0.403462, 0, 0, 1, 100, 100],
      },
    );
  });

  test('a group can have an orientation', () async {
    var orientation = _animated({
      0: [10, 20, 30],
      20: [80, 40, 120],
      40: [200, 100, 10],
    });
    var layer = _drawable([_shape(_transform(or: orientation))]);
    var group = _drawable([
      _shape(
        _transform(p: '[0, 0, 0]'),
        group: _transform(or: orientation),
      ),
    ]);
    for (var frame in [0, 10, 30]) {
      _expectSameImage(
        await _render(group, frame),
        await _render(layer, frame),
      );
    }
  });

  test('redraws while only the Z scale changes', () {
    var drawable = _drawable(_animatedZScale)..setProgress(0);
    expect(drawable.setProgress(0.25), isTrue);
    expect(drawable.setProgress(0.5), isTrue);
  });

  test('only a transform with "rx" has an orientation', () async {
    var layer = _shape(
      '"p": {"a": 0, "k": [100, 100, 0]}, "r": {"a": 0, "k": 20}, '
      '"or": ${_static(0, 60, 40)}',
    );
    _expectSameImage(
      await _render(_drawable([layer]), 0),
      await _renderShape([0.939693, 0.34202, -0.34202, 0.939693, 100, 100]),
    );
  });

  test('an orientation of 0 changes nothing', () async {
    var transform = _transform(rx: 20, ry: 40, rz: 60);
    var without = transform.replaceFirst(', "or": $_zero', '');
    expect(without, isNot(contains('"or"')));
    var animated = transform.replaceFirst(
      _zero,
      _animated({
        0: [0, 0, 0],
        40: [0, 0, 0],
      }),
    );
    var expected = _drawable([_shape(without)]);
    for (var drawable in [
      _drawable([_shape(transform)]),
      _drawable([_shape(animated)]),
    ]) {
      for (var frame in [0, 20]) {
        expect(
          await _render(drawable, frame),
          await _render(expected, frame),
          reason: 'frame $frame',
        );
      }
    }
  });

  for (var orientation in [
    'null',
    '0',
    '"0"',
    'true',
    '[]',
    '[0, 60, 0]',
    '{}',
    '{"a": 0}',
    '{"a": 0, "k": null}',
    '{"a": 0, "k": 60}',
    '{"a": 0, "k": "60"}',
    '{"a": 0, "k": []}',
    '{"a": 0, "k": [60]}',
    '{"a": 0, "k": [0, 60]}',
    '{"a": 0, "k": [0, null, 60]}',
    '{"a": 0, "k": {"t": 0}}',
    '{"a": 1, "k": [{}]}',
    '{"a": 1, "k": [{"t": 0}, {"t": 40}]}',
    '{"a": 1, "k": [{"t": 0, "s": [60]}, {"t": 40, "s": [0]}]}',
    '{"a": 1, "k": [{"t": 0, "s": [0, 60, 0], "o": 1, "i": 1}, null]}',
    '{"a": 1, "k": [{"t": "x", "s": [0, 60, 0]}]}',
  ]) {
    test('the orientation $orientation is ignored', () async {
      var drawable = _drawable([_shape(_transform(or: orientation, rz: 30))]);
      _expectSameImage(
        await _render(drawable, 20),
        await _renderShape([0.866025, 0.5, -0.5, 0.866025, 100, 100]),
      );
    });
  }

  test('redraws only while the orientation changes', () {
    var drawable = _drawable([
      _shape(
        _transform(
          or: _animated({
            10: [0, 0, 0],
            20: [0, 60, 0],
            30: [0, 60, 0],
          }),
        ),
      ),
    ])..setProgress(0);
    expect(
      [
        for (var frame = 1; frame < 40; frame++)
          if (drawable.setProgress(frame / 40)) frame,
      ],
      // Like any other property, it redraws when another keyframe starts.
      [for (var frame = 11; frame <= 20; frame++) frame, 30],
    );
  });
}

String _static(num x, num y, num z) => '{"a": 0, "k": [$x, $y, $z]}';

String _animated(
  Map<int, List<num>> values, {
  String easing = '"o": {"x": 0, "y": 0}, "i": {"x": 1, "y": 1}',
}) {
  var keyframes = [
    for (var MapEntry(key: frame, :value) in values.entries)
      '{"t": $frame, "s": $value, $easing}',
  ];
  return '{"a": 1, "k": $keyframes}';
}

String _transform({
  String or = _zero,
  String p = '[100, 100, 0]',
  String a = '[0, 0, 0]',
  String s = '[100, 100, 100]',
  num rx = 0,
  num ry = 0,
  num rz = 0,
}) =>
    '"rx": {"a": 0, "k": $rx}, "ry": {"a": 0, "k": $ry}, '
    '"rz": {"a": 0, "k": $rz}, "or": $or, "p": {"a": 0, "k": $p}, '
    '"a": {"a": 0, "k": $a}, "s": {"a": 0, "k": $s}';

String _layer(
  int type,
  String transform,
  int id,
  int? parent,
  String content,
) =>
    '{"ddd": 1, "ty": $type, "nm": "Layer $id", "ind": $id, '
    '${parent == null ? '' : '"parent": $parent, '}'
    '"ks": {$transform}, "ip": 0, "op": 40, "st": 0$content}';

String _null(String transform, int id) => _layer(3, transform, id, null, '');

String _precomp(String transform, {String more = ''}) => _layer(
  0,
  transform,
  1,
  null,
  ', "refId": "precomp", "w": 200, "h": 200$more',
);

/// A mask larger than the composition.
const _mask =
    ', "hasMask": true, "masksProperties": [{"inv": false, "mode": "a", '
    '"pt": {"a": 0, "k": {"c": true, '
    '"v": [[-900, -900], [900, -900], [900, 900], [-900, 900]], '
    '"i": [[0, 0], [0, 0], [0, 0], [0, 0]], '
    '"o": [[0, 0], [0, 0], [0, 0], [0, 0]]}}, '
    '"o": {"a": 0, "k": 100}, "x": {"a": 0, "k": 0}}]';

/// A drop shadow that falls out of the composition.
const _shadow =
    ', "ef": [{"ty": 25, "nm": "Drop Shadow", "ef": ['
    '{"ty": 2, "nm": "Shadow Color", "v": {"a": 0, "k": [0, 0, 0, 1]}}, '
    '{"ty": 0, "nm": "Opacity", "v": {"a": 0, "k": 255}}, '
    '{"ty": 0, "nm": "Direction", "v": {"a": 0, "k": 180}}, '
    '{"ty": 0, "nm": "Distance", "v": {"a": 0, "k": 1000}}, '
    '{"ty": 0, "nm": "Softness", "v": {"a": 0, "k": 0}}]}]';

/// An "F", which no turn or flip leaves unchanged.
const _points = [
  [-30, -40],
  [30, -40],
  [30, -25],
  [-12, -25],
  [-12, -8],
  [15, -8],
  [15, 6],
  [-12, 6],
  [-12, 40],
  [-30, 40],
];

String _shape(String transform, {int? parent, String? group}) {
  var tangents = [
    for (var _ in _points) [0, 0],
  ];
  var shapes =
      '{"ty": "sh", "ks": {"a": 0, "k": {"c": true, '
      '"v": $_points, "i": $tangents, "o": $tangents}}}, '
      '{"ty": "fl", "c": {"a": 0, "k": [1, 0, 0, 1]}, '
      '"o": {"a": 0, "k": 100}, "r": 1}';
  if (group != null) {
    shapes = '{"ty": "gr", "it": [$shapes, {"ty": "tr", $group}]}';
  }
  return _layer(4, transform, 1, parent, ', "shapes": [$shapes]');
}

final _animatedZScale = [
  _shape(_transform(p: '[0, 0, 0]', ry: 50), parent: 2),
  _null(
    _transform(ry: 30).replaceFirst(
      '"s": {"a": 0, "k": [100, 100, 100]}',
      '"s": ${_animated({
        0: [100, 100, 100],
        40: [100, 100, 20],
      })}',
    ),
    2,
  ),
];

LottieDrawable _drawable(
  List<String> layers, {
  List<String> precomp = const [],
}) {
  return LottieDrawable(
    LottieComposition.parseJsonBytes(
      utf8.encode(
        '{"v": "5.9.0", "fr": 20, "ip": 0, "op": 40, "w": 200, "h": 200, '
        '"assets": [{"id": "precomp", "layers": $precomp}], '
        '"layers": $layers}',
      ),
    ),
  );
}

Future<Uint8List> _render(LottieDrawable drawable, int frame) {
  drawable.setProgress(frame / 40);
  return _draw(
    (canvas) => drawable.draw(canvas, const Rect.fromLTWH(0, 0, 200, 200)),
  );
}

/// The shape drawn with [matrix], instead of by an animation.
Future<Uint8List> _renderShape(List<double> matrix) {
  var [a, b, c, d, e, f] = matrix;
  var path = Path()
    ..addPolygon([
      for (var [x, y] in _points) Offset(a * x + c * y + e, b * x + d * y + f),
    ], true);
  return _draw(
    (canvas) => canvas.drawPath(path, Paint()..color = const Color(0xffff0000)),
  );
}

Future<Uint8List> _draw(void Function(Canvas) draw) async {
  var recorder = PictureRecorder();
  draw(Canvas(recorder));
  var image = await recorder.endRecording().toImage(200, 200);
  var data = await image.toByteData();
  return data!.buffer.asUint8List();
}

void _expectSameImage(Uint8List actual, Uint8List expected, {String? reason}) {
  expect(expected.any((e) => e != 0), isTrue, reason: 'something is drawn');
  var different = 0;
  for (var i = 3; i < expected.length; i += 4) {
    // Leaves room for the anti-aliasing of the edges.
    if ((actual[i] - expected[i]).abs() > 32) different++;
  }
  expect(different, 0, reason: reason);
}
