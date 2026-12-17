import 'dart:convert';
import 'dart:ui';

import 'package:flutter_test/flutter_test.dart';
import 'package:lottie/lottie.dart';

void main() {
  test('draw a solid layer with a subpixel position change', () async {
    const json = '''
    {"v":"5.7.0","fr":30,"ip":0,"op":30,"w":100,"h":100,"layers":[
      {"ty":1,"ind":1,"nm":"Solid","sw":10,"sh":10,"sc":"#ff0000",
       "ip":0,"op":30,"st":0,"ks":{
         "p":{"a":1,"k":[
           {"t":0,"s":[10,20],"e":[10.00000001,20],
            "o":{"x":0.33,"y":0.33},"i":{"x":0.67,"y":0.67}},
           {"t":30,"s":[10.00000001,20]}]},
         "a":{"a":0,"k":[0,0]},"s":{"a":0,"k":[100,100]},
         "r":{"a":0,"k":0},"o":{"a":0,"k":100}}}]}
    ''';
    final composition = await LottieComposition.fromBytes(utf8.encode(json));
    final drawable = LottieDrawable(composition);
    final recorder = PictureRecorder();
    final canvas = Canvas(recorder);
    drawable
      ..setProgress(0.5)
      ..draw(canvas, const Rect.fromLTWH(0, 0, 100, 100));
    recorder.endRecording();
  });
}
