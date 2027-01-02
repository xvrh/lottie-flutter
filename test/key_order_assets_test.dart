@TestOn('vm')
library;

import 'dart:convert';
import 'dart:io';
import 'dart:math';
import 'dart:ui';

import 'package:archive/archive.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lottie/lottie.dart';
import 'package:path/path.dart' as p;

final _orders = <String, void Function(List<String> keys)>{
  'the order of MySQL': (keys) => keys.sort(
    (a, b) => a.length != b.length ? a.length - b.length : a.compareTo(b),
  ),
  'the alphabetical order': (keys) => keys.sort(),
  'a random order': (keys) => keys.shuffle(Random(148)),
};

Object? _reorder(Object? json, void Function(List<String> keys) order) {
  if (json is List) return [for (var item in json) _reorder(item, order)];
  if (json is! Map<String, Object?>) return json;
  var keys = json.keys.toList();
  order(keys);
  return {for (var key in keys) key: _reorder(json[key], order)};
}

List<int> _jsonBytes(File file) {
  var bytes = file.readAsBytesSync();
  return switch (bytes) {
    [0x50, 0x4B, ...] =>
      ZipDecoder()
          .decodeBytes(bytes)
          .files
          .firstWhere(
            (f) =>
                p.extension(f.name) == '.json' &&
                p.basename(f.name) != 'manifest.json',
          )
          .content,
    [31, 139, ...] => GZipDecoder().decodeBytes(bytes),
    _ => bytes,
  };
}

Future<Uint8List> _render(List<int> bytes) async {
  var drawable = LottieDrawable(LottieComposition.parseJsonBytes(bytes));
  var recorder = PictureRecorder();
  var canvas = Canvas(recorder);
  for (var (i, progress) in [0.1, 0.35, 0.6, 0.9].indexed) {
    drawable
      ..setProgress(progress)
      ..draw(canvas, Rect.fromLTWH(i * 100, 0, 100, 100));
  }
  var image = await recorder.endRecording().toImage(400, 100);
  var pixels = (await image.toByteData())!.buffer.asUint8List();
  image.dispose();
  return pixels;
}

void main() {
  const root = 'example/assets';
  var files =
      Directory(root)
          .listSync(recursive: true)
          .whereType<File>()
          .where(
            (f) => const {
              '.json',
              '.zip',
              '.lottie',
              '.tgs',
            }.contains(p.extension(f.path)),
          )
          .toList()
        ..sort((a, b) => a.path.compareTo(b.path));

  for (var file in files) {
    test(
      '${p.relative(file.path, from: root)} looks the same in any order',
      timeout: const Timeout.factor(4),
      () async {
        var bytes = _jsonBytes(file);
        var json = jsonDecode(utf8.decode(bytes));
        var expected = await _render(bytes);
        for (var MapEntry(key: name, value: order) in _orders.entries) {
          var reordered = utf8.encode(jsonEncode(_reorder(json, order)));
          expect(
            listEquals(await _render(reordered), expected),
            isTrue,
            reason: 'with the keys in $name',
          );
        }
      },
    );
  }
}
