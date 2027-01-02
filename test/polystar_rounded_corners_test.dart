import 'dart:convert';
import 'dart:math';
import 'dart:typed_data';
import 'dart:ui';

import 'package:flutter_test/flutter_test.dart';
import 'package:lottie/lottie.dart';

typedef _Json = Map<String, Object?>;

/// The rounded corners already worked on a path, so each star is compared with
/// the path that has the same corners.
void main() {
  group('the corners are rounded:', () {
    for (var (name, star) in const [
      ('a star', _Star()),
      ('a reversed star', _Star(reversed: true)),
      ('a star that is moved and turned', _Star(center: (90, 110), turn: 25)),
      ('a star with 5.5 points', _Star(points: 5.5)),
      ('a star with a round inside', _Star(innerRoundness: 60)),
      ('a star with a round outside', _Star(outerRoundness: 60)),
      (
        'a reversed star with a round inside',
        _Star(innerRoundness: 60, reversed: true),
      ),
      ('a polygon', _Star(inner: null)),
      ('a reversed polygon', _Star(inner: null, reversed: true)),
      (
        'a polygon that is moved and turned',
        _Star(inner: null, center: (90, 110), turn: 25),
      ),
      ('a polygon with 5.7 points', _Star(inner: null, points: 5.7)),
    ]) {
      test(name, () async {
        var rounded = await _draw([star.shape, _corners(15), _fill]);
        _expectSame(
          rounded,
          await _draw([star.path, _corners(15), _fill]),
          reason: 'as a path',
        );
        _expectDifferent(rounded, await _draw([star.shape, _fill]));
      });
    }
  });

  group('nothing changes without a sharp corner:', () {
    for (var (name, star) in const [
      ('a round star', _Star(innerRoundness: 60, outerRoundness: 60)),
      ('a round polygon', _Star(inner: null, outerRoundness: 60)),
    ]) {
      test(name, () async {
        expect(
          await _draw([star.shape, _corners(15), _stroke(20)]),
          await _draw([star.shape, _stroke(20)]),
        );
      });
    }
  });

  for (var (name, star) in const [
    ('star', _Star()),
    ('polygon', _Star(inner: null)),
  ]) {
    test('a radius of 0 leaves a $name as it is', () async {
      expect(
        await _draw([star.shape, _corners(0), _stroke(20)]),
        await _draw([star.shape, _stroke(20)]),
      );
    });

    test('a radius longer than the sides of a $name', () async {
      _expectSame(
        await _draw([star.shape, _corners(500), _fill]),
        await _draw([star.path, _corners(500), _fill]),
      );
    });

    test('a $name without any point is not drawn', () async {
      var empty = _Star(inner: star.inner, points: 0);
      expect(await _draw([empty.shape, _corners(15), _fill]), everyElement(0));
    });

    test('a $name follows an animated radius', () async {
      var drawable = _drawable([
        star.shape,
        {'ty': 'rd', 'nm': 'Corners', 'r': _animated(0, 40)},
        _fill,
      ]);
      for (var frame in const [0, 20, 10, 5, 0, 15]) {
        _expectSame(
          await _pixels(drawable, frame),
          await _draw([star.path, _corners(40 * frame / 20), _fill]),
          reason: 'at frame $frame',
        );
      }
    });

    test('an animated $name keeps its corners rounded', () async {
      var drawable = _drawable([
        {
          ...star.shape,
          'p': _animated([80, 80], [120, 110]),
          'r': _animated(0, 90),
          'or': _animated(60, 80),
          if (star.inner != null) 'ir': _animated(20, 60),
        },
        _corners(15),
        _fill,
      ]);
      for (var frame in const [0, 20, 10, 5, 0, 15]) {
        var progress = frame / 20;
        var still = _Star(
          center: (80 + 40 * progress, 80 + 30 * progress),
          turn: 90 * progress,
          outer: 60 + 20 * progress,
          inner: star.inner == null ? null : 20 + 40 * progress,
        );
        _expectSame(
          await _pixels(drawable, frame),
          await _draw([still.path, _corners(15), _fill]),
          reason: 'at frame $frame',
        );
      }
    });

    group('a $name with rounded corners', () {
      for (var (name, contents) in <(String, List<_Json> Function(_Json))>[
        ('a stroke', (star) => [star, _corners(15), _stroke(14)]),
        ('trim paths', (star) => [star, _corners(15), _trim(1), _stroke(8)]),
        (
          'individual trim paths',
          (star) => [star, _small, _corners(15), _trim(2), _stroke(8)],
        ),
        ('a repeater', (star) => [star, _corners(15), _repeater, _fill]),
        (
          'a group',
          (star) => [
            _group([star]),
            _corners(15),
            _fill,
          ],
        ),
        ('a fill before them', (star) => [star, _fill, _corners(15)]),
        ('two of them', (star) => [star, _corners(20), _corners(5), _fill]),
        (
          'two of them, the first one without a radius',
          (star) => [star, _corners(0), _corners(15), _fill],
        ),
        (
          'a rectangle and a path',
          (star) => [star, _rectangle, _small, _corners(15), _fill],
        ),
        (
          'merge paths',
          (star) => [star, _corners(15), _rectangle, _subtract, _fill],
        ),
      ]) {
        test('and $name', () async {
          var drawn = await _draw(contents(star.shape));
          _expectSame(drawn, await _draw(contents(star.path)));
          _expectDifferent(
            drawn,
            await _draw([
              for (var content in contents(star.shape))
                if (content['ty'] != 'rd') content,
            ]),
          );
        });
      }
    });
  }

  group('a delegate changes a star while it is paused:', () {
    for (var (name, delegate, star) in [
      (
        'points',
        ValueDelegate.polystarPoints(const ['Layer', 'Star'], value: 7),
        const _Star(points: 7),
      ),
      (
        'rotation',
        ValueDelegate.polystarRotation(const ['Layer', 'Star'], value: 30),
        const _Star(turn: 30),
      ),
      (
        'outer radius',
        ValueDelegate.polystarOuterRadius(const ['Layer', 'Star'], value: 60),
        const _Star(outer: 60),
      ),
      (
        'inner radius',
        ValueDelegate.polystarInnerRadius(const ['Layer', 'Star'], value: 60),
        const _Star(inner: 60),
      ),
      (
        'outer roundness',
        ValueDelegate.polystarOuterRoundedness(const [
          'Layer',
          'Star',
        ], value: 80),
        const _Star(outerRoundness: 80),
      ),
      (
        'inner roundness',
        ValueDelegate.polystarInnerRoundedness(const [
          'Layer',
          'Star',
        ], value: 80),
        const _Star(innerRoundness: 80),
      ),
      (
        'position',
        ValueDelegate.position(const [
          'Layer',
          'Star',
        ], value: const Offset(80, 120)),
        const _Star(center: (80, 120)),
      ),
    ]) {
      test(name, () async {
        var drawable = _drawable([const _Star().shape, _corners(15), _fill]);
        var original = await _pixels(drawable, 0);

        drawable.delegates = LottieDelegates(values: [delegate]);
        var changed = await _pixels(drawable, 0);
        _expectSame(changed, await _draw([star.path, _corners(15), _fill]));

        drawable.delegates = null;
        expect(await _pixels(drawable, 0), original);

        var fresh = _drawable([const _Star().shape, _corners(15), _fill])
          ..delegates = LottieDelegates(values: [delegate]);
        expect(await _pixels(fresh, 0), changed);
      });
    }
  });
}

/// A star, or a polygon when it has no [inner] radius.
class _Star {
  final double points;
  final (double, double) center;
  final double turn;
  final double outer;
  final double? inner;
  final double outerRoundness;
  final double innerRoundness;
  final bool reversed;

  const _Star({
    this.points = 5,
    this.center = (100, 100),
    this.turn = 0,
    this.outer = 85,
    this.inner = 40,
    this.outerRoundness = 0,
    this.innerRoundness = 0,
    this.reversed = false,
  });

  _Json get shape => {
    'ty': 'sr',
    'nm': 'Star',
    'sy': inner == null ? 2 : 1,
    'd': reversed ? 3 : 1,
    'pt': _fixed(points),
    'p': _fixed([center.$1, center.$2]),
    'r': _fixed(turn),
    'or': _fixed(outer),
    'os': _fixed(outerRoundness),
    if (inner case var inner?) ...{
      'ir': _fixed(inner),
      'is': _fixed(innerRoundness),
    },
  };

  /// The same outline as [shape]: each corner is an angle in degrees from the
  /// top, a radius and a roundness.
  _Json get path {
    var inner = this.inner;
    var corners = <(double, double, double)>[];
    if (inner == null) {
      for (var i = 0; i < points.floor(); i++) {
        corners.add((360 / points.floor() * i, outer, outerRoundness));
      }
    } else {
      var half = 180 / points;
      var partial = points - points.floor();
      if (partial > 0) {
        // The shorter point comes first.
        var start = half * (1 - partial);
        corners
          ..add((start, inner + partial * (outer - inner), outerRoundness))
          ..add((start + half * partial, inner, innerRoundness));
        for (var i = 0; i < points.floor(); i++) {
          var angle = start + half * partial + half * (2 * i + 1);
          corners
            ..add((angle, outer, outerRoundness))
            ..add((angle + half, inner, innerRoundness));
        }
      } else {
        for (var i = 0; i < points; i++) {
          corners
            ..add((half * 2 * i, outer, outerRoundness))
            ..add((half * (2 * i + 1), inner, innerRoundness));
        }
      }
    }

    var vertices = <List<double>>[];
    var tangents = <List<double>>[];
    for (var (angle, radius, roundness) in corners) {
      var direction = reversed ? -1 : 1;
      var radians = (turn + angle * direction - 90) * pi / 180;
      var length = radius * roundness / 100 * 0.47829 * direction;
      vertices.add([
        center.$1 + radius * cos(radians),
        center.$2 + radius * sin(radians),
      ]);
      tangents.add(
        length == 0
            ? const [0, 0]
            : [-length * sin(radians), length * cos(radians)],
      );
    }
    return {
      'ty': 'sh',
      'nm': 'Star',
      'ks': _fixed({
        'c': true,
        'v': vertices,
        'i': [
          for (var [x, y] in tangents) [-x, -y],
        ],
        'o': tangents,
      }),
    };
  }
}

_Json _fixed(Object value) => {'a': 0, 'k': value};

_Json _animated(Object from, Object to) => {
  'a': 1,
  'k': [
    {
      't': 0,
      's': from is List ? from : [from],
      'o': {'x': 0, 'y': 0},
      'i': {'x': 1, 'y': 1},
    },
    {
      't': 20,
      's': to is List ? to : [to],
    },
  ],
};

_Json _corners(double radius) => {
  'ty': 'rd',
  'nm': 'Corners',
  'r': _fixed(radius),
};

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

/// Simultaneous (1) or individual (2) trim paths.
_Json _trim(int type) => {
  'ty': 'tm',
  's': _fixed(10),
  'e': _fixed(60),
  'o': _fixed(0),
  'm': type,
};

const _subtract = {'ty': 'mm', 'mm': 3};

final _rectangle = {
  'ty': 'rc',
  'p': _fixed([30, 170]),
  's': _fixed([40, 40]),
  'r': _fixed(0),
};

final _small = {
  'ty': 'sh',
  'ks': _fixed({
    'c': true,
    'v': [
      [170, 150],
      [190, 190],
      [150, 190],
    ],
    'i': List.filled(3, [0, 0]),
    'o': List.filled(3, [0, 0]),
  }),
};

final _repeater = {
  'ty': 'rp',
  'c': _fixed(2),
  'o': _fixed(0),
  'm': 1,
  'tr': {..._transform, 'so': _fixed(100), 'eo': _fixed(100)},
};

final _transform = {
  'ty': 'tr',
  'p': _fixed([30, 40]),
  'a': _fixed([0, 0]),
  's': _fixed([100, 100]),
  'r': _fixed(0),
  'o': _fixed(100),
};

_Json _group(List<_Json> contents) => {
  'ty': 'gr',
  'it': [...contents, _transform],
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

/// The number of pixels whose opacity differs by more than [threshold].
int _differences(Uint8List a, Uint8List b, int threshold) {
  var count = 0;
  for (var i = 3; i < a.length; i += 4) {
    if ((a[i] - b[i]).abs() > threshold) count++;
  }
  return count;
}

/// The same image, except for the rounding of the positions on its edges.
void _expectSame(Uint8List actual, Uint8List expected, {String? reason}) {
  expect(_differences(actual, expected, 0), lessThan(40), reason: reason);
  expect(_differences(actual, expected, 8), 0, reason: reason);
}

void _expectDifferent(Uint8List a, Uint8List b) {
  expect(_differences(a, b, 64), greaterThan(100));
}
