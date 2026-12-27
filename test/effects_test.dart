import 'dart:convert';
import 'dart:io';
import 'dart:math';
import 'dart:typed_data';
import 'dart:ui';

import 'package:flutter_test/flutter_test.dart';
import 'package:lottie/lottie.dart';

Future<Uint8List> _render(LottieDrawable drawable) async {
  var recorder = PictureRecorder();
  drawable.draw(Canvas(recorder), Offset.zero & drawable.size);
  var picture = recorder.endRecording();
  var image = await picture.toImage(
    drawable.size.width.round(),
    drawable.size.height.round(),
  );
  var pixels = await image.toByteData();
  image.dispose();
  picture.dispose();
  return pixels!.buffer.asUint8List();
}

LottieComposition _load(String name) => LottieComposition.parseJsonBytes(
  File('example/assets/Tests/$name').readAsBytesSync(),
);

void main() {
  test('A constant blur is drawn on every frame', () async {
    // The blurriness animates until frame 24, then stays the same.
    var drawable = LottieDrawable(_load('FillBlur.json'))..setProgress(0.5);

    var first = await _render(drawable);
    var second = await _render(drawable);

    expect(second, first);
  });

  test('LottieDrawable takes value delegates in its constructor', () async {
    var delegates = LottieDelegates(
      values: [
        ValueDelegate.dropShadow(
          ['**'],
          value: const DropShadow(
            color: Color(0xff0000ff),
            direction: 90,
            distance: 50,
            radius: 0,
          ),
        ),
      ],
    );
    var composition = _load('StaticShadow.json');

    var fromConstructor = LottieDrawable(composition, delegates: delegates)
      ..setProgress(0);
    var fromSetter = LottieDrawable(composition)
      ..setProgress(0)
      ..delegates = delegates;

    expect(await _render(fromConstructor), await _render(fromSetter));
  });

  for (var alpha in [1.0, 0.5]) {
    test(
      'A drop shadow delegate keeps the alpha of its color ($alpha)',
      () async {
        // A red rectangle with a drop shadow.
        var drawable = LottieDrawable(_load('StaticShadow.json'))
          ..setProgress(0)
          ..delegates = LottieDelegates(
            values: [
              ValueDelegate.dropShadow(
                ['**'],
                value: DropShadow(
                  color: Color.fromRGBO(0, 0, 255, alpha),
                  direction: 90,
                  distance: 50,
                  radius: 0,
                ),
              ),
            ],
          );

        var pixels = await _render(drawable);

        // The most opaque pixel where only the blue shadow shows.
        var shadowAlpha = 0;
        for (var i = 0; i < pixels.length; i += 4) {
          if (pixels[i] == 0 && pixels[i + 2] > 0) {
            shadowAlpha = max(shadowAlpha, pixels[i + 3]);
          }
        }
        expect(shadowAlpha, closeTo(alpha * 255, 1));
      },
    );
  }

  // The sigmas that lottie-android ends up with: it halves the radius of a blur
  // and takes 0.33 of the softness of a shadow, then Skia converts the radius.
  group('The strength of', () {
    for (var (blurriness, sigma) in [(10, 3.39), (20, 6.27), (40, 12.05)]) {
      test('a blur of $blurriness', () async {
        var drawable = LottieDrawable(_square(_blur(blurriness)));
        expect(
          await _edgeSigma(drawable, from: 50),
          closeTo(sigma, sigma * 0.1),
        );
      });

      test('a blur delegate of $blurriness', () async {
        var drawable = LottieDrawable(_square(''))
          ..delegates = LottieDelegates(
            values: [
              ValueDelegate.blurRadius(['**'], value: blurriness.toDouble()),
            ],
          );
        expect(
          await _edgeSigma(drawable, from: 50),
          closeTo(sigma, sigma * 0.1),
        );
      });
    }

    for (var (softness, sigma) in [(0, 0.0), (30, 6.22), (60, 11.93)]) {
      test('a drop shadow with a softness of $softness', () async {
        var drawable = LottieDrawable(_square(_shadow(softness)));
        expect(
          await _edgeSigma(drawable, from: 200),
          closeTo(sigma, sigma * 0.1),
        );
      });

      test('a drop shadow delegate with a radius of $softness', () async {
        var drawable = LottieDrawable(_square(''))
          ..delegates = LottieDelegates(
            values: [
              ValueDelegate.dropShadow(
                ['**'],
                value: DropShadow(
                  color: const Color(0xff000000),
                  direction: 90,
                  distance: 150,
                  radius: softness.toDouble(),
                ),
              ),
            ],
          );
        expect(
          await _edgeSigma(drawable, from: 200),
          closeTo(sigma, sigma * 0.1),
        );
      });
    }
  });
}

String _blur(int blurriness) =>
    '''
"ef": [{"ty": 29, "nm": "Gaussian Blur", "ef": [
  {"ty": 0, "nm": "Blurriness", "v": {"a": 0, "k": $blurriness}}
]}],''';

/// A shadow 150 pixels to the right.
String _shadow(int softness) =>
    '''
"ef": [{"ty": 25, "nm": "Drop Shadow", "ef": [
  {"ty": 2, "nm": "Shadow Color", "v": {"a": 0, "k": [0, 0, 0, 1]}},
  {"ty": 0, "nm": "Opacity", "v": {"a": 0, "k": 255}},
  {"ty": 0, "nm": "Direction", "v": {"a": 0, "k": 90}},
  {"ty": 0, "nm": "Distance", "v": {"a": 0, "k": 150}},
  {"ty": 0, "nm": "Softness", "v": {"a": 0, "k": $softness}}
]}],''';

/// An 80x80 square centered on (50, 50), in a composition of 300x100.
LottieComposition _square(String effects) => LottieComposition.parseJsonBytes(
  utf8.encode('''
{"v": "5.7.0", "fr": 10, "ip": 0, "op": 10, "w": 300, "h": 100, "layers": [
  {"ty": 4, "nm": "Layer", "ind": 1, "ip": 0, "op": 10, "st": 0, $effects "ks": {}, "shapes": [
    {"ty": "rc", "nm": "Square", "p": {"a": 0, "k": [50, 50]}, "s": {"a": 0, "k": [80, 80]}, "r": {"a": 0, "k": 0}},
    {"ty": "fl", "nm": "Fill", "c": {"a": 0, "k": [0, 0, 0, 1]}, "o": {"a": 0, "k": 100}}
  ]}
]}'''),
);

/// The standard deviation of the blur that softens the first edge to the right
/// of the column [from].
///
/// The slope of the opacity across a blurred edge is the gaussian of the blur.
Future<double> _edgeSigma(LottieDrawable drawable, {required int from}) async {
  var pixels = await _render(drawable);
  int alpha(int x) => pixels[(50 * 300 + x) * 4 + 3];

  var total = 0.0, mean = 0.0, squares = 0.0;
  for (var x = from; x < from + 90; x++) {
    var slope = alpha(x) - alpha(x + 1);
    total += slope;
    mean += slope * x;
    squares += slope * x * x;
  }
  mean /= total;
  return sqrt(squares / total - mean * mean);
}
