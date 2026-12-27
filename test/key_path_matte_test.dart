import 'dart:convert';
import 'dart:ui';

import 'package:flutter_test/flutter_test.dart';
import 'package:lottie/lottie.dart';
import 'package:lottie/src/model/key_path.dart';

/// A 10x10 square in a group named `Shape`, with a fill named `Fill`.
String _square(String name, int index, {double x = 5, String matte = ''}) =>
    '''
{
  "ty": 4, "nm": "$name", "ind": $index, "ip": 0, "op": 10, "st": 0, $matte
  "ks": {"o": {"a": 0, "k": 100}, "p": {"a": 0, "k": [$x, 5]}},
  "shapes": [{
    "ty": "gr", "nm": "Shape", "it": [
      {"ty": "rc", "nm": "Rect", "p": {"a": 0, "k": [0, 0]}, "s": {"a": 0, "k": [10, 10]}, "r": {"a": 0, "k": 0}},
      {"ty": "fl", "nm": "Fill", "c": {"a": 0, "k": [1, 0, 0, 1]}, "o": {"a": 0, "k": 100}},
      {"ty": "tr", "o": {"a": 0, "k": 100}}
    ]
  }]
}''';

String _preComp(String name, int index, {String matte = ''}) =>
    '''
{
  "ty": 0, "nm": "$name", "ind": $index, "ip": 0, "op": 10, "st": 0, $matte
  "refId": "pre", "w": 20, "h": 10, "ks": {"o": {"a": 0, "k": 100}}
}''';

const _isMatte = '"td": 1,';
const _hasMatte = '"tt": 1,';

/// `OTHER` on the left, next to `MATTED`, which `MATTE` cuts out.
final _flat = [
  _square('OTHER', 1),
  _square('MATTE', 2, x: 15, matte: _isMatte),
  _square('MATTED', 3, x: 15, matte: _hasMatte),
];

LottieComposition _composition(List<String> layers) {
  return LottieComposition.parseJsonBytes(
    utf8.encode('''
{
  "v": "5.12.0", "fr": 10, "ip": 0, "op": 10, "w": 20, "h": 10,
  "layers": [${layers.join(',')}],
  "assets": [{"id": "pre", "layers": [${_flat.join(',')}]}]
}'''),
  );
}

/// The elements that [keys] resolves to, without the content of the groups.
List<String> _resolve(LottieComposition composition, List<String> keys) {
  var resolved = <KeyPath>[];
  LottieDrawable(composition).compositionLayer
      .resolveKeyPath(KeyPath(keys), 0, resolved, KeyPath([]));
  return [for (var keyPath in resolved) keyPath.keys.join('/')];
}

List<String> _layer(String path) => [path, ..._content(path)];

List<String> _content(String path) => [
  '$path/Shape',
  '$path/Shape/Rect',
  '$path/Shape/Fill',
];

/// The alpha of the center of `OTHER` and of `MATTED`.
Future<(int, int)> _alphas(List<ValueDelegate> delegates) async {
  var drawable = LottieDrawable(_composition(_flat))
    ..delegates = LottieDelegates(values: delegates);
  var recorder = PictureRecorder();
  drawable.draw(Canvas(recorder), const Rect.fromLTWH(0, 0, 20, 10));
  var image = await recorder.endRecording().toImage(20, 10);
  var pixels = (await image.toByteData())!;
  image.dispose();
  int alpha(int x) => pixels.getUint8((5 * 20 + x) * 4 + 3);
  return (alpha(5), alpha(15));
}

void main() {
  group('Key paths next to a matte', () {
    var composition = _composition(_flat);
    var cases = <List<String>, List<String>>{
      ['OTHER', '**']: _layer('OTHER'),
      ['OTHER', '*']: ['OTHER/Shape'],
      ['OTHER', 'Shape', 'Fill']: ['OTHER/Shape/Fill'],
      ['OTHER', '**', 'Fill']: ['OTHER/Shape/Fill'],
      ['MATTED', '**']: _layer('MATTED'),
      ['MATTED', 'Shape', 'Fill']: ['MATTED/Shape/Fill'],
      ['MATTE']: ['MATTE'],
      ['MATTE', '**']: _layer('MATTE'),
      ['MATTE', 'Shape', 'Fill']: ['MATTE/Shape/Fill'],
      ['UNKNOWN', '**']: [],
      ['**']: [..._layer('OTHER'), ..._layer('MATTE'), ..._layer('MATTED')],
      ['*']: ['OTHER', 'MATTE', 'MATTED'],
      ['**', 'MATTE']: ['MATTE'],
      ['**', 'MATTE', '**']: _layer('MATTE'),
      ['**', 'Fill']: [
        'OTHER/Shape/Fill',
        'MATTE/Shape/Fill',
        'MATTED/Shape/Fill',
      ],
      ['*', 'Shape', 'Fill']: [
        'OTHER/Shape/Fill',
        'MATTE/Shape/Fill',
        'MATTED/Shape/Fill',
      ],
    };
    cases.forEach((keys, expected) {
      test('$keys', () => expect(_resolve(composition, keys), expected));
    });
  });

  group('Key paths next to a matte in a pre-composition', () {
    var composition = _composition([_preComp('PRE', 1)]);
    var cases = <List<String>, List<String>>{
      ['PRE']: ['PRE'],
      ['PRE', 'OTHER', '**']: _layer('PRE/OTHER'),
      ['PRE', 'MATTED', '**']: _layer('PRE/MATTED'),
      ['PRE', 'MATTE', '**']: _layer('PRE/MATTE'),
      ['PRE', '*', 'Shape']: [
        'PRE/OTHER/Shape',
        'PRE/MATTE/Shape',
        'PRE/MATTED/Shape',
      ],
      ['*', 'OTHER', '**']: _layer('PRE/OTHER'),
      ['**', 'OTHER', '**']: _layer('PRE/OTHER'),
      ['**', 'MATTE']: ['PRE/MATTE'],
      ['**', 'PRE']: ['PRE'],
      ['OTHER', '**']: [],
    };
    cases.forEach((keys, expected) {
      test('$keys', () => expect(_resolve(composition, keys), expected));
    });
  });

  group('Key paths next to a pre-composition used as a matte', () {
    var composition = _composition([
      _square('OTHER', 1),
      _preComp('PRE', 2, matte: _isMatte),
      _square('MATTED', 3, matte: _hasMatte),
    ]);
    var cases = <List<String>, List<String>>{
      ['OTHER', '**']: _layer('OTHER'),
      ['MATTED', '**']: _layer('MATTED'),
      ['PRE', 'OTHER', '**']: _layer('PRE/OTHER'),
      ['PRE', 'MATTE', '**']: _layer('PRE/MATTE'),
      ['**', 'PRE']: ['PRE'],
      ['**', 'MATTE']: ['PRE/MATTE'],
    };
    cases.forEach((keys, expected) {
      test('$keys', () => expect(_resolve(composition, keys), expected));
    });
  });

  test('Hiding a layer keeps the layers with a matte', () async {
    expect(await _alphas([]), (255, 255));
    expect(await _alphas([_hide('OTHER')]), (0, 255));
    expect(await _alphas([_hide('MATTED')]), (255, 0));
    expect(await _alphas([_hide('MATTE')]), (255, 0));
    expect(await _alphas([_hide('OTHER'), _hide('MATTED')]), (0, 0));
  });
}

ValueDelegate _hide(String layer) =>
    ValueDelegate.opacity([layer, '**'], value: 0);
