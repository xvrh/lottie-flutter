import 'dart:convert';
import 'dart:math';
import 'dart:typed_data';
import 'dart:ui';

import 'package:flutter/animation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lottie/lottie.dart';
import 'package:lottie/src/value/lottie_frame_info.dart';

const _curve = Cubic(0.8, 0, 1, 1);

const _ease = {
  'o': {
    'x': [0.8],
    'y': [0],
  },
  'i': {
    'x': [1],
    'y': [1],
  },
};

/// [_curve] horizontally and another one vertically.
const _splitEase = {
  'o': {
    'x': [0.8, 0],
    'y': [0, 0],
  },
  'i': {
    'x': [1, 0.2],
    'y': [1, 1],
  },
};

const _transform = ['Layer'];
const _rectangle = ['Layer', 'Rectangle'];
const _fill = ['Layer', 'Fill'];

void main() {
  group('A callback receives the linear and the eased progress of', () {
    void testProgress(
      String description,
      LottieComposition composition,
      ValueDelegate Function(void Function(LottieFrameInfo info) record)
      delegate,
    ) {
      test(description, () {
        for (var frame in [2, 5, 8]) {
          var infos = <LottieFrameInfo>[];
          _draw(composition, frame, [delegate(infos.add)]);

          // A drop shadow also calls back for its properties not animated.
          infos.removeWhere((info) => info.endFrame != 10);
          expect(infos, isNotEmpty);
          for (var info in infos) {
            expect(
              info.linearKeyframeProgress,
              closeTo(frame / 10, 0.001),
              reason: 'linear progress on the frame $frame',
            );
            expect(
              info.interpolatedKeyframeProgress,
              closeTo(_curve.transform(frame / 10), 0.01),
              reason: 'eased progress on the frame $frame',
            );
          }
        }
      });
    }

    testProgress(
      'a double',
      _composition(rotation: _animated(0, 90)),
      (record) => ValueDelegate.transformRotation(
        _transform,
        callback: (info) {
          record(info);
          return 0;
        },
      ),
    );

    testProgress(
      'an integer',
      _composition(opacity: _animated(0, 100)),
      (record) => ValueDelegate.transformOpacity(
        _transform,
        callback: (info) {
          record(info);
          return 100;
        },
      ),
    );

    testProgress(
      'a scale',
      _composition(scale: _animated([0, 0], [100, 100])),
      (record) => ValueDelegate.transformScale(
        _transform,
        callback: (info) {
          record(info);
          return const Offset(1, 1);
        },
      ),
    );

    testProgress(
      'a position',
      _composition(position: _animated([0, 0], [50, 50])),
      (record) => ValueDelegate.transformPosition(
        _transform,
        callback: (info) {
          record(info);
          return Offset.zero;
        },
      ),
    );

    testProgress(
      'a size',
      _composition(size: _animated([0, 0], [50, 50])),
      (record) => ValueDelegate.rectangleSize(
        _rectangle,
        callback: (info) {
          record(info);
          return const Offset(50, 50);
        },
      ),
    );

    // Only one eased progress can be given: the horizontal one, like a scale.
    testProgress(
      'a size whose dimensions ease apart',
      _composition(size: _animated([0, 0], [50, 50], ease: _splitEase)),
      (record) => ValueDelegate.rectangleSize(
        _rectangle,
        callback: (info) {
          record(info);
          return const Offset(50, 50);
        },
      ),
    );

    testProgress(
      'a color',
      _composition(color: _animated([1, 0, 0, 1], [0, 0, 1, 1])),
      (record) => ValueDelegate.color(
        _fill,
        callback: (info) {
          record(info);
          return const Color(0xff00ff00);
        },
      ),
    );

    testProgress(
      'a drop shadow',
      _composition(shadowColor: _animated([1, 0, 0, 1], [0, 0, 1, 1])),
      (record) => ValueDelegate.dropShadow(
        _fill,
        callback: (info) {
          record(info);
          return const DropShadow(
            color: Color(0xff000000),
            direction: 0,
            distance: 10,
            radius: 0,
          );
        },
      ),
    );

    testProgress(
      'a path',
      _composition(path: _animated([_square(10)], [_square(50)])),
      (record) => ValueDelegate.path(
        ['Layer', 'Path'],
        callback: (info) {
          record(info);
          return Path();
        },
      ),
    );

    testProgress(
      'a text',
      _textComposition(),
      (record) => ValueDelegate.text(
        _transform,
        callback: (info) {
          record(info);
          return 'A';
        },
      ),
    );
  });

  group('A relative delegate of zero draws the original animation', () {
    void testRelative(
      String description,
      LottieComposition composition,
      ValueDelegate delegate, {
      List<int> frames = const [0, 2, 5, 8, 10, 30],
    }) {
      test(description, () async {
        for (var frame in frames) {
          expect(
            await _render(composition, frame, [delegate]),
            await _render(composition, frame, []),
            reason: 'frame $frame',
          );
        }
      });
    }

    ValueDelegate rotation() =>
        ValueDelegate.transformRotation(_transform, relative: 0);

    testRelative(
      'for a rotation',
      _composition(rotation: _animated(0, 90)),
      rotation(),
    );
    testRelative(
      'for an opacity',
      _composition(opacity: _animated(0, 100)),
      ValueDelegate.transformOpacity(_transform, relative: 0),
    );
    testRelative(
      'for a scale',
      _composition(scale: _animated([10, 20], [100, 80])),
      ValueDelegate.transformScale(_transform, relative: Offset.zero),
    );
    testRelative(
      'for a position',
      _composition(position: _animated([0, 0], [50, 20])),
      ValueDelegate.transformPosition(_transform, relative: Offset.zero),
    );
    testRelative(
      'for a size',
      _composition(size: _animated([10, 20], [100, 80])),
      ValueDelegate.rectangleSize(_rectangle, relative: Offset.zero),
    );

    for (var expression in [
      "loopOut('cycle')",
      "loopOut('pingpong')",
      "loopOut('offset')",
      "loopOut('continue')",
    ]) {
      testRelative(
        'for $expression',
        _composition(rotation: _animated(0, 50, expression: expression)),
        rotation(),
        frames: [5, 12, 15, 18, 25, 35],
      );
    }
    for (var expression in [
      "loopIn('cycle')",
      "loopIn('pingpong')",
      "loopIn('offset')",
      "loopIn('continue')",
    ]) {
      testRelative(
        'for $expression',
        _composition(
          rotation: _animated(0, 50, from: 20, expression: expression),
        ),
        rotation(),
        frames: [2, 5, 12, 15, 18, 25],
      );
    }

    testRelative(
      'for a hold keyframe between eased ones',
      _composition(
        rotation: {
          'a': 1,
          'k': [
            {
              't': 0,
              's': [0],
              ..._ease,
            },
            {
              't': 10,
              's': [30],
              'h': 1,
            },
            {
              't': 20,
              's': [60],
              ..._ease,
            },
            {
              't': 30,
              's': [10],
            },
          ],
        },
      ),
      rotation(),
      frames: [5, 10, 15, 19, 20, 25, 30, 35],
    );
    testRelative(
      'for a single keyframe',
      _composition(
        rotation: {
          'a': 1,
          'k': [
            {
              't': 5,
              's': [30],
              ..._ease,
            },
          ],
        },
      ),
      rotation(),
    );
    testRelative(
      'for a property not animated',
      _composition(rotation: {'a': 0, 'k': 30}),
      rotation(),
    );
  });

  test('A relative delegate adds its offset to the eased value', () async {
    var composition = _composition(rotation: _animated(0, 90));
    var eased = _curve.transform(0.5) * 90;

    var angles = <double>[];
    for (var values in [
      [ValueDelegate.transformRotation(_transform, relative: 20)],
      <ValueDelegate>[],
    ]) {
      var pixels = await _render(composition, 5, values);
      angles.add(_angle(pixels));
    }

    expect(angles, [closeTo(eased + 20, 1), closeTo(eased, 1)]);
  });
}

/// A 100x100 composition of 40 frames with a rectangle that starts on its
/// center and goes right, and the given properties.
LottieComposition _composition({
  Object? rotation,
  Object? opacity,
  Object? scale,
  Object? position,
  Object? size,
  Object? color,
  Object? shadowColor,
  Object? path,
}) => _parse({
  'ty': 4,
  'ks': {
    'r': ?rotation,
    'o': ?opacity,
    's': ?scale,
    'p': position ?? _static([50, 50]),
  },
  if (shadowColor != null)
    'ef': [
      {
        'ty': 25,
        'nm': 'Drop Shadow',
        'ef': [
          {'ty': 2, 'nm': 'Shadow Color', 'v': shadowColor},
          {'ty': 0, 'nm': 'Opacity', 'v': _static(255)},
          {'ty': 0, 'nm': 'Direction', 'v': _static(90)},
          {'ty': 0, 'nm': 'Distance', 'v': _static(10)},
          {'ty': 0, 'nm': 'Softness', 'v': _static(0)},
        ],
      },
    ],
  'shapes': [
    if (path != null)
      {'ty': 'sh', 'nm': 'Path', 'ks': path}
    else
      {
        'ty': 'rc',
        'nm': 'Rectangle',
        'p': _static([20, 0]),
        's': size ?? _static([40, 10]),
        'r': _static(0),
      },
    {
      'ty': 'fl',
      'nm': 'Fill',
      'c': color ?? _static([1, 0, 0, 1]),
      'o': _static(100),
    },
  ],
});

LottieComposition _textComposition() {
  Map<String, Object> document(String text) => {
    's': 20,
    'f': 'Roboto',
    't': text,
    'j': 0,
    'tr': 0,
    'lh': 24,
    'ls': 0,
    'fc': [0, 0, 0],
  };
  return _parse({
    'ty': 5,
    'ks': <String, Object>{},
    't': {
      'd': {
        'k': [
          {'t': 0, 's': document('A'), ..._ease},
          {'t': 10, 's': document('B')},
        ],
      },
      'p': <String, Object>{},
      'm': <String, Object>{},
      'a': <Object>[],
    },
  });
}

LottieComposition _parse(Map<String, Object?> layer) =>
    LottieComposition.parseJsonBytes(
      utf8.encode(
        jsonEncode({
          'v': '5.7.4',
          'fr': 10,
          'ip': 0,
          'op': 40,
          'w': 100,
          'h': 100,
          'layers': [
            {'ind': 1, 'nm': 'Layer', 'ip': 0, 'op': 40, 'st': 0, ...layer},
          ],
        }),
      ),
    );

Map<String, Object> _static(Object value) => {'a': 0, 'k': value};

/// A property going from [start] to [end] in 10 frames.
Map<String, Object> _animated(
  Object start,
  Object end, {
  Map<String, Object> ease = _ease,
  int from = 0,
  String? expression,
}) => {
  'a': 1,
  'k': [
    {
      't': from,
      's': start is List ? start : [start],
      ...ease,
    },
    {
      't': from + 10,
      's': end is List ? end : [end],
    },
  ],
  'x': ?expression,
};

Map<String, Object> _square(int size) => {
  'c': true,
  'v': [
    [0, 0],
    [size, 0],
    [size, size],
    [0, size],
  ],
  'i': List.filled(4, [0, 0]),
  'o': List.filled(4, [0, 0]),
};

Picture _draw(
  LottieComposition composition,
  int frame,
  List<ValueDelegate> values,
) {
  var recorder = PictureRecorder();
  LottieDrawable(composition, delegates: LottieDelegates(values: values))
    ..setProgress(frame / composition.durationFrames)
    ..draw(Canvas(recorder), const Rect.fromLTWH(0, 0, 100, 100));
  return recorder.endRecording();
}

Future<Uint8List> _render(
  LottieComposition composition,
  int frame,
  List<ValueDelegate> values,
) async {
  var picture = _draw(composition, frame, values);
  var image = await picture.toImage(100, 100);
  var pixels = await image.toByteData();
  image.dispose();
  picture.dispose();
  return pixels!.buffer.asUint8List();
}

/// The direction, in degrees, of what is drawn from the center.
double _angle(Uint8List pixels) {
  var sum = Offset.zero;
  for (var y = 0; y < 100; y++) {
    for (var x = 0; x < 100; x++) {
      sum +=
          Offset(x - 49.5, y - 49.5) * pixels[(y * 100 + x) * 4 + 3].toDouble();
    }
  }
  return sum.direction * 180 / pi;
}
