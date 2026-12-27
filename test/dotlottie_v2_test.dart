import 'dart:typed_data';

import 'package:archive/archive.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lottie/lottie.dart';

/// A one pixel PNG.
final _png = UriData.parse(
  'data:image/png;base64,iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR4'
  '2mP8z8BQDwAEhQGAhKmMIQAAAABJRU5ErkJggg==',
).contentAsBytes();

String _animation({required int frames, String imageDirectory = ''}) =>
    '{"v": "5.9.0", "fr": 10, "ip": 0, "op": $frames, "w": 10, "h": 10, '
    '"assets": [{"id": "image", "w": 1, "h": 1, "u": "$imageDirectory", '
    '"p": "image_0.png", "e": 0}], "layers": []}';

Uint8List _zip(Map<String, String> files) {
  var archive = Archive();
  for (var MapEntry(key: name, value: content) in files.entries) {
    archive.addFile(ArchiveFile.string(name, content));
  }
  archive.addFile(ArchiveFile.bytes('i/image_0.png', _png));
  return ZipEncoder().encodeBytes(archive);
}

void main() {
  test('Loads the animation of a dotLottie 2.0 file, wherever it is', () async {
    const manifest = '{"version": "2", "animations": [{"id": "first"}]}';
    var others = {
      'manifest.json': manifest,
      's/state.json': '{"initial": "a", "states": []}',
      't/theme.json': '{"rules": []}',
    };
    var animations = {
      'a/first.json': _animation(frames: 20),
      'a/second.json': _animation(frames: 30),
    };

    for (var files in [
      {...others, ...animations},
      {...animations, ...others},
    ]) {
      var composition = await LottieComposition.fromBytes(_zip(files));
      expect(composition.durationFrames, closeTo(20, 0.1));
    }
  });

  for (var directory in ['i/', '/i/']) {
    testWidgets('Loads the images of a dotLottie 2.0 file in "$directory"', (
      tester,
    ) async {
      var composition = await tester.runAsync(
        () => LottieComposition.fromBytes(
          _zip({
            'a/first.json': _animation(frames: 20, imageDirectory: directory),
          }),
        ),
      );
      expect(composition!.warnings, isEmpty);
      expect(composition.images['image']!.loadedImage, isNotNull);
    });
  }
}
