import 'dart:convert';
import 'dart:typed_data';
import 'dart:ui';

import 'package:flutter_test/flutter_test.dart';
import 'package:lottie/lottie.dart';

typedef _Json = Map<String, Object?>;

/// A counterclockwise star is the mirror image of the clockwise one that turns
/// the other way, so each one is compared with that star in a flipped group.
void main() {
  group('a trim path starts at the top and follows the direction:', () {
    for (var (direction, side) in const [(3, 20), (1, 180), (2, 180)]) {
      test('$direction', () async {
        _expectSame(
          await _draw([
            {..._square, 'd': direction},
            _trim(end: 25),
            _stroke(8),
          ]),
          await _draw([_line(side), _stroke(8)]),
        );
      });
    }

    test('none', () async {
      _expectSame(
        await _draw([_square, _trim(end: 25), _stroke(8)]),
        await _draw([_line(180), _stroke(8)]),
      );
    });
  });

  for (var (name, star) in const [
    ('a star', _Star()),
    ('a star with a round inside', _Star(innerRoundness: 60)),
    ('a star with a round outside', _Star(outerRoundness: 60)),
    ('a round star', _Star(innerRoundness: 60, outerRoundness: 60)),
    (
      'a round star that is moved and turned',
      _Star(
        center: (90, 110),
        turn: 25,
        innerRoundness: 60,
        outerRoundness: 40,
      ),
    ),
    (
      'a round star with 5.5 points',
      _Star(points: 5.5, innerRoundness: 60, outerRoundness: 60),
    ),
    ('a polygon', _Star(inner: null)),
    ('a round polygon', _Star(inner: null, outerRoundness: 60)),
    (
      'a round polygon that is moved and turned',
      _Star(inner: null, center: (90, 110), turn: 25, outerRoundness: 60),
    ),
    ('a polygon with 5.7 points', _Star(inner: null, points: 5.7)),
  ]) {
    group('$name is mirrored', () {
      for (var (paint, contents) in <(String, List<_Json> Function(_Json))>[
        ('with a fill', (star) => [star, _fill]),
        ('with a thick stroke', (star) => [star, _stroke(50)]),
        ('with dashes', (star) => [star, _dashes]),
        ('with a trim path', (star) => [star, _trim(end: 30), _stroke(8)]),
        (
          'with a trim path that has an offset',
          (star) => [star, _trim(end: 30, offset: 120), _stroke(8)],
        ),
        (
          'with individual trim paths',
          (star) => [star, _rectangle, _trim(end: 40, type: 2), _stroke(8)],
        ),
        (
          'with rounded corners',
          (star) => [star, _corners, _trim(end: 30), _stroke(8)],
        ),
        (
          'with a repeater',
          (star) => [star, _trim(end: 30), _repeater, _stroke(8)],
        ),
        ('over a rectangle', (star) => [_background, star, _fill]),
        (
          'when it is merged with a rectangle',
          (star) => [_background, star, _merge(1), _fill],
        ),
        (
          'when it is subtracted from a rectangle',
          (star) => [_background, star, _merge(3), _fill],
        ),
      ]) {
        test(paint, () async {
          _expectSame(
            await _draw(contents(star.reversed)),
            await _draw(contents(star.mirrored)),
          );
        });
      }
    });
  }

  test('a polygon makes a hole in a shape of the other direction', () async {
    Future<int> center(int ellipse, _Json polygon) async => (await _draw([
      _ellipse(ellipse),
      polygon,
      _fill,
    ]))[(100 * _size + 100) * 4 + 3];

    const polygon = _Star(inner: null);
    expect(await center(1, polygon.reversed), 0);
    expect(await center(3, polygon.clockwise), 0);
    expect(await center(1, polygon.clockwise), 255);
    expect(await center(3, polygon.reversed), 255);
  });

  // https://github.com/airbnb/lottie-android/issues/2329
  test('a round polygon ends slightly before its start', () {
    Offset lastDirection(_Json polygon) {
      var canvas = TestRecordingCanvas();
      _drawable([polygon, _fill])
        ..setProgress(0)
        ..draw(canvas, const Rect.fromLTWH(0, 0, 200, 200));
      var path =
          canvas.invocations
                  .map((recorded) => recorded.invocation)
                  .singleWhere((call) => call.memberName == #drawPath)
                  .positionalArguments
                  .first
              as Path;
      var metric = path.computeMetrics().single;
      return metric.getTangentForOffset(metric.length)!.vector;
    }

    // The curve ends horizontally, but not the line that closes the gap.
    const polygon = _Star(inner: null, outerRoundness: 1);
    var clockwise = lastDirection(polygon.clockwise);
    expect(clockwise.dx, greaterThan(0.9));
    expect(clockwise.dy, lessThan(-0.1));
    var reversed = lastDirection(polygon.reversed);
    expect(reversed.dx, closeTo(-clockwise.dx, 0.01));
    expect(reversed.dy, closeTo(clockwise.dy, 0.01));
  });

  for (var (name, star) in const [
    ('star', _Star()),
    ('polygon', _Star(inner: null)),
  ]) {
    test('an animated $name is mirrored on each frame', () async {
      _Json animated(_Json star) => {
        ...star,
        'pt': _animated(3, 8),
        'os': _animated(0, 100),
        if (star.containsKey('is')) 'is': _animated(100, 0),
      };
      List<_Json> contents(_Json star) => [star, _trim(end: 30), _stroke(8)];

      var reversed = _drawable(contents(animated(star.reversed)));
      var mirrored = _drawable(contents(_flipped(animated(star.clockwise))));
      for (var frame in const [0, 20, 10, 5, 0, 15]) {
        _expectSame(
          await _pixels(reversed, frame),
          await _pixels(mirrored, frame),
          reason: 'at frame $frame',
        );
      }
    });

    test('a delegate changes the roundness of a paused $name', () async {
      var drawable = _drawable([star.reversed, _trim(end: 30), _stroke(8)]);
      var original = await _pixels(drawable, 0);

      drawable.delegates = LottieDelegates(
        values: [
          ValueDelegate.polystarOuterRoundedness(const [
            'Layer',
            'Star',
          ], value: 80),
        ],
      );
      var round = _Star(inner: star.inner, outerRoundness: 80);
      expect(
        await _pixels(drawable, 0),
        await _draw([round.reversed, _trim(end: 30), _stroke(8)]),
      );

      drawable.delegates = null;
      expect(await _pixels(drawable, 0), original);
    });
  }
}

/// A star, or a polygon when it has no [inner] radius.
class _Star {
  final double points;
  final (double, double) center;
  final double turn;
  final double? inner;
  final double outerRoundness;
  final double innerRoundness;

  const _Star({
    this.points = 5,
    this.center = (100, 100),
    this.turn = 0,
    this.inner = 40,
    this.outerRoundness = 0,
    this.innerRoundness = 0,
  });

  _Json get clockwise => _shape(1, center, turn);

  _Json get reversed => _shape(3, center, turn);

  /// The same outline as [reversed], from a clockwise star.
  _Json get mirrored =>
      _flipped(_shape(1, (_size - center.$1, center.$2), -turn));

  _Json _shape(int direction, (double, double) center, double turn) => {
    'ty': 'sr',
    'nm': 'Star',
    'sy': inner == null ? 2 : 1,
    'd': direction,
    'pt': _fixed(points),
    'p': _fixed([center.$1, center.$2]),
    'r': _fixed(turn),
    'or': _fixed(80),
    'os': _fixed(outerRoundness),
    if (inner case var inner?) ...{
      'ir': _fixed(inner),
      'is': _fixed(innerRoundness),
    },
  };
}

/// A diamond: its corners are at the top, the right, the bottom and the left.
final _square = {
  'ty': 'sr',
  'nm': 'Star',
  'sy': 2,
  'pt': _fixed(4),
  'p': _fixed([100, 100]),
  'r': _fixed(0),
  'or': _fixed(80),
  'os': _fixed(0),
};

/// From the top of [_square] to its left or right corner.
_Json _line(num x) => {
  'ty': 'sh',
  'ks': _fixed({
    'c': false,
    'v': [
      [100, 20],
      [x, 100],
    ],
    'i': List.filled(2, [0, 0]),
    'o': List.filled(2, [0, 0]),
  }),
};

_Json _flipped(_Json shape) => {
  'ty': 'gr',
  'it': [
    shape,
    {
      ..._transform,
      'p': _fixed([_size, 0]),
      's': _fixed([-100, 100]),
    },
  ],
};

_Json _fixed(Object value) => {'a': 0, 'k': value};

_Json _animated(double from, double to) => {
  'a': 1,
  'k': [
    {
      't': 0,
      's': [from],
      'o': {'x': 0, 'y': 0},
      'i': {'x': 1, 'y': 1},
    },
    {
      't': 20,
      's': [to],
    },
  ],
};

final _corners = {'ty': 'rd', 'r': _fixed(15)};

final _fill = {
  'ty': 'fl',
  'c': _fixed([1, 0, 0, 1]),
  'o': _fixed(100),
  'r': 1,
};

_Json _stroke(double width) => {
  'ty': 'st',
  'c': _fixed([1, 0, 0, 1]),
  'o': _fixed(100),
  'w': _fixed(width),
  'lc': 1,
  'lj': 1,
  'ml': 4,
};

final _dashes = {
  ..._stroke(8),
  'd': [
    {'n': 'd', 'v': _fixed(24)},
    {'n': 'g', 'v': _fixed(14)},
    {'n': 'o', 'v': _fixed(0)},
  ],
};

/// Simultaneous (1) or individual (2) trim paths.
_Json _trim({required double end, double offset = 0, int type = 1}) => {
  'ty': 'tm',
  's': _fixed(0),
  'e': _fixed(end),
  'o': _fixed(offset),
  'm': type,
};

_Json _merge(int mode) => {'ty': 'mm', 'mm': mode};

final _rectangle = {
  'ty': 'rc',
  'p': _fixed([170, 170]),
  's': _fixed([40, 40]),
  'r': _fixed(0),
};

final _background = {
  'ty': 'rc',
  'p': _fixed([100, 100]),
  's': _fixed([190, 190]),
  'r': _fixed(0),
};

_Json _ellipse(int direction) => {
  'ty': 'el',
  'd': direction,
  'p': _fixed([100, 100]),
  's': _fixed([190, 190]),
};

final _repeater = {
  'ty': 'rp',
  'c': _fixed(2),
  'o': _fixed(0),
  'm': 1,
  'tr': {
    ..._transform,
    'p': _fixed([20, 30]),
    'so': _fixed(100),
    'eo': _fixed(100),
  },
};

final _transform = {
  'ty': 'tr',
  'p': _fixed([0, 0]),
  'a': _fixed([0, 0]),
  's': _fixed([100, 100]),
  'r': _fixed(0),
  'o': _fixed(100),
};

LottieDrawable _drawable(List<_Json> shapes) => LottieDrawable(
  LottieComposition.parseJsonBytes(
    utf8.encode(
      jsonEncode({
        'v': '5.7.0',
        'fr': 10,
        'ip': 0,
        'op': 40,
        'w': _size,
        'h': _size,
        'layers': [
          {
            'ty': 4,
            'nm': 'Layer',
            'ind': 1,
            'ip': 0,
            'op': 40,
            'st': 0,
            'ks': <String, Object?>{},
            'shapes': shapes,
          },
        ],
      }),
    ),
  ),
  enableMergePaths: true,
);

Future<Uint8List> _draw(List<_Json> shapes) => _pixels(_drawable(shapes), 0);

const _size = 200;

Future<Uint8List> _pixels(LottieDrawable drawable, int frame) async {
  var recorder = PictureRecorder();
  drawable
    ..setProgress(drawable.composition.progressOfFrame(frame.toDouble()))
    ..draw(
      Canvas(recorder),
      Rect.fromLTWH(0, 0, _size.toDouble(), _size.toDouble()),
    );
  var image = await recorder.endRecording().toImage(_size, _size);
  return (await image.toByteData())!.buffer.asUint8List();
}

/// The same image, except for the rounding of the positions on its edges.
void _expectSame(Uint8List actual, Uint8List expected, {String? reason}) {
  expect(actual, contains(255), reason: 'something is drawn');

  var different = 0;
  for (var i = 3; i < actual.length; i += 4) {
    if ((actual[i] - expected[i]).abs() > 32) different++;
  }
  expect(different, 0, reason: reason);
}
