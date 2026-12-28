import 'dart:convert';
import 'dart:typed_data';
import 'dart:ui';

import 'package:flutter_test/flutter_test.dart';
import 'package:lottie/lottie.dart';

void main() {
  // The matrices [a, b, c, d, e, f] are the ones lottie-web 5.13.0 gives to the
  // shape, by frame.
  const skews = [
    (
      'along the X axis',
      '"sk": {"a": 0, "k": 20}, "sa": {"a": 0, "k": 0}',
      {
        0: [1.0, 0.0, -0.364, 1.0, 100.0, 100.0],
      },
    ),
    // lottie-web can't play it: the matrix is the one of lottie-android.
    (
      'without an axis',
      '"sk": {"a": 0, "k": 20}',
      {
        0: [1.0, 0.0, -0.364, 1.0, 100.0, 100.0],
      },
    ),
    (
      'along another axis',
      '"sk": {"a": 0, "k": 20}, "sa": {"a": 0, "k": 30}',
      {
        0: [0.8424, 0.091, -0.273, 1.1576, 100.0, 100.0],
      },
    ),
    (
      'with a negative value',
      '"sk": {"a": 0, "k": -35}, "sa": {"a": 0, "k": 110}',
      {
        0: [0.775, -0.6183, 0.0819, 1.225, 100.0, 100.0],
      },
    ),
    (
      'with an animated value',
      '"sk": {"a": 1, "k": [{"t": 0, "s": [10], $_linear}, '
          '{"t": 40, "s": [-40], $_linear}]}, "sa": {"a": 0, "k": 30}',
      {
        0: [0.9236, 0.0441, -0.1322, 1.0764, 100.0, 100.0],
        10: [1.0189, -0.0109, 0.0327, 0.9811, 100.0, 100.0],
        30: [1.2254, -0.1301, 0.3904, 0.7746, 100.0, 100.0],
      },
    ),
    (
      'with an animated axis',
      '"sk": {"a": 0, "k": 30}, "sa": {"a": 1, "k": '
          '[{"t": 0, "s": [0], $_linear}, {"t": 40, "s": [120], $_linear}]}',
      {
        0: [1.0, 0.0, -0.5774, 1.0, 100.0, 100.0],
        10: [0.75, 0.1443, -0.433, 1.25, 100.0, 100.0],
        30: [1.0, 0.5774, 0.0, 1.0, 100.0, 100.0],
      },
    ),
  ];
  const combined = [0.87, 0.5262, 0.5156, -0.6536, 85.618, 102.5224];

  for (var (target, layer) in [
    ('layer', (String transform) => _shape(transform)),
    (
      'group',
      (String transform) => _shape(_transform(p: '[0, 0]'), group: transform),
    ),
  ]) {
    group('A skewed $target is drawn like lottie-web:', () {
      for (var (name, skew, matrices) in skews) {
        test(name, () async {
          var drawable = _drawable([layer(_transform(more: skew))]);
          for (var MapEntry(key: frame, value: matrix) in matrices.entries) {
            await _expectMatrix(drawable, matrix, frame: frame);
          }
        });
      }

      test('with a position, an anchor, a scale and a rotation', () async {
        await _expectMatrix(
          _drawable([layer(_combined(sk: 20, sa: 30))]),
          combined,
        );
      });

      test('with the skew of delegates', () async {
        var keyPath = ['Layer 1', if (target == 'group') 'Group'];
        await _expectMatrix(
          _drawable(
            [layer(_combined(sk: 0, sa: 0))],
            delegates: [
              ValueDelegate.transformSkew(keyPath, value: 20),
              ValueDelegate.transformSkewAngle(keyPath, value: 30),
            ],
          ),
          combined,
        );
      });
    });
  }

  test('A skewed group in a skewed layer is drawn like lottie-web', () async {
    await _expectMatrix(
      _drawable([
        _shape(
          _transform(more: _skew(20, 30)),
          group: _transform(p: '[0, 0]', r: 40, more: _skew(-15, 70)),
        ),
      ]),
      [0.6879, 0.6879, -0.6712, 0.7825, 100, 100],
    );
  });

  test('The child of a skewed layer is drawn like lottie-web', () async {
    await _expectMatrix(
      _drawable([
        _shape(_transform(p: '[10, 5]', r: 30), parent: 2),
        _layer(3, _transform(s: '[80, 110]', more: _skew(25, 50)), 2, ''),
      ]),
      [0.4278, 0.8659, -0.4917, 1.0619, 105.1034, 108.952],
    );
  });

  test('A skewed 3D layer is drawn like lottie-web', () async {
    await _expectMatrix(
      _drawable([
        _shape(
          _transform(
            r: 25,
            more:
                '"rx": {"a": 0, "k": 0}, "ry": {"a": 0, "k": 40}, '
                '${_skew(20, 30)}',
          ),
        ),
      ]),
      [0.5554, 0.4385, -0.5643, 0.9338, 100, 100],
    );
  });
}

const _linear = '"o": {"x": [0], "y": [0]}, "i": {"x": [1], "y": [1]}';

String _skew(num sk, num sa) =>
    '"sk": {"a": 0, "k": $sk}, "sa": {"a": 0, "k": $sa}';

String _combined({required num sk, required num sa}) => _transform(
  p: '[90, 110]',
  a: '[8, -5]',
  s: '[120, -70]',
  r: 25,
  more: _skew(sk, sa),
);

String _transform({
  String p = '[100, 100]',
  String a = '[0, 0]',
  String s = '[100, 100]',
  num r = 0,
  String? more,
}) =>
    '"p": {"a": 0, "k": $p}, "a": {"a": 0, "k": $a}, '
    '"s": {"a": 0, "k": $s}, "r": {"a": 0, "k": $r}'
    '${more == null ? '' : ', $more'}';

String _layer(int type, String transform, int id, String content) =>
    '{"ty": $type, "nm": "Layer $id", "ind": $id, "ks": {$transform}, '
    '"ip": 0, "op": 40, "st": 0$content}';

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
    shapes =
        '{"ty": "gr", "nm": "Group", "it": [$shapes, {"ty": "tr", $group}]}';
  }
  return _layer(
    4,
    transform,
    1,
    '${parent == null ? '' : ', "parent": $parent'}, "shapes": [$shapes]',
  );
}

LottieDrawable _drawable(
  List<String> layers, {
  List<ValueDelegate>? delegates,
}) {
  return LottieDrawable(
    LottieComposition.parseJsonBytes(
      utf8.encode(
        '{"v": "5.9.0", "fr": 20, "ip": 0, "op": 40, "w": 200, "h": 200, '
        '"layers": $layers}',
      ),
    ),
    delegates: LottieDelegates(values: delegates),
  );
}

/// Expects the shape to be drawn with [matrix].
Future<void> _expectMatrix(
  LottieDrawable drawable,
  List<double> matrix, {
  int frame = 0,
}) async {
  drawable.setProgress(frame / 40);
  var actual = await _draw(
    (canvas) => drawable.draw(canvas, const Rect.fromLTWH(0, 0, 200, 200)),
  );

  var [a, b, c, d, e, f] = matrix;
  var path = Path()
    ..addPolygon([
      for (var [x, y] in _points) Offset(a * x + c * y + e, b * x + d * y + f),
    ], true);
  var expected = await _draw(
    (canvas) => canvas.drawPath(path, Paint()..color = const Color(0xffff0000)),
  );

  expect(expected.any((e) => e != 0), isTrue, reason: 'something is drawn');
  var different = 0;
  for (var i = 3; i < expected.length; i += 4) {
    // Leaves room for the anti-aliasing of the edges.
    if ((actual[i] - expected[i]).abs() > 32) different++;
  }
  expect(different, 0, reason: 'frame $frame');
}

Future<Uint8List> _draw(void Function(Canvas) draw) async {
  var recorder = PictureRecorder();
  draw(Canvas(recorder));
  var image = await recorder.endRecording().toImage(200, 200);
  var data = await image.toByteData();
  return data!.buffer.asUint8List();
}
