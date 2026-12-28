import 'dart:convert';
import 'dart:typed_data';
import 'dart:ui';

import 'package:flutter_test/flutter_test.dart';
import 'package:lottie/lottie.dart';
import 'package:lottie/src/value/lottie_frame_info.dart';

const _frames = [0, 5, 10, 15, 20, 30, 39];

void main() {
  for (var target in _Target.values) {
    group('A split position of a ${target.name}', () {
      for (var (description, split, merged) in [
        (
          'animated',
          _split(_animated([20], [60]), _animated([30], [50])),
          _animated([20, 30], [60, 50]),
        ),
        (
          'with a fixed x',
          _split(_fixed(40), _animated([30], [50])),
          _animated([40, 30], [40, 50]),
        ),
        (
          'with a fixed y',
          _split(_animated([20], [60]), _fixed(40)),
          _animated([20, 40], [60, 40]),
        ),
        ('not animated', _split(_fixed(40), _fixed(30)), _fixed([40, 30])),
      ]) {
        for (var (kind, delegate) in [
          ('the value', target.delegate(value: const Offset(70, 80))),
          (
            'the relative offset',
            target.delegate(relative: const Offset(9, -4)),
          ),
        ]) {
          test('$description takes $kind of a delegate', () async {
            var pixels = await _play(target.drawable(split, delegate));

            _expectSamePixels(
              pixels,
              await _play(target.drawable(merged, delegate)),
            );
            var original = await _play(target.drawable(split));
            for (var i = 0; i < _frames.length; i++) {
              expect(pixels[i], isNot(original[i]));
            }
          });
        }
      }

      for (var (description, position) in [
        ('whose dimensions ease apart', _easedApart),
        (
          'in a loop',
          (double dx, double dy) => _split(
            _animated([10 + dx], [25 + dx], from: 0, to: 10, loop: true),
            _animated([10 + dy], [20 + dy], from: 0, to: 10, loop: true),
          ),
        ),
      ]) {
        test('$description takes a relative offset', () async {
          _expectSamePixels(
            await _play(
              target.drawable(
                position(0, 0),
                target.delegate(relative: const Offset(9, 4)),
              ),
            ),
            await _play(target.drawable(position(9, 4))),
          );
        });
      }

      test('gives its current value to the callback', () async {
        var infos = <LottieFrameInfo<Offset>>[];
        var drawable = target.drawable(
          _easedApart(0, 0),
          target.delegate(
            callback: (info) {
              infos.add(info);
              return const Offset(50, 60);
            },
          ),
        );
        var expected = await _render(target.drawable(_fixed([50, 60])));

        // y is animated from the frame 5 to the frame 20, without easing. The
        // frame 35 is after the last keyframe of x and of y.
        for (var (frame, y) in [
          (5, 20.0),
          (11, 36.0),
          (20, 60.0),
          (35, 60.0),
        ]) {
          infos.clear();
          drawable.setProgress(frame / 40);
          _expectSamePixels([await _render(drawable)], [expected]);

          expect(infos, isNotEmpty);
          for (var info in infos) {
            expect(info.startValue!.dy, closeTo(y, 0.1));
            expect(info.endValue, info.startValue);
            expect(info.startFrame, 0);
            expect(info.endFrame, 0);
            expect(info.overallProgress, closeTo(frame / 40, 0.001));
            expect(info.linearKeyframeProgress, info.overallProgress);
            expect(info.interpolatedKeyframeProgress, info.overallProgress);
          }
        }
      });

      test('is not changed by a delegate that gives nothing', () async {
        expect(
          await _play(target.drawable(_easedApart(0, 0), target.delegate())),
          await _play(target.drawable(_easedApart(0, 0))),
        );
      });

      test('follows the delegate as it changes and is removed', () async {
        var position = _split(_animated([20], [60]), _animated([30], [50]));
        var drawable = target.drawable(
          position,
          target.delegate(value: const Offset(70, 80)),
        );
        drawable.setProgress(12 / 40);
        var original = target.drawable(position)..setProgress(12 / 40);

        for (var (delegate, expected) in [
          (null, const Offset(70, 80)),
          (target.delegate(value: const Offset(30, 80)), const Offset(30, 80)),
          (
            target.delegate(callback: (_) => const Offset(80, 20)),
            const Offset(80, 20),
          ),
        ]) {
          if (delegate != null) {
            drawable.delegates = LottieDelegates(values: [delegate]);
          }
          _expectSamePixels(
            [await _render(drawable)],
            [
              await _render(
                target.drawable(_fixed([expected.dx, expected.dy])),
              ),
            ],
          );
        }

        drawable.delegates = null;
        expect(await _render(drawable), await _render(original));
      });

      test('repaints when the result of the callback changes', () async {
        var drawable = target.drawable(
          _split(_fixed(40), _fixed(30)),
          target.delegate(
            callback: (info) =>
                info.overallProgress < 0.5 ? const Offset(20, 50) : Offset.zero,
          ),
        );
        for (var (progress, position) in [
          (0.25, [20, 50]),
          (0.75, [0, 0]),
          (0.25, [20, 50]),
        ]) {
          expect(drawable.setProgress(progress), isTrue);
          _expectSamePixels(
            [await _render(drawable)],
            [await _render(target.drawable(_fixed(position)))],
          );
        }
      });
    });
  }

  test('A layer keeps its direction along a moved split position', () async {
    var relative = ValueDelegate.transformPosition([
      'Layer',
    ], relative: const Offset(9, 4));

    _expectSamePixels(
      await _play(_Target.layer.drawable(_easedApart(0, 0), relative, 1)),
      await _play(_Target.layer.drawable(_easedApart(9, 4), null, 1)),
    );
  });
}

enum _Target {
  layer,
  group,
  rectangle;

  ValueDelegate<Offset> delegate({
    Offset? value,
    Offset? relative,
    Offset Function(LottieFrameInfo<Offset>)? callback,
  }) {
    var create = this == rectangle
        ? ValueDelegate.position
        : ValueDelegate.transformPosition;
    return create(
      ['Layer', if (this != layer) 'Group', if (this == rectangle) 'Rectangle'],
      value: value,
      relative: relative,
      callback: callback,
    );
  }

  /// A rectangle that moves with [position], given to this target.
  LottieDrawable drawable(
    Object position, [
    ValueDelegate<Offset>? delegate,
    int autoOrient = 0,
  ]) {
    var json = {
      'v': '5.7.4',
      'fr': 10,
      'ip': 0,
      'op': 40,
      'w': 100,
      'h': 100,
      'layers': [
        {
          'ty': 4,
          'nm': 'Layer',
          'ind': 1,
          'ip': 0,
          'op': 41,
          'ao': autoOrient,
          'ks': {if (this == layer) 'p': position},
          'shapes': [
            {
              'ty': 'gr',
              'nm': 'Group',
              'it': [
                {
                  'ty': 'rc',
                  'nm': 'Rectangle',
                  'p': this == rectangle ? position : _fixed([0, 0]),
                  's': _fixed([12, 6]),
                  'r': _fixed(0),
                },
                {
                  'ty': 'fl',
                  'c': _fixed([1, 0, 0, 1]),
                  'o': _fixed(100),
                },
                {'ty': 'tr', if (this == group) 'p': position},
              ],
            },
          ],
        },
      ],
    };
    return LottieDrawable(
      LottieComposition.parseJsonBytes(utf8.encode(jsonEncode(json))),
      delegates: LottieDelegates(values: [?delegate]),
    );
  }
}

Object _fixed(Object value) => {'a': 0, 'k': value};

Object _split(Object x, Object y) => {'s': true, 'x': x, 'y': y};

/// x and y are not animated on the same frames, nor with the same easing.
Object _easedApart(double dx, double dy) => _split(
  _animated([20 + dx], [60 + dx], from: 0, to: 30),
  _animated([20 + dy], [60 + dy], eased: false),
);

Object _animated(
  List<num> start,
  List<num> end, {
  int from = 5,
  int to = 20,
  bool eased = true,
  bool loop = false,
}) => {
  'a': 1,
  'k': [
    {
      't': from,
      's': start,
      'o': eased ? {'x': 0.7, 'y': 0} : {'x': 0.33, 'y': 0.33},
      'i': eased ? {'x': 0.3, 'y': 1} : {'x': 0.67, 'y': 0.67},
    },
    {'t': to, 's': end},
  ],
  if (loop) 'x': "var \$bm_rt;\n\$bm_rt = loopOut('offset');",
};

Future<List<Uint8List>> _play(LottieDrawable drawable) async => [
  for (var frame in _frames) await _render(drawable..setProgress(frame / 40)),
];

Future<Uint8List> _render(LottieDrawable drawable) async {
  var recorder = PictureRecorder();
  drawable.draw(Canvas(recorder), const Rect.fromLTWH(0, 0, 100, 100));
  var picture = recorder.endRecording();
  var image = await picture.toImage(100, 100);
  picture.dispose();
  var pixels = (await image.toByteData())!;
  image.dispose();
  return pixels.buffer.asUint8List();
}

/// The positions are not computed in the same way, so the anti-aliasing can
/// differ a little.
void _expectSamePixels(List<Uint8List> actual, List<Uint8List> expected) {
  expect(actual, hasLength(expected.length));
  for (var i = 0; i < actual.length; i++) {
    var difference = 0;
    for (var j = 0; j < actual[i].length; j++) {
      var delta = (actual[i][j] - expected[i][j]).abs();
      if (delta > difference) difference = delta;
    }
    expect(difference, lessThanOrEqualTo(2), reason: 'image $i');
  }
}
