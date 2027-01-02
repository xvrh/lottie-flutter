import 'dart:convert';
import 'dart:ui' as ui;

import 'package:flutter/rendering.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lottie/lottie.dart';
import 'package:lottie/src/render_cache/store_drawing.dart';
import 'package:lottie/src/render_cache/store_raster.dart';

const _red = Color(0xFFFF0000);
const _blue = Color(0xFF0000FF);
const _transparent = Color(0x00000000);

void main() {
  for (var (cacheName, cache) in [
    ('raster', RenderCache.raster),
    ('drawingCommands', RenderCache.drawingCommands),
  ]) {
    testWidgets('RenderCache.$cacheName draws the new loadedImage', (
      tester,
    ) async {
      var composition = _composition(images: 1);
      var asset = composition.images['image_0']!;
      var red = await _image(tester, _red);
      var blue = await _image(tester, _blue);

      asset.loadedImage = red;
      expect(await _draw(tester, composition, cache, 0), _red);
      expect(await _draw(tester, composition, cache, 0.5), _red);

      asset.loadedImage = blue;
      expect(await _draw(tester, composition, cache, 0), _blue);
      expect(await _draw(tester, composition, cache, 0.5), _blue);
    });

    testWidgets('RenderCache.$cacheName draws an image set or removed later', (
      tester,
    ) async {
      var composition = _composition(images: 1);
      var asset = composition.images['image_0']!;
      var blue = await _image(tester, _blue);

      expect(await _draw(tester, composition, cache, 0), _transparent);
      expect(await _draw(tester, composition, cache, 0.5), _transparent);

      asset.loadedImage = blue;
      expect(await _draw(tester, composition, cache, 0), _blue);
      expect(await _draw(tester, composition, cache, 0.5), _blue);

      asset.loadedImage = null;
      expect(await _draw(tester, composition, cache, 0), _transparent);
      expect(await _draw(tester, composition, cache, 0.5), _transparent);
    });

    testWidgets('RenderCache.$cacheName draws the change of one image of two', (
      tester,
    ) async {
      var composition = _composition(images: 2);
      var red = await _image(tester, _red);
      var blue = await _image(tester, _blue);

      composition.images['image_0']!.loadedImage = red;
      composition.images['image_1']!.loadedImage = red;
      expect(await _draw(tester, composition, cache, 0, x: 25), _red);
      expect(await _draw(tester, composition, cache, 0.5, x: 75), _red);

      composition.images['image_1']!.loadedImage = blue;
      expect(await _draw(tester, composition, cache, 0, x: 25), _red);
      expect(await _draw(tester, composition, cache, 0, x: 75), _blue);
      expect(await _draw(tester, composition, cache, 0.5, x: 75), _blue);
    });

    testWidgets('RenderCache.$cacheName keeps its frames for the same image', (
      tester,
    ) async {
      var composition = _composition(images: 1);
      var asset = composition.images['image_0']!;
      var red = await _image(tester, _red);

      asset.loadedImage = red;
      await _draw(tester, composition, cache, 0);
      var frame = _cachedFrames(cache).single[0.0]!;
      await _draw(tester, composition, cache, 0.5);

      asset.loadedImage = red;
      await _draw(tester, composition, cache, 0);
      expect(_cachedFrames(cache).single, hasLength(2));
      expect(_cachedFrames(cache).single[0.0], same(frame));
    });

    testWidgets('RenderCache.$cacheName releases the frames of the old image', (
      tester,
    ) async {
      var composition = _composition(images: 1);
      var asset = composition.images['image_0']!;
      var red = await _image(tester, _red);
      var blue = await _image(tester, _blue);

      Future<void> pump(double first, double second) => tester.pumpWidget(
        Row(
          textDirection: TextDirection.ltr,
          children: [
            for (var progress in [first, second])
              RepaintBoundary(
                child: RawLottie(
                  composition: composition,
                  progress: progress,
                  width: 100,
                  height: 100,
                  renderCache: cache,
                ),
              ),
          ],
        ),
      );

      asset.loadedImage = red;
      await pump(0, 0);
      var redFrame = _cachedFrames(cache).single[0.0]!;

      asset.loadedImage = blue;
      await pump(0.5, 0);
      expect(_cachedFrames(cache), hasLength(2));
      expect(_isDisposed(redFrame), isFalse);

      await pump(0.5, 0.5);
      expect(_cachedFrames(cache), hasLength(1));
      expect(_isDisposed(redFrame), isTrue);
    });
  }
}

/// The frames of each entry of the [cache], by progress.
List<Map<double, Object>> _cachedFrames(RenderCache cache) => switch (cache) {
  RenderCacheRaster(:var store) => [
    for (var entry in store.entries.values) entry.images,
  ],
  RenderCacheDrawing(:var store) => [
    for (var entry in store.entries.values) entry.pictures,
  ],
  _ => throw ArgumentError.value(cache),
};

bool _isDisposed(Object frame) => switch (frame) {
  ui.Image() => frame.debugDisposed,
  ui.Picture() => frame.debugDisposed,
  _ => throw ArgumentError.value(frame),
};

/// An animation of 100x100 whose images, side by side, move by 10 pixels.
LottieComposition _composition({required int images}) {
  var width = 100 ~/ images;
  return LottieComposition.parseJsonBytes(
    utf8.encode(
      jsonEncode({
        'v': '5.7.0',
        'fr': 10,
        'ip': 0,
        'op': 10,
        'w': 100,
        'h': 100,
        'assets': [
          for (var i = 0; i < images; i++)
            {
              'id': 'image_$i',
              'w': 100,
              'h': 100,
              'u': '',
              'p': 'image_$i.png',
              'e': 0,
            },
        ],
        'layers': [
          for (var i = images - 1; i >= 0; i--)
            {
              'ty': 2,
              'ind': i,
              'ip': 0,
              'op': 10,
              'st': 0,
              'refId': 'image_$i',
              'ks': {
                'p': {
                  'a': 1,
                  'k': [
                    {
                      't': 0,
                      's': [i * width, 0, 0],
                      'i': {'x': 1, 'y': 1},
                      'o': {'x': 0, 'y': 0},
                    },
                    {
                      't': 10,
                      's': [i * width + 10, 0, 0],
                    },
                  ],
                },
              },
            },
        ],
      }),
    ),
  );
}

Future<ui.Image> _image(WidgetTester tester, Color color) async {
  var recorder = ui.PictureRecorder();
  Canvas(recorder).drawColor(color, BlendMode.src);
  var picture = recorder.endRecording();
  return (await tester.runAsync(() => picture.toImage(100, 100)))!;
}

/// Shows the animation at [progress] and returns the color drawn at [x].
Future<Color> _draw(
  WidgetTester tester,
  LottieComposition composition,
  RenderCache cache,
  double progress, {
  int x = 50,
}) async {
  var key = GlobalObjectKey(composition);
  await tester.pumpWidget(
    Center(
      child: RepaintBoundary(
        key: key,
        child: RawLottie(
          composition: composition,
          progress: progress,
          width: 100,
          height: 100,
          renderCache: cache,
        ),
      ),
    ),
  );
  var boundary =
      key.currentContext!.findRenderObject()! as RenderRepaintBoundary;
  var bytes = (await tester.runAsync(
    () async => (await boundary.toImage()).toByteData(),
  ))!;
  var offset = (50 * 100 + x) * 4;
  return Color.fromARGB(
    bytes.getUint8(offset + 3),
    bytes.getUint8(offset),
    bytes.getUint8(offset + 1),
    bytes.getUint8(offset + 2),
  );
}
