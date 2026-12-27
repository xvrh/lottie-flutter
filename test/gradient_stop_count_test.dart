import 'dart:convert';
import 'dart:typed_data';
import 'dart:ui';

import 'package:flutter/animation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lottie/lottie.dart';
import 'package:lottie/src/model/content/gradient_color.dart';
import 'package:lottie/src/value/keyframe.dart';

const _green = '0, 1, 0';
const _yellow = '1, 1, 0';
const _red = '1, 0, 0';
const _blue = '0, 0, 1';

void main() {
  test('a copied keyframe keeps its timing, its easing and its path', () {
    var composition = _gradientShape(keyframes: _keyframe(0, _flat(_red)));
    var keyframe =
        Keyframe<int>(
            composition,
            startValue: 1,
            endValue: 2,
            interpolator: Curves.ease,
            xInterpolator: Curves.easeIn,
            yInterpolator: Curves.easeOut,
            startFrame: 10,
            endFrame: 20,
          )
          ..pathCp1 = const Offset(1, 2)
          ..pathCp2 = const Offset(3, 4);

    var copy = keyframe.copyWith(3, 4);
    expect(copy.startValue, 3);
    expect(copy.endValue, 4);
    expect(copy.composition, composition);
    expect(copy.interpolator, Curves.ease);
    expect(copy.xInterpolator, Curves.easeIn);
    expect(copy.yInterpolator, Curves.easeOut);
    expect(copy.startFrame, 10);
    expect(copy.endFrame, 20);
    expect(copy.pathCp1, const Offset(1, 2));
    expect(copy.pathCp2, const Offset(3, 4));
    expect(copy.startProgress, keyframe.startProgress);
    expect(copy.endProgress, keyframe.endProgress);
    expect(copy.startProgress, closeTo(0.25, 0.001));
    expect(copy.endProgress, closeTo(0.5, 0.001));
  });

  test('an added stop takes the color of the gradient at its position', () {
    const black = Color(0xff000000);
    const white = Color(0xffffffff);
    const clear = Color(0x00ffffff);
    var gradient = GradientColor([0.2, 0.4, 0.8], [black, white, clear]);
    var positions = [0.0, 0.2, 0.3, 0.4, 0.6, 0.8, 1.0];
    var colors = gradient.copyWithPositions(positions).colors;

    expect(colors[0], black);
    expect(colors[1], black);
    expect(colors[2].r, closeTo(0.5, 0.005));
    expect(colors[3], white);
    expect(colors[4].r, 1);
    expect(colors[4].a, closeTo(0.5, 0.005));
    expect(colors[5], clear);
    expect(colors[6], clear);
  });

  // Each gradient is given opacity stops which don't change how it looks, only
  // the number of its stops. It must render like the one without them.
  const animations = {
    'more stops': [
      (0, _green, _eased, [0.0, 1.0]),
      (20, _red, _eased, [0.0, 0.5, 1.0]),
    ],
    'fewer stops': [
      (0, _green, _eased, [0.0, 0.3, 0.6, 1.0]),
      (20, _red, _eased, [0.0, 1.0]),
    ],
    'a different number of stops in each keyframe': [
      (4, _green, _eased, [0.0, 1.0]),
      (12, _yellow, _linear, [0.0, 0.3, 0.6, 1.0]),
      (20, _red, _eased, [0.0, 0.5, 1.0]),
      (32, _blue, _eased, [0.0, 0.2, 0.4, 0.6, 1.0]),
    ],
    'hold keyframes': [
      (0, _green, _hold, [0.0, 0.3, 0.6, 1.0]),
      (12, _yellow, _hold, [0.0, 1.0]),
      (20, _red, _eased, [0.0, 0.5, 1.0]),
      (32, _blue, _eased, [0.0, 1.0]),
    ],
  };
  for (var type in ['gf', 'gs']) {
    for (var (shape, radial) in [('linear', false), ('radial', true)]) {
      var kind = '$shape ${type == 'gf' ? 'fill' : 'stroke'}';
      for (var MapEntry(key: name, value: keyframes) in animations.entries) {
        test('$kind with $name', () async {
          LottieComposition build({required bool withStops}) => _gradientShape(
            type: type,
            radial: radial,
            keyframes: [
              for (var (frame, color, easing, stops) in keyframes)
                _keyframe(
                  frame,
                  _flat(color, withStops ? _opaque(stops) : const []),
                  easing,
                ),
            ].join(', '),
          );
          await _expectSameFrames(
            build(withStops: true),
            build(withStops: false),
          );
        });
      }

      test('$kind with a transparency and more, then fewer stops', () async {
        String keyframes(List<double> stops) => [
          _keyframe(0, _flat(_red, _fading([0, 1]))),
          _keyframe(16, _flat(_blue, _fading(stops))),
          _keyframe(32, _flat(_red, _fading([0, 1]))),
        ].join(', ');
        await _expectSameFrames(
          _gradientShape(
            type: type,
            radial: radial,
            keyframes: keyframes([0, 0.25, 0.5, 1]),
          ),
          _gradientShape(
            type: type,
            radial: radial,
            keyframes: keyframes([0, 1]),
          ),
          tolerance: 3,
        );
      });
    }
  }

  test('the stops added to a keyframe do not change its colors', () async {
    const blackToWhite = '0, 0, 0, 0, 1, 1, 1, 1';
    LottieDrawable build(String next) => LottieDrawable(
      _gradientShape(
        keyframes: [
          _keyframe(0, '$blackToWhite, 0, 1, 1, 1'),
          _keyframe(20, '$blackToWhite, $next'),
        ].join(', '),
      ),
    );
    var actual = await _render(build('0, 1, 0.5, 1, 1, 1'), 0);
    var expected = await _render(build('0, 1, 1, 1'), 0);
    for (var i = 0; i < expected.length; i++) {
      expect(actual[i], closeTo(expected[i], 1));
    }
  });

  test('stops before the first one and after the last one', () async {
    // The colors go from 0.2 to 0.8, the opacity stops are outside of them.
    String color(String color, List<double> stops) => [
      '0.2, $color, 0.8, $color',
      for (var stop in stops) '$stop, 1',
    ].join(', ');
    LottieComposition build(List<double> first, List<double> second) =>
        _gradientShape(
          keyframes: [
            _keyframe(0, color(_red, first)),
            _keyframe(20, color(_blue, second)),
          ].join(', '),
        );
    await _expectSameFrames(
      build([0.2, 0.8], [0, 0.5, 1]),
      build(const [], const []),
    );
    await _expectSameFrames(
      build([0, 0.5, 1], [0.2, 0.8]),
      build(const [], const []),
    );
  });
}

const _linear = '';
const _hold = ', "h": 1';
const _eased = ', "o": {"x": 0.6, "y": 0.1}, "i": {"x": 0.9, "y": 0.4}';

/// A gradient of a single [color], followed by the [opacityStops].
String _flat(String color, [List<(double, double)> opacityStops = const []]) =>
    [
      '0, $color, 1, $color',
      for (var (position, opacity) in opacityStops) '$position, $opacity',
    ].join(', ');

List<(double, double)> _opaque(List<double> positions) => [
  for (var position in positions) (position, 1),
];

/// From opaque at 0 to transparent at 1, whatever the stops in between.
List<(double, double)> _fading(List<double> positions) => [
  for (var position in positions) (position, 1 - position),
];

String _keyframe(int frame, String gradient, [String easing = _linear]) =>
    '{"t": $frame, "s": [$gradient]$easing}';

/// A 20x20 shape in a composition of 40 frames. The gradient ends before the
/// edges of the shape, which take the color of its first and last stops.
LottieComposition _gradientShape({
  String type = 'gf',
  bool radial = false,
  required String keyframes,
}) {
  return LottieComposition.parseJsonBytes(
    utf8.encode('''
{"v": "5.7.0", "fr": 20, "ip": 0, "op": 40, "w": 20, "h": 20, "layers": [
  {"ty": 4, "ind": 1, "ip": 0, "op": 40, "st": 0, "ks": {}, "shapes": [
    {"ty": "gr", "it": [
      {"ty": "rc", "p": {"a": 0, "k": [10, 10]}, "s": {"a": 0, "k": [12, 12]}, "r": {"a": 0, "k": 0}},
      {"ty": "$type", "t": ${radial ? 2 : 1}, "r": 1,
        "o": {"a": 0, "k": 100}, "w": {"a": 0, "k": 6}, "lc": 1, "lj": 1, "ml": 4,
        "s": {"a": 0, "k": [6, 10]}, "e": {"a": 0, "k": [14, 10]},
        "g": {"p": 2, "k": {"a": 1, "k": [$keyframes]}}},
      {"ty": "tr", "p": {"a": 0, "k": [0, 0]}, "a": {"a": 0, "k": [0, 0]}, "s": {"a": 0, "k": [100, 100]}, "r": {"a": 0, "k": 0}, "o": {"a": 0, "k": 100}}
    ]}
  ]}
]}'''),
  );
}

/// Plays both compositions forwards, then backwards.
Future<void> _expectSameFrames(
  LottieComposition actual,
  LottieComposition expected, {
  int tolerance = 0,
}) async {
  var actualDrawable = LottieDrawable(actual, frameRate: FrameRate.max);
  var expectedDrawable = LottieDrawable(expected, frameRate: FrameRate.max);
  var frames = [for (var frame = 0; frame <= 40; frame += 2) frame];
  for (var frame in [...frames, ...frames.reversed]) {
    var actualPixels = await _render(actualDrawable, frame / 40);
    var expectedPixels = await _render(expectedDrawable, frame / 40);
    expect(expectedPixels.any((channel) => channel != 0), isTrue);
    for (var i = 0; i < expectedPixels.length; i++) {
      if ((actualPixels[i] - expectedPixels[i]).abs() > tolerance) {
        var pixel = i ~/ 4;
        fail(
          'Frame $frame, pixel (${pixel % 20}, ${pixel ~/ 20}): '
          '${actualPixels.sublist(pixel * 4, pixel * 4 + 4)} instead of '
          '${expectedPixels.sublist(pixel * 4, pixel * 4 + 4)}',
        );
      }
    }
  }
}

Future<Uint8List> _render(LottieDrawable drawable, double progress) async {
  var recorder = PictureRecorder();
  drawable
    ..setProgress(progress)
    ..draw(Canvas(recorder), const Rect.fromLTWH(0, 0, 20, 20));
  var picture = recorder.endRecording();
  var image = await picture.toImage(20, 20);
  var bytes = (await image.toByteData())!;
  image.dispose();
  picture.dispose();
  return bytes.buffer.asUint8List();
}
