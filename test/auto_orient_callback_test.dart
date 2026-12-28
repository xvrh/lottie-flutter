import 'dart:convert';
import 'dart:math';
import 'dart:typed_data';
import 'dart:ui';

import 'package:flutter/animation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lottie/lottie.dart';
import 'package:lottie/src/model/key_path.dart';
import 'package:lottie/src/model/layer/base_layer.dart';

const _frameCount = 40;
const _durationFrames = _frameCount - 0.01;

typedef _Motion = Offset Function(double progress);

/// A quarter of a circle, that starts upwards.
final _curve =
    (Path()
          ..moveTo(20, 80)
          ..cubicTo(20, 47, 47, 20, 80, 20))
        .computeMetrics()
        .single;

Offset _onCurve(double progress) =>
    _curve.getTangentForOffset(progress * _curve.length)!.position;

final _motions = <String, _Motion>{
  'on a curve': (progress) => _onCurve(progress.clamp(0, 1)),
  'eased by a Curve': (progress) =>
      _onCurve(Curves.easeInOut.transform(progress.clamp(0, 1))),
};

final _unboundedMotions = <String, _Motion>{
  'that goes on out of 0-1': (progress) =>
      const Offset(50, 50) + Offset.fromDirection(pi + 2 * pi * progress, 30),
};

final _positions = <String, Object?>{
  'missing': null,
  'fixed and split': _split(_fixed(50), _fixed(50)),
  'animated and split': _split(_animated([10], [90]), _animated([90], [10])),
};

/// [_fixed] at the origin would be the same as a missing position.
final _fixedPosition = _fixed([50, 50]);

final _wrappers = <String, Map<String, Object?>?>{
  'a composition': null,
  'a pre-composition that starts later': {'st': 5, 'ip': 5},
  'a pre-composition that starts before': {'st': -5},
  'a slower pre-composition': {'sr': 2},
  'a faster pre-composition': {'sr': 0.5},
};

final _unboundedWrappers = <String, Map<String, Object?>?>{
  'a pre-composition shown before its start': {'st': 5},
};

void main() {
  for (var MapEntry(key: position, value: json) in _positions.entries) {
    group('The callback of a $position position', () {
      // The progress of a split position is not clamped to its keyframes.
      var isClamped = json == null;
      for (var MapEntry(key: name, value: motion) in {
        ..._motions,
        if (isClamped) ..._unboundedMotions,
      }.entries) {
        for (var MapEntry(key: place, value: wrapper) in {
          ..._wrappers,
          if (isClamped) ..._unboundedWrappers,
        }.entries) {
          test('orients a layer $name in $place', () async {
            var delegate = _callback(motion, wrapper);
            await _expectSameFrames(
              _Player(json, delegate, wrapper),
              _Player(_fixedPosition, delegate, wrapper),
            );
          });
        }

        test('orients a layer $name from the first frame drawn', () {
          for (var frame = 0; frame < _frameCount; frame++) {
            expect(
              _Player(json, _callback(motion)).angleAt(frame),
              _closeToAngle(
                _Player(_fixedPosition, _callback(motion)).angleAt(frame),
              ),
              reason: 'frame $frame',
            );
          }
        });
      }

      // A split position always notifies: its callback isn't compared first.
      var expectedCalls = json == null ? 7 : 4;
      test('is called $expectedCalls times on each frame', () async {
        var calls = 0;
        var delegate = _callback((progress) {
          calls++;
          return _onCurve(progress.clamp(0, 1));
        });
        for (var (player, expected) in [
          (_Player(json, delegate), expectedCalls),
          (_Player(_fixedPosition, delegate), 7),
        ]) {
          await player.pixelsAt(10);
          calls = 0;
          await player.pixelsAt(11);
          expect(calls, expected);
        }
      });
    });
  }

  test('A callback orients a layer like the same animated position', () async {
    var animated = {
      'a': 1,
      'k': [
        {
          't': 0,
          's': [20, 80],
          'to': [0, -33],
          'ti': [-33, 0],
          'o': {'x': 0.33, 'y': 0.33},
          'i': {'x': 0.67, 'y': 0.67},
        },
        {
          't': _frameCount,
          's': [80, 20],
        },
      ],
    };
    Offset motion(double progress) =>
        _onCurve((progress * _durationFrames / _frameCount).clamp(0, 1));

    for (var json in _positions.values) {
      await _expectSameFrames(
        _Player(json, _callback(motion)),
        _Player(animated),
      );
    }
  });

  for (var type in ['cycle', 'pingpong', 'offset']) {
    test('A callback keeps the direction of a split $type loop', () async {
      Object loop(Object start, Object end) => {
        'a': 1,
        'k': [
          {
            't': 0,
            's': start,
            'o': {'x': 0.33, 'y': 0.33},
            'i': {'x': 0.67, 'y': 0.67},
          },
          {'t': 10, 's': end},
        ],
        'x': "var \$bm_rt;\n\$bm_rt = loopOut('$type');",
      };

      await _expectSameFrames(
        _Player(
          _split(loop([10], [30]), loop([20], [30])),
          ValueDelegate.transformPosition([
            'Layer',
          ], callback: (info) => info.startValue!),
        ),
        _Player(loop([10, 20], [30, 30])),
      );
    });
  }

  test('The direction follows the delegate as it changes', () {
    var split = _positions['animated and split'];
    var callback = _callback(_motions['eased by a Curve']!);
    var relative = ValueDelegate.transformPosition([
      'Layer',
    ], relative: const Offset(9, 4));
    var value = ValueDelegate.transformPosition([
      'Layer',
    ], value: const Offset(30, 60));

    var player = _Player(split);
    for (var (delegate, expected) in [
      (callback, _Player(_fixedPosition, callback)),
      (relative, _Player(split)),
      (callback, _Player(_fixedPosition, callback)),
      (value, _Player(_fixedPosition)),
      (null, _Player(split)),
    ]) {
      player.drawable.delegates = LottieDelegates(values: [?delegate]);
      for (var frame = 0; frame < _frameCount; frame++) {
        expect(
          player.angleAt(frame),
          _closeToAngle(expected.angleAt(frame)),
          reason: 'frame $frame',
        );
      }
    }
  });
}

ValueDelegate<Offset> _callback(
  _Motion motion, [
  Map<String, Object?>? wrapper,
]) => ValueDelegate.transformPosition([
  if (wrapper != null) 'Pre-composition',
  'Layer',
], callback: (info) => motion(info.overallProgress));

Object _fixed(Object value) => {'a': 0, 'k': value};

Object _split(Object x, Object y) => {'s': true, 'x': x, 'y': y};

/// Not a straight line when x and y start at different frames.
Object _animated(List<num> start, List<num> end) => {
  'a': 1,
  'k': [
    {
      't': start.first < end.first ? 0 : 10,
      's': start,
      'o': {'x': 0.8, 'y': 0},
      'i': {'x': 0.2, 'y': 1},
    },
    {'t': 35, 's': end},
  ],
};

/// Draws an auto-oriented layer at [position], in a pre-composition with the
/// properties of [wrapper] if there is one.
class _Player {
  _Player(
    Object? position, [
    ValueDelegate<Offset>? delegate,
    Map<String, Object?>? wrapper,
  ]) : drawable = LottieDrawable(
         LottieComposition.parseJsonBytes(
           utf8.encode(jsonEncode(_file(position, wrapper))),
         ),
         delegates: LottieDelegates(values: [?delegate]),
       ),
       _keyPath = KeyPath([if (wrapper != null) 'Pre-composition', 'Layer']);

  final LottieDrawable drawable;
  final KeyPath _keyPath;

  double angleAt(int frame) {
    drawable.setProgress(frame / _durationFrames);
    var resolved = <KeyPath>[];
    drawable.compositionLayer.resolveKeyPath(
      _keyPath,
      0,
      resolved,
      KeyPath([]),
    );
    var layer = resolved.single.resolvedElement! as BaseLayer;
    var matrix = layer.transform.getMatrix().storage;
    return atan2(matrix[1], matrix[0]);
  }

  Future<Uint8List> pixelsAt(int frame) async {
    drawable.setProgress(frame / _durationFrames);
    var recorder = PictureRecorder();
    drawable.draw(Canvas(recorder), const Rect.fromLTWH(0, 0, 100, 100));
    var picture = recorder.endRecording();
    var image = await picture.toImage(100, 100);
    picture.dispose();
    var pixels = (await image.toByteData())!;
    image.dispose();
    return pixels.buffer.asUint8List();
  }

  static Object _file(Object? position, Map<String, Object?>? wrapper) {
    var layers = [
      {
        'ty': 4,
        'nm': 'Layer',
        'ind': 1,
        'ip': 0,
        'op': _frameCount,
        'ao': 1,
        'ks': {'p': ?position},
        'shapes': [
          {
            'ty': 'rc',
            'p': _fixed([0, 0]),
            's': _fixed([30, 6]),
            'r': _fixed(0),
          },
          {
            'ty': 'fl',
            'c': _fixed([1, 0, 0, 1]),
            'o': _fixed(100),
          },
        ],
      },
    ];
    return {
      'v': '5.7.4',
      'fr': 10,
      'ip': 0,
      'op': _frameCount,
      'w': 100,
      'h': 100,
      if (wrapper != null)
        'assets': [
          {'id': 'asset', 'layers': layers},
        ],
      'layers': wrapper == null
          ? layers
          : [
              {
                'ty': 0,
                'nm': 'Pre-composition',
                'refId': 'asset',
                'w': 100,
                'h': 100,
                'ip': 0,
                'op': _frameCount,
                'ks': <String, Object>{},
                ...wrapper,
              },
            ],
    };
  }
}

/// [angle] in radians, or the same direction a turn further.
Matcher _closeToAngle(double angle) => predicate<double>(
  (actual) => cos(actual - angle) > cos(0.002),
  'an angle close to $angle',
);

Future<void> _expectSameFrames(_Player actual, _Player expected) async {
  var drawnFrames = 0;
  for (var frame = 0; frame < _frameCount; frame++) {
    var pixels = await actual.pixelsAt(frame);
    var expectedPixels = await expected.pixelsAt(frame);
    var difference = 0;
    for (var i = 0; i < pixels.length; i++) {
      difference = max(difference, (pixels[i] - expectedPixels[i]).abs());
    }
    expect(difference, lessThanOrEqualTo(4), reason: 'frame $frame');

    // The layer of a pre-composition may not have started, or be over.
    if (expectedPixels.every((byte) => byte == 0)) continue;
    drawnFrames++;
    expect(
      actual.angleAt(frame),
      _closeToAngle(expected.angleAt(frame)),
      reason: 'frame $frame',
    );
  }
  expect(drawnFrames, greaterThan(_frameCount ~/ 3));
}
