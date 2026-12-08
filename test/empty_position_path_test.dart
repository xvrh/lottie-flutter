import 'dart:convert';
import 'dart:ui';

import 'package:flutter_test/flutter_test.dart';
import 'package:lottie/lottie.dart';

void main() {
  test(
    'keep the start position of an unmeasurable path between moves',
    () async {
      const json = '''
    {"v":"5.7.0","fr":30,"ip":0,"op":30,"w":100,"h":100,"layers":[
      {"ty":1,"ind":1,"nm":"Solid","sw":10,"sh":10,"sc":"#ff0000",
       "ip":0,"op":30,"st":0,"ks":{
         "p":{"a":1,"k":[
           {"t":0,"s":[0,20],"o":{"x":0.33,"y":0.33},"i":{"x":0.67,"y":0.67}},
           {"t":10,"s":[10,20],"e":[10.00000001,20],
            "o":{"x":0.33,"y":0.33},"i":{"x":0.67,"y":0.67}},
           {"t":20,"s":[10.00000001,20],"o":{"x":0.33,"y":0.33},"i":{"x":0.67,"y":0.67}},
           {"t":30,"s":[30,20]}]},
         "a":{"a":0,"k":[0,0]},"s":{"a":0,"k":[100,100]},
         "r":{"a":0,"k":0},"o":{"a":0,"k":100}}}]}
    ''';
      final composition = LottieComposition.parseJsonBytes(utf8.encode(json));
      final drawable = LottieDrawable(composition);
      Future<void> checkPosition(double progress, int x) async {
        drawable.setProgress(progress);
        final recorder = PictureRecorder();
        drawable.draw(Canvas(recorder), const Rect.fromLTWH(0, 0, 100, 100));
        final picture = recorder.endRecording();
        final image = await picture.toImage(100, 100);
        try {
          final pixels = (await image.toByteData())!;
          int alpha(int column) => pixels.getUint8((25 * 100 + column) * 4 + 3);
          expect(alpha(x + 2), 255);
          expect(alpha(x - 2), 0);
        } finally {
          image.dispose();
          picture.dispose();
        }
      }

      await checkPosition(5 / 30, 5);
      await checkPosition(15 / 30, 10);
      await checkPosition(16 / 30, 10);
      await checkPosition(25 / 30, 20);
    },
  );
}
