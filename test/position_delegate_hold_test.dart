import 'dart:convert';
import 'dart:typed_data';
import 'dart:ui';

import 'package:flutter_test/flutter_test.dart';
import 'package:lottie/lottie.dart';
import 'package:lottie/src/value/lottie_frame_info.dart';

const _ease = {
  'o': {'x': 0.4, 'y': 0},
  'i': {'x': 0.6, 'y': 1},
};
const _hold = {'h': 1};

/// Holds 10 until the frame 10, moves from 20 to 40 until 20, and waits there
/// between two equal values until 30.
final _pauses = _animated([
  (0, 10, _hold),
  (10, 20, _ease),
  (20, 40, _ease),
  (30, 40, null),
]);

/// Moves from 10 to 30 until the frame 10, holds until 20, and is on 50 from
/// there: the last keyframe has no end frame.
final _lastAfterHold = _animated([
  (0, 10, _ease),
  (10, 30, _hold),
  (20, 50, null),
]);

final _single = _animated([(5, 30, _ease)]);

/// Holds 0 until the frame 5 and moves from 10 to 20 until 10, 20 further each
/// time.
final _loop = _animated([
  (0, 0, _hold),
  (5, 10, _ease),
  (10, 20, null),
], expression: r"var $bm_rt; $bm_rt = loopOut('offset');");

void main() {
  for (var (target, keyPath) in const [
    ('layer', ['Layer']),
    ('group', ['Layer', 'Group']),
  ]) {
    LottieComposition composition(Object position) => target == 'layer'
        ? _composition(layerPosition: position)
        : _composition(groupPosition: position);

    group('The position of a $target', () {
      test('is the value of the delegate while it does not move', () async {
        var delegate = ValueDelegate.transformPosition(
          keyPath,
          value: const Offset(60, 0),
        );

        expect(
          await _positions(composition(_pauses), [delegate], [0, 5, 15, 25]),
          [60, 60, 60, 60],
        );
        expect(
          await _positions(composition(_pauses), [delegate], [30, 35, 39]),
          [60, 60, 60],
          reason: 'after the last keyframe',
        );
        expect(
          await _positions(
            composition(_lastAfterHold),
            [delegate],
            [15, 20, 35],
          ),
          [60, 60, 60],
          reason: 'on a last keyframe without an end frame',
        );
        expect(await _positions(composition(_single), [delegate], [0, 5, 20]), [
          60,
          60,
          60,
        ], reason: 'on a single keyframe');
      });

      test('is moved by a relative delegate while it does not move', () async {
        var delegate = ValueDelegate.transformPosition(
          keyPath,
          relative: const Offset(5, 0),
        );

        expect(
          await _positions(
            composition(_pauses),
            [delegate],
            [0, 5, 10, 15, 20, 25, 35],
          ),
          [15, 15, 25, 35, 45, 45, 45],
        );
        expect(
          await _positions(
            composition(_lastAfterHold),
            [delegate],
            [5, 10, 15, 20, 35],
          ),
          [25, 35, 35, 55, 55],
          reason: 'with a last keyframe without an end frame',
        );
        expect(await _positions(composition(_single), [delegate], [0, 5, 20]), [
          35,
          35,
          35,
        ], reason: 'with a single keyframe');
        expect(
          await _positions(
            composition(_loop),
            [delegate],
            [0, 3, 5, 10, 13, 15, 20, 23],
          ),
          [5, 5, 15, 25, 25, 35, 45, 45],
          reason: 'with a hold repeated by a loop',
        );
      });

      test('follows a callback while it does not move', () async {
        var infos = <LottieFrameInfo<Offset>>[];
        var delegate = ValueDelegate.transformPosition(
          keyPath,
          callback: (info) {
            infos.add(info);
            return Offset(80 * info.overallProgress, 0);
          },
        );

        expect(
          await _positions(
            composition(_pauses),
            [delegate],
            [0, 5, 10, 15, 20, 25, 30],
          ),
          [0, 10, 20, 30, 40, 50, 60],
        );

        for (var (frame, position, startFrame) in [(3, 10, 0), (23, 40, 20)]) {
          infos.clear();
          await _positions(composition(_pauses), [delegate], [frame]);
          var info = infos.last;
          var value = Offset(position.toDouble(), 0);
          expect((info.startValue, info.endValue), (value, value));
          expect(
            (info.startFrame, info.endFrame),
            (startFrame, startFrame + 10),
          );
          expect(info.linearKeyframeProgress, closeTo(0.3, 0.001));
          expect(info.overallProgress, closeTo(frame / 40, 0.001));
        }
      });

      test('is the original one without a value', () async {
        const frames = [0, 5, 10, 15, 20, 25, 35];
        const original = [10, 10, 20, 30, 40, 40, 40];

        expect(
          await _positions(composition(_pauses), const [], frames),
          original,
        );
        expect(
          await _positions(composition(_pauses), [
            ValueDelegate.transformPosition(keyPath),
          ], frames),
          original,
        );
      });

      test('is the original one once the delegate is removed', () async {
        var drawable = LottieDrawable(
          composition(_pauses),
          delegates: LottieDelegates(
            values: [
              ValueDelegate.transformPosition(
                keyPath,
                value: const Offset(60, 0),
              ),
            ],
          ),
        )..setProgress(5 / 40);
        expect(_left(await _render(drawable)), 60);

        drawable.delegates = null;
        expect(_left(await _render(drawable)), 10);
      });
    });
  }

  for (var (name, composition, delegate) in [
    (
      'the anchor point of a layer',
      _composition(layerPosition: _static([60, 0]), anchorPoint: _pauses),
      ValueDelegate.transformAnchorPoint(['Layer'], value: const Offset(50, 0)),
    ),
    for (var (type, properties) in [
      (
        'rc',
        {
          's': _static([10, 10]),
          'r': _static(0),
        },
      ),
      (
        'el',
        {
          's': _static([10, 10]),
        },
      ),
      (
        'sr',
        {
          'sy': 1,
          'pt': _static(5),
          'r': _static(0),
          'ir': _static(3),
          'is': _static(0),
          'or': _static(6),
          'os': _static(0),
        },
      ),
    ])
      (
        'the position of a shape "$type"',
        _composition(shape: {'ty': type, 'p': _pauses, ...properties}),
        ValueDelegate.position([
          'Layer',
          'Group',
          'Shape',
        ], value: const Offset(60, 8)),
      ),
  ]) {
    test('A delegate changes $name while it does not move', () async {
      var drawable = LottieDrawable(
        composition,
        delegates: LottieDelegates(values: [delegate]),
      )..setProgress(15 / 40);
      var moving = await _render(drawable);
      expect(_left(moving), greaterThan(0));
      expect(
        moving,
        isNot(await _render(LottieDrawable(composition)..setProgress(15 / 40))),
        reason: 'the delegate has an effect while it moves',
      );

      for (var frame in [5, 25, 35]) {
        drawable.setProgress(frame / 40);
        expect(await _render(drawable), moving, reason: 'frame $frame');
      }
    });
  }
}

/// A 10x10 square, or [shape], in a group of a layer, in a 100x20 composition
/// of 40 frames.
LottieComposition _composition({
  Object? layerPosition,
  Object? anchorPoint,
  Object? groupPosition,
  Map<String, Object>? shape,
}) => LottieComposition.parseJsonBytes(
  utf8.encode(
    jsonEncode({
      'v': '5.7.4',
      'fr': 10,
      'ip': 0,
      'op': 40,
      'w': 100,
      'h': 20,
      'layers': [
        {
          'ty': 4,
          'ind': 1,
          'nm': 'Layer',
          'ip': 0,
          'op': 40,
          'st': 0,
          'ks': {'p': ?layerPosition, 'a': ?anchorPoint},
          'shapes': [
            {
              'ty': 'gr',
              'nm': 'Group',
              'it': [
                {
                  // The parser skips what comes before "ty".
                  ...?shape,
                  if (shape == null) ...{
                    'ty': 'rc',
                    'p': _static([5, 5]),
                    's': _static([10, 10]),
                    'r': _static(0),
                  },
                  'nm': 'Shape',
                },
                {
                  'ty': 'fl',
                  'nm': 'Fill',
                  'c': _static([1, 0, 0, 1]),
                  'o': _static(100),
                },
                {'ty': 'tr', 'p': ?groupPosition},
              ],
            },
          ],
        },
      ],
    }),
  ),
);

Map<String, Object> _static(Object value) => {'a': 0, 'k': value};

/// A horizontal position with [keyframes]: their frame, x and easing.
Map<String, Object> _animated(
  List<(int, int, Map<String, Object>?)> keyframes, {
  String? expression,
}) => {
  'a': 1,
  'k': [
    for (var (frame, x, ease) in keyframes)
      {
        't': frame,
        's': [x, 0],
        ...?ease,
      },
  ],
  'x': ?expression,
};

/// The left of the square on each of [frames], painted again only when the
/// drawable asks for it, like when it is played.
Future<List<int>> _positions(
  LottieComposition composition,
  List<ValueDelegate> values,
  List<int> frames,
) async {
  var drawable = LottieDrawable(
    composition,
    delegates: LottieDelegates(values: values),
  );
  var positions = <int>[];
  for (var frame in frames) {
    var changed = drawable.setProgress(frame / composition.durationFrames);
    positions.add(
      changed || positions.isEmpty
          ? _left(await _render(drawable))
          : positions.last,
    );
  }
  return positions;
}

Future<Uint8List> _render(LottieDrawable drawable) async {
  var recorder = PictureRecorder();
  drawable.draw(Canvas(recorder), const Rect.fromLTWH(0, 0, 100, 20));
  var picture = recorder.endRecording();
  var image = await picture.toImage(100, 20);
  var pixels = await image.toByteData();
  image.dispose();
  picture.dispose();
  return pixels!.buffer.asUint8List();
}

/// The first column drawn, or -1.
int _left(Uint8List pixels) {
  for (var x = 0; x < 100; x++) {
    for (var y = 0; y < 20; y++) {
      if (pixels[(y * 100 + x) * 4 + 3] > 127) return x;
    }
  }
  return -1;
}
