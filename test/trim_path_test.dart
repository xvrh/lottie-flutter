import 'dart:convert';
import 'dart:io';
import 'dart:ui';

import 'package:flutter_test/flutter_test.dart';
import 'package:lottie/src/composition.dart';
import 'package:lottie/src/lottie_drawable.dart';
import 'package:lottie/src/utils/utils.dart';

void main() {
  test(
    'applyTrimPathIfNeeded does not assign extractPath back onto the source',
    () {
      var path = Path()
        ..moveTo(0, 0)
        ..lineTo(100, 0);
      var originalLength = path.computeMetrics().first.length;

      var trimmed = Utils.applyTrimPathIfNeeded(path, 0.25, 0.75, 0);

      expect(
        path.computeMetrics().first.length,
        closeTo(originalLength, 0.01),
        reason:
            'the source path must stay intact, otherwise the extracted path '
            'references itself and CanvasKit overflows the stack (#411)',
      );
      expect(
        trimmed.computeMetrics().first.length,
        closeTo(originalLength * 0.5, 0.5),
      );
      expect(identical(trimmed, path), isFalse);
    },
  );

  test('an animated trim path draws every frame', () async {
    var composition = await LottieComposition.fromBytes(
      File('example/assets/Tests/AnimatedTrimPath.json').readAsBytesSync(),
    );
    expect(composition.durationFrames, greaterThan(0));

    var drawable = LottieDrawable(composition);
    var recorder = PictureRecorder();
    var canvas = Canvas(recorder);
    for (var progress = 0; progress <= 100; progress += 5) {
      drawable
        ..setProgress(progress / 100)
        ..draw(canvas, const Rect.fromLTWH(0, 0, 280, 280));
    }
    recorder.endRecording().dispose();
  });

  test(
    'a dashed stroke stays dashed when its individual trim is complete',
    () async {
      for (var end in [50, 100]) {
        var composition = await LottieComposition.fromBytes(
          utf8.encode(_dashedLine(trimEnd: end)),
        );
        var recorder = PictureRecorder();
        LottieDrawable(composition)
          ..setProgress(0)
          ..draw(Canvas(recorder), const Rect.fromLTWH(0, 0, 100, 100));
        var picture = recorder.endRecording();
        var image = await picture.toImage(100, 100);
        var pixels = (await image.toByteData())!;
        bool isDrawn(int x) => pixels.getUint8((50 * 100 + x) * 4 + 3) > 0;

        expect(isDrawn(5), isTrue, reason: 'first dash, trimmed to $end%');
        expect(isDrawn(15), isFalse, reason: 'first gap, trimmed to $end%');
        expect(isDrawn(25), isTrue, reason: 'second dash, trimmed to $end%');
        expect(isDrawn(35), isFalse, reason: 'second gap, trimmed to $end%');
        picture.dispose();
        image.dispose();
      }
    },
  );
}

/// A horizontal line with dashes and gaps of 10px, trimmed individually.
String _dashedLine({required int trimEnd}) =>
    '''
{"v": "5.7.0", "fr": 20, "ip": 0, "op": 20, "w": 100, "h": 100, "layers": [
  {"ty": 4, "nm": "Layer", "ind": 1, "ip": 0, "op": 20, "st": 0, "ks": {},
   "shapes": [
     {"ty": "sh", "ks": {"a": 0, "k": {"c": false, "v": [[0, 50], [100, 50]],
       "i": [[0, 0], [0, 0]], "o": [[0, 0], [0, 0]]}}},
     {"ty": "tm", "m": 2, "s": {"a": 0, "k": 0}, "e": {"a": 0, "k": $trimEnd},
       "o": {"a": 0, "k": 0}},
     {"ty": "st", "c": {"a": 0, "k": [1, 0, 0, 1]}, "o": {"a": 0, "k": 100},
       "w": {"a": 0, "k": 4}, "lc": 1, "lj": 1, "d": [
         {"n": "d", "v": {"a": 0, "k": 10}},
         {"n": "g", "v": {"a": 0, "k": 10}},
         {"n": "o", "v": {"a": 0, "k": 0}}]}
   ]}
]}''';
