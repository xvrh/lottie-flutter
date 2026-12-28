import 'dart:convert';
import 'dart:ui';

import 'package:flutter/rendering.dart' show RenderRepaintBoundary;
import 'package:flutter/widgets.dart' show Center, RepaintBoundary;
import 'package:flutter_test/flutter_test.dart';
import 'package:lottie/lottie.dart';
import 'package:lottie/src/animation/keyframe/base_keyframe_animation.dart';
import 'package:lottie/src/lottie_property.dart';
import 'package:lottie/src/model/layer/composition_layer.dart';
import 'package:lottie/src/value/lottie_frame_info.dart';
import 'package:lottie/src/value/lottie_value_callback.dart';

void main() {
  const keyPath = ['**', 'Precomp'];

  // 3 seconds of the pre-composition in 2 seconds.
  final eased = _remap({0: 0, 20: 3}, eased: true);

  // The frames to look at are the ones where the pre-composition still plays
  // with every offset.
  final compositions = {
    'an eased time remapping': (
      _composition(timeRemap: eased),
      [6, 10, 14, 18, 25],
    ),
    'a fixed time remapping': (
      _composition(timeRemap: {'a': 0, 'k': 1.5}),
      [0, 10, 25],
    ),
    "a time remapping with loopOut('cycle')": (
      _composition(
        timeRemap: _remap({0: 0, 10: 1}, expression: "loopOut('cycle')"),
      ),
      [4, 10, 16, 25, 37],
    ),
    "a time remapping with loopOut('offset')": (
      _composition(
        timeRemap: _remap({0: 0, 10: 1}, expression: "loopOut('offset')"),
      ),
      [4, 10, 16, 25, 33],
    ),
    'a time remapping in another one': (
      _composition(
        timeRemap: _remap({0: 0, 20: 2}),
        outerTimeRemap: _remap({0: 0, 40: 2}),
      ),
      [8, 16, 25, 38],
    ),
    'no time remapping': (_composition(), [4, 10, 16, 25, 33]),
    'no time remapping and a start offset': (
      _composition(start: 5),
      [9, 16, 25, 33],
    ),
    'no time remapping and a time stretch': (
      _composition(stretch: 2),
      [8, 16, 25, 38],
    ),
    'no time remapping, in a composition that starts later': (
      _composition(inFrame: 10),
      [0, 4, 10, 16, 23],
    ),
    'no time remapping, in a time remapping': (
      _composition(outerTimeRemap: _remap({0: 0, 40: 2})),
      [8, 16, 25, 38],
    ),
  };

  for (var MapEntry(key: name, value: (composition, frames))
      in compositions.entries) {
    group('With $name,', () {
      for (var (seconds, offset) in [(0.0, 0), (0.5, 5), (-0.3, -3)]) {
        test('a relative delegate of $seconds s plays the animation '
            '$offset frames ahead', () async {
          var original = await _play(composition, frames, null);
          expect(original, everyElement(isNotNull));
          expect(
            await _play(
              composition,
              frames,
              ValueDelegate.timeRemap(keyPath, relative: seconds),
            ),
            [for (var frame in original) frame! + offset],
          );
        });
      }

      test('a delegate without a value plays the original animation', () async {
        expect(
          await _play(composition, frames, ValueDelegate.timeRemap(keyPath)),
          await _play(composition, frames, null),
        );
      });

      test('a fixed value freezes the pre-composition', () async {
        expect(
          await _play(
            composition,
            frames,
            ValueDelegate.timeRemap(keyPath, value: 2.2),
          ),
          everyElement(22),
        );
      });
    });
  }

  group('The callback receives', () {
    test('the current keyframe of an eased time remapping', () {
      var (:infos, :composition) = _record(
        _composition(timeRemap: eased),
        keyPath,
        [4, 10, 25],
      );
      var layer = composition.layers.single;
      var keyframe = layer.timeRemapping!.keyframes.first;
      expect([for (var info in infos) info.startValue], [0, 0, 0]);
      expect([for (var info in infos) info.endValue], [3, 3, 3]);
      expect([for (var info in infos) info.startFrame], [0, 0, 0]);
      expect([for (var info in infos) info.endFrame], [20, 20, 20]);
      expect(
        [for (var info in infos) info.linearKeyframeProgress],
        [_near(0.2), _near(0.5), 1],
      );
      expect(
        [for (var info in infos) info.interpolatedKeyframeProgress],
        [
          _near(keyframe.interpolator!.transform(0.2)),
          _near(keyframe.interpolator!.transform(0.5)),
          1,
        ],
      );
      // Like for the other properties, the progress stops with the keyframes.
      expect(
        [for (var info in infos) info.overallProgress],
        [_near(0.1), _near(0.25), _near(0.5)],
      );
    });

    test("the repetition of a loopOut('offset')", () {
      var (:infos, composition: _) = _record(
        _composition(
          timeRemap: _remap({0: 0, 10: 1}, expression: "loopOut('offset')"),
        ),
        keyPath,
        [4, 16, 25],
      );
      expect([for (var info in infos) info.startValue], [0, 1, 2]);
      expect([for (var info in infos) info.endValue], [1, 2, 3]);
      expect(
        [for (var info in infos) info.interpolatedKeyframeProgress],
        [_near(0.4), _near(0.6), _near(0.5)],
      );
      expect(
        [for (var info in infos) info.overallProgress],
        [_near(0.1), _near(0.4), _near(0.625)],
      );
    });

    test('the value of a fixed time remapping', () {
      var (:infos, composition: _) = _record(
        _composition(timeRemap: {'a': 0, 'k': 1.5}),
        keyPath,
        [4, 25],
      );
      expect([for (var info in infos) info.startValue], [1.5, 1.5, 1.5, 1.5]);
      expect([for (var info in infos) info.endValue], [1.5, 1.5, 1.5, 1.5]);
      expect(
        [for (var info in infos) info.overallProgress],
        [_near(0.1), _near(0.1), _near(0.625), _near(0.625)],
      );
    });

    for (var (name, composition, seconds) in [
      ('no time remapping', _composition(), [0.4, 1.6]),
      ('a start offset', _composition(start: 5), [-0.1, 1.1]),
      ('a time stretch', _composition(stretch: 2), [0.2, 0.8]),
      ('a later start', _composition(inFrame: 10), [1.4, 2.6]),
    ]) {
      test('the seconds played, with $name', () {
        var (:infos, composition: _) = _record(composition, keyPath, [4, 16]);
        expect(
          [for (var info in infos) info.startValue],
          [for (var second in seconds) _near(second)],
        );
        expect(
          [for (var info in infos) info.endValue],
          [for (var second in seconds) _near(second)],
        );
        expect(
          [for (var info in infos) info.overallProgress],
          [_near(0.1), _near(0.4)],
        );
      });
    }
  });

  test('A callback can play a pre-composition at its own pace', () async {
    expect(
      await _play(
        _composition(),
        [4, 10, 15],
        ValueDelegate.timeRemap(
          keyPath,
          callback: (info) => 8 * info.overallProgress,
        ),
      ),
      [8, 20, 30],
    );
  });

  test('An empty key path targets the whole composition', () async {
    expect(
      await _play(_composition(), [
        4,
        25,
      ], ValueDelegate.timeRemap([], relative: 0.5)),
      [9, 30],
    );
  });

  test('A delegate without a value keeps the last frame', () async {
    expect(
      await _play(_composition(), [_frameCount], ValueDelegate.timeRemap([])),
      [_frameCount - 1],
    );
  });

  for (var (name, composition) in [
    ('a time remapping', _composition(timeRemap: eased)),
    ('no time remapping', _composition(start: 5)),
  ]) {
    test(
      'Delegates are added, replaced and removed while paused, with $name',
      () async {
        var original = await _play(composition, [10, 16], null);
        var drawable = LottieDrawable(composition)
          ..setProgress(10 / composition.durationFrames);
        for (var i = 0; i < 3; i++) {
          drawable.delegates = LottieDelegates(
            values: [ValueDelegate.timeRemap(keyPath, value: 2.2)],
          );
          expect(await _shownFrame(drawable), 22);
          drawable.delegates = LottieDelegates(
            values: [ValueDelegate.timeRemap(keyPath, relative: 0.5)],
          );
          expect(await _shownFrame(drawable), original.first! + 5);
          drawable.delegates = null;
          expect(await _shownFrame(drawable), original.first);
        }
        drawable.setProgress(16 / composition.durationFrames);
        expect(await _shownFrame(drawable), original.last);
      },
    );

    testWidgets('The first frame of a widget that does not play is right, '
        'with $name', (tester) async {
      await tester.pumpWidget(
        Center(
          child: RepaintBoundary(
            child: RawLottie(
              composition: composition,
              progress: 0.25,
              delegates: LottieDelegates(
                values: [
                  ValueDelegate.timeRemap(
                    keyPath,
                    callback: (info) => info.overallProgress * 10,
                  ),
                ],
              ),
            ),
          ),
        ),
      );
      var boundary = tester.renderObject<RenderRepaintBoundary>(
        find.byType(RepaintBoundary).first,
      );
      var frame = await tester.runAsync(
        () async => _frameOf(await boundary.toImage()),
      );
      expect(frame, 25);
    });

    test('Changing the callback does not pile up animations, with $name', () {
      var layer = _CountingLayer(
        LottieDrawable(composition),
        composition.layers.single,
        const [],
        composition,
      );
      var count = layer.animationCount;
      for (var i = 0; i < 3; i++) {
        layer
          ..addValueCallback(
            LottieProperty.timeRemap,
            LottieValueCallback<double>(1),
          )
          ..addValueCallback<double>(LottieProperty.timeRemap, null)
          ..setProgress(0.5);
      }
      expect(layer.animationCount, count);
    });
  }
}

const _frameCount = 40;

Matcher _near(double value) => closeTo(value, 1e-3);

class _CountingLayer extends CompositionLayer {
  _CountingLayer(
    super.lottieDrawable,
    super.layerModel,
    super.layerModels,
    super.composition,
  );

  int animationCount = 0;

  @override
  void addAnimation(BaseKeyframeAnimation? newAnimation) {
    if (newAnimation != null) {
      animationCount++;
    }
    super.addAnimation(newAnimation);
  }
}

/// A composition of 10x10 pixels and [_frameCount] frames at 10 fps, showing a
/// pre-composition of as many frames, each one in its own color (see
/// [_frameOf]). With [outerTimeRemap], it is inside another pre-composition.
LottieComposition _composition({
  Map<String, Object?>? timeRemap,
  Map<String, Object?>? outerTimeRemap,
  int start = 0,
  int stretch = 1,
  int inFrame = 0,
}) {
  Map<String, Object?> precomp(
    String name,
    String asset,
    Map<String, Object?>? timeRemap,
  ) => {
    'ty': 0,
    'ind': 1,
    'nm': name,
    'refId': asset,
    'w': 10,
    'h': 10,
    'ip': inFrame,
    'op': inFrame + _frameCount,
    'st': 0,
    'ks': <String, Object>{},
    'tm': ?timeRemap,
  };

  var layer = {
    ...precomp('Precomp', 'frames', timeRemap),
    'st': start,
    'sr': stretch,
  };
  return LottieComposition.parseJsonBytes(
    utf8.encode(
      jsonEncode({
        'v': '5.7.4',
        'fr': 10,
        'ip': inFrame,
        'op': inFrame + _frameCount,
        'w': 10,
        'h': 10,
        'assets': [
          {
            'id': 'frames',
            'layers': [
              for (var frame = 0; frame < _frameCount; frame++)
                {
                  'ty': 1,
                  'ind': frame + 1,
                  'sw': 10,
                  'sh': 10,
                  'sc': '#${(frame + 1).toRadixString(16).padLeft(2, '0')}0000',
                  'ip': frame,
                  'op': frame + 1,
                  'st': 0,
                  'ks': <String, Object>{},
                },
            ],
          },
          {
            'id': 'outer',
            'layers': [layer],
          },
        ],
        'layers': [
          if (outerTimeRemap != null)
            precomp('Outer', 'outer', outerTimeRemap)
          else
            layer,
        ],
      }),
    ),
  );
}

/// A time remapping to the given seconds on the given frames.
Map<String, Object?> _remap(
  Map<int, double> seconds, {
  bool eased = false,
  String? expression,
}) {
  return {
    'a': 1,
    'k': [
      for (var MapEntry(key: frame, value: second) in seconds.entries)
        {
          't': frame,
          's': [second],
          'i': {
            'x': [if (eased) 0.4 else 1],
            'y': [1],
          },
          'o': {
            'x': [if (eased) 0.6 else 0],
            'y': [0],
          },
        },
    ],
    'x': ?expression,
  };
}

/// What a callback on [keyPath] receives when [composition] is drawn on each of
/// [frames].
({List<LottieFrameInfo<double>> infos, LottieComposition composition}) _record(
  LottieComposition composition,
  List<String> keyPath,
  List<int> frames,
) {
  var infos = <LottieFrameInfo<double>>[];
  var drawable = LottieDrawable(
    composition,
    delegates: LottieDelegates(
      values: [
        ValueDelegate.timeRemap(
          keyPath,
          callback: (info) {
            infos.add(info);
            return 0;
          },
        ),
      ],
    ),
  );
  infos.clear();
  for (var frame in frames) {
    drawable.setProgress(frame / composition.durationFrames);
  }
  return (infos: infos, composition: composition);
}

/// The frame of the pre-composition shown on each of [frames].
Future<List<int?>> _play(
  LottieComposition composition,
  List<int> frames,
  ValueDelegate? delegate,
) async {
  var drawable = LottieDrawable(
    composition,
    delegates: delegate == null ? null : LottieDelegates(values: [delegate]),
  );
  return [
    for (var frame in frames)
      await _shownFrame(
        drawable..setProgress(frame / composition.durationFrames),
      ),
  ];
}

Future<int?> _shownFrame(LottieDrawable drawable) async {
  var recorder = PictureRecorder();
  drawable.draw(Canvas(recorder), const Rect.fromLTWH(0, 0, 10, 10));
  var picture = recorder.endRecording();
  var image = await picture.toImage(10, 10);
  picture.dispose();
  return _frameOf(image);
}

/// The frame of the pre-composition that [image] shows: the red of its color
/// is the number of the frame, from 1. Null if the image is transparent.
Future<int?> _frameOf(Image image) async {
  var pixels = (await image.toByteData())!;
  var center = (image.height ~/ 2 * image.width + image.width ~/ 2) * 4;
  image.dispose();
  return pixels.getUint8(center + 3) == 0 ? null : pixels.getUint8(center) - 1;
}
