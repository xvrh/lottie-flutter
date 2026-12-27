import 'dart:convert';
import 'dart:ui';

import 'package:flutter_test/flutter_test.dart';
import 'package:lottie/lottie.dart';
import 'package:lottie/src/model/key_path.dart';

/// A red 10x10 square, whose shapes have no name.
const _unnamedShapes = '''
{"ty": "rc", "p": {"a": 0, "k": [5, 5]}, "s": {"a": 0, "k": [10, 10]}, "r": {"a": 0, "k": 0}},
{"ty": "fl", "c": {"a": 0, "k": [1, 0, 0, 1]}, "o": {"a": 0, "k": 100}}''';

const _namedShapes = '''
{"ty": "rc", "nm": "Rect", "p": {"a": 0, "k": [5, 5]}, "s": {"a": 0, "k": [10, 10]}, "r": {"a": 0, "k": 0}},
{"ty": "fl", "nm": "Fill", "c": {"a": 0, "k": [1, 0, 0, 1]}, "o": {"a": 0, "k": 100}}''';

String _unnamedGroup(String shapes) =>
    '{"ty": "gr", "it": [$shapes, {"ty": "tr", "o": {"a": 0, "k": 100}}]}';

LottieComposition _composition(String shapes) {
  return LottieComposition.parseJsonBytes(
    utf8.encode('''
{
  "v": "5.12.0", "fr": 10, "ip": 0, "op": 10, "w": 10, "h": 10,
  "layers": [{
    "ty": 4, "nm": "Layer", "ind": 1, "ip": 0, "op": 10, "st": 0,
    "ks": {"o": {"a": 0, "k": 100}},
    "shapes": [$shapes]
  }]
}'''),
  );
}

/// The full key paths of the elements that [keys] resolves to.
List<List<String?>> _resolve(String shapes, List<String> keys) {
  var resolved = <KeyPath>[];
  LottieDrawable(_composition(shapes)).compositionLayer
      .resolveKeyPath(KeyPath(keys), 0, resolved, KeyPath([]));
  return [for (var keyPath in resolved) keyPath.keys];
}

/// The color of the center of the square.
Future<Color> _color(String shapes, ValueDelegate delegate) async {
  var drawable = LottieDrawable(_composition(shapes))
    ..delegates = LottieDelegates(values: [delegate]);
  var recorder = PictureRecorder();
  drawable.draw(Canvas(recorder), const Rect.fromLTWH(0, 0, 10, 10));
  var picture = recorder.endRecording();
  var image = await picture.toImage(10, 10);
  picture.dispose();
  var pixels = (await image.toByteData(
    format: ImageByteFormat.rawStraightRgba,
  ))!;
  image.dispose();
  var rgba = pixels.getUint32((5 * 10 + 5) * 4);
  return Color((rgba >> 8) | ((rgba & 0xff) << 24));
}

void main() {
  const blue = Color(0xff0000ff);

  group('Key paths of shapes without a name', () {
    var cases = <List<String>, List<List<String?>>>{
      ['**']: [
        ['Layer'],
        ['Layer', null],
        ['Layer', null],
      ],
      ['Layer', '**']: [
        ['Layer'],
        ['Layer', null],
        ['Layer', null],
      ],
      ['Layer', '*']: [
        ['Layer', null],
        ['Layer', null],
      ],
      ['**', 'Layer']: [
        ['Layer'],
      ],
      ['**', 'Fill']: [],
      ['Layer', 'Fill']: [],
      ['Layer', '']: [],
      ['Layer', 'null']: [],
    };
    cases.forEach((keys, expected) {
      test('$keys', () => expect(_resolve(_unnamedShapes, keys), expected));
    });
  });

  group('Key paths of a group without a name', () {
    var cases = <List<String>, List<List<String?>>>{
      ['**']: [
        ['Layer'],
        ['Layer', null],
        ['Layer', null, 'Rect'],
        ['Layer', null, 'Fill'],
      ],
      ['Layer', '**']: [
        ['Layer'],
        ['Layer', null],
        ['Layer', null, 'Rect'],
        ['Layer', null, 'Fill'],
      ],
      ['Layer', '*']: [
        ['Layer', null],
      ],
      ['**', 'Fill']: [
        ['Layer', null, 'Fill'],
      ],
      ['Layer', '*', 'Fill']: [
        ['Layer', null, 'Fill'],
      ],
      ['Layer', 'Fill']: [],
      ['Layer', 'Group', 'Fill']: [],
    };
    cases.forEach((keys, expected) {
      test(
        '$keys',
        () => expect(_resolve(_unnamedGroup(_namedShapes), keys), expected),
      );
    });
  });

  for (var keyPath in [
    ['**'],
    ['Layer', '**'],
  ]) {
    group('A delegate on $keyPath', () {
      test('applies to a shape without a name', () async {
        var delegate = ValueDelegate.color(keyPath, value: blue);
        expect(await _color(_unnamedShapes, delegate), blue);
      });

      test('applies to a shape in a group without a name', () async {
        var delegate = ValueDelegate.color(keyPath, value: blue);
        expect(await _color(_unnamedGroup(_unnamedShapes), delegate), blue);
      });

      test('applies to the transform of a group without a name', () async {
        var delegate = ValueDelegate.transformOpacity(keyPath, value: 50);
        // Half for the layer, and half for the group.
        expect(
          (await _color(_unnamedGroup(_namedShapes), delegate)).a,
          closeTo(0.25, 0.01),
        );
      });
    });
  }
}
