import 'dart:convert';
import 'dart:math';
import 'dart:typed_data';

import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lottie/lottie.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test(
    'gaussian blur and drop shadow are not reported as unsupported',
    () async {
      var composition = await LottieComposition.fromBytes(
        _bytes(_blurAnimation(12)),
      );
      expect(
        composition.warnings.where(
          (warning) => warning.contains('layer effects'),
        ),
        isEmpty,
      );
    },
  );

  test('other layer effects are still reported', () async {
    var composition = await LottieComposition.fromBytes(
      _bytes(
        _composition([
          _shape(effects: [_strokeEffect()]),
        ]),
      ),
    );
    expect(
      composition.warnings.any((warning) => warning.contains('Stroke')),
      isTrue,
    );
  });

  testWidgets('gaussian blur spreads past the shape', (tester) async {
    await _pumpLottie(tester, _bytes(_blurAnimation(40)));
    var pixels = await _pixels(tester);
    var center = _pixel(pixels, 50, 50);
    var halo = _pixel(pixels, 50, 28);
    var corner = _pixel(pixels, 2, 2);

    expect(center.a, greaterThan(60));
    expect(halo.a, greaterThan(10));
    expect(halo.a, lessThan(center.a));
    expect(corner.a, lessThan(15));
  });

  testWidgets('a large gaussian blur stays a soft halo', (tester) async {
    await _pumpLottie(tester, _bytes(_blurAnimation(200)));
    var pixels = await _pixels(tester);
    var center = _pixel(pixels, 50, 50);
    var halo = _pixel(pixels, 50, 8);

    expect(center.a, greaterThan(0));
    expect(halo.a, greaterThan(0));
  });

  testWidgets('drop shadow on a nested precomp is drawn once', (tester) async {
    await _pumpLottie(tester, _bytes(_nestedShadow()));
    var pixels = await _pixels(tester);
    var shape = _pixel(pixels, 50, 50);
    var shadow = _pixel(pixels, 72, 50);
    var clear = _pixel(pixels, 72, 20);

    expect(shape.a, greaterThan(200));
    expect(shadow.a, greaterThan(40));
    expect(shadow.r, lessThan(40));
    expect(clear.a, lessThan(15));
  });

  testWidgets('gaussian blur scales with the animation', (tester) async {
    await _pumpLottie(tester, _bytes(_blurAnimation(20)));
    var small = await _pixels(tester);
    await _pumpLottie(tester, _bytes(_blurAnimation(20)), size: 200);
    var large = await _pixels(tester);

    // Drawn twice as large, the halo fades over twice the distance.
    for (var y in [16, 22, 28, 34]) {
      expect(
        _pixel(large, 100, y * 2, width: 200).a,
        closeTo(_pixel(small, 50, y).a, 8),
      );
    }
  });

  testWidgets('drop shadow scales with the animation', (tester) async {
    await _pumpLottie(tester, _bytes(_nestedShadow()));
    var small = await _pixels(tester);
    await _pumpLottie(tester, _bytes(_nestedShadow()), size: 200);
    var large = await _pixels(tester);

    for (var x in [66, 72, 78, 84, 90]) {
      expect(
        _pixel(large, x * 2, 100, width: 200).a,
        closeTo(_pixel(small, x, 50).a, 16),
      );
    }
  });

  testWidgets('a removed blur delegate leaves no blur', (tester) async {
    var bytes = _bytes(_composition([_shape()]));
    // The same composition keeps the same drawable between the pumps.
    var composition = await LottieComposition.fromBytes(bytes);
    await _pumpLottie(tester, bytes, composition: composition);
    var plain = await _pixels(tester);
    await _pumpLottie(
      tester,
      bytes,
      composition: composition,
      delegates: LottieDelegates(
        values: [
          ValueDelegate.blurRadius(['**'], value: 20),
        ],
      ),
    );
    var blurred = await _pixels(tester);
    await _pumpLottie(
      tester,
      bytes,
      composition: composition,
      delegates: const LottieDelegates(),
    );
    var removed = await _pixels(tester);

    expect(blurred.buffer.asUint8List(), isNot(plain.buffer.asUint8List()));
    expect(removed.buffer.asUint8List(), plain.buffer.asUint8List());
  });

  testWidgets('blur still applies when the layer is masked', (tester) async {
    await _pumpLottie(tester, _bytes(_maskedBlur()));
    var pixels = await _pixels(tester);
    var center = _pixel(pixels, 52, 50).a;
    var edge = _pixel(pixels, 20, 50).a;
    // A masked square with no blur would be fully opaque on the visible side.
    expect(center, greaterThan(10));
    expect(center, lessThan(80));
    expect(edge, lessThan(center));
  });

  testWidgets('a blur does not fade at the edge of the canvas', (tester) async {
    var layer = _solid(left: -100, width: 300, effects: [_gaussianBlur(20)]);
    await _pumpLottie(tester, _bytes(_composition([layer])));
    var pixels = await _pixels(tester);

    for (var x in [0, 5, 95, 99]) {
      expect(_pixel(pixels, x, 50).a, closeTo(_pixel(pixels, 50, 50).a, 1));
    }
  });

  testWidgets('a blur spreads in from outside of the canvas', (tester) async {
    // The shape ends 2 pixels before the canvas.
    var layer = _shape(effects: [_gaussianBlur(40)]);
    layer['ks'] = _transform(position: [-12, 50, 0]);
    await _pumpLottie(tester, _bytes(_composition([layer])));
    var pixels = await _pixels(tester);

    expect(_pixel(pixels, 0, 50).a, greaterThan(40));
    expect(_pixel(pixels, 60, 50).a, 0);
  });

  for (var isMasked in [false, true]) {
    testWidgets('a shadow does not show through a translucent layer '
        '(masked: $isMasked)', (tester) async {
      var layer = _shape(effects: [_dropShadow(distance: 5)]);
      layer['ks'] = _transform(opacity: 50);
      if (isMasked) {
        layer['masksProperties'] = [_mask(100, 100)];
      }
      await _pumpLottie(tester, _bytes(_composition([layer])));
      var pixels = await _pixels(tester);

      // White at 50%, with premultiplied alpha.
      var content = _pixel(pixels, 55, 55);
      expect(content.a, closeTo(127, 1));
      expect(content.r, closeTo(127, 1));
      var shadow = _pixel(pixels, 62, 55);
      expect(shadow.a, closeTo(127, 3));
      expect(shadow.r, 0);
    });
  }

  testWidgets('a shadow falls inside of a matte next to its layer', (
    tester,
  ) async {
    await _pumpLottie(
      tester,
      _bytes(
        _composition([
          _solid(left: 50, width: 50)..['td'] = 1,
          _solid(left: 20, width: 20, effects: [_dropShadow(distance: 40)])
            ..['tt'] = 1,
        ]),
      ),
    );
    var pixels = await _pixels(tester);

    expect(_pixel(pixels, 30, 50).a, 0);
    expect(_pixel(pixels, 70, 50).a, greaterThan(250));
  });

  for (var (name, effect) in [
    ('blur', (List<String> path) => ValueDelegate.blurRadius(path, value: 20)),
    (
      'drop shadow',
      (List<String> path) => ValueDelegate.dropShadow(
        path,
        value: const DropShadow(
          color: Color(0xff000000),
          direction: 90,
          distance: 20,
          radius: 5,
        ),
      ),
    ),
  ]) {
    for (var shape in ['Fill', 'Stroke', 'Gradient']) {
      testWidgets('a $name delegate on a ${shape.toLowerCase()} applies to its '
          'layer', (tester) async {
        var bytes = _bytes(
          _composition([
            _shape(paints: [shape]),
          ]),
        );
        await _pumpLottie(tester, bytes);
        var plain = await _pixels(tester);

        Future<ByteData> withDelegate(List<String> path) async {
          await _pumpLottie(
            tester,
            bytes,
            delegates: LottieDelegates(values: [effect(path)]),
          );
          return _pixels(tester);
        }

        var onShape = await withDelegate(['shape', 'Group', shape]);
        var onLayer = await withDelegate(['shape']);
        var onAll = await withDelegate(['**']);

        expect(onShape.buffer.asUint8List(), isNot(plain.buffer.asUint8List()));
        expect(onShape.buffer.asUint8List(), onLayer.buffer.asUint8List());
        expect(onAll.buffer.asUint8List(), onLayer.buffer.asUint8List());
      });
    }
  }

  group('A layer with one fill', () {
    // A second fill, invisible, turns the shortcut of the single fill off.
    Future<(ByteData, ByteData)> withAndWithoutShortcut(
      WidgetTester tester,
      Map<String, Object?> Function(List<String> paints) layer, {
      List<Map<String, Object?>> above = const [],
      LottieDelegates? delegates,
    }) async {
      var results = <ByteData>[];
      for (var paints in [
        ['Fill'],
        ['Fill', 'Invisible'],
      ]) {
        await _pumpLottie(
          tester,
          _bytes(_composition([...above, layer(paints)])),
          delegates: delegates,
        );
        results.add(await _pixels(tester));
      }
      return (results[0], results[1]);
    }

    for (var (name, effect, transform) in [
      ('a blur', _gaussianBlur(20), _transform()),
      ('a translucent blur', _gaussianBlur(20), _transform(opacity: 40)),
      ('a horizontal blur', _gaussianBlur(20, dimensions: 2), _transform()),
      ('a shadow', _dropShadow(softness: 30), _transform()),
      (
        'a translucent shadow',
        _dropShadow(softness: 30),
        _transform(opacity: 40),
      ),
      (
        'a rotated and scaled shadow',
        _dropShadow(softness: 20),
        _transform(rotation: 30, scale: [150, 150, 100]),
      ),
      (
        'a stretched blur',
        _gaussianBlur(20),
        _transform(rotation: 30, scale: [200, 50, 100]),
      ),
      (
        'a stretched shadow',
        _dropShadow(softness: 20),
        _transform(scale: [200, 50, 100]),
      ),
    ]) {
      testWidgets('draws $name like any other layer', (tester) async {
        var (fill, full) = await withAndWithoutShortcut(
          tester,
          (paints) =>
              _shape(effects: [effect], paints: paints)..['ks'] = transform,
        );
        _expectSamePixels(fill, full);
      });
    }

    testWidgets('draws both effects like any other layer', (tester) async {
      for (var effects in [
        [_gaussianBlur(10), _dropShadow()],
        [_dropShadow(), _gaussianBlur(10)],
      ]) {
        var (fill, full) = await withAndWithoutShortcut(
          tester,
          (paints) => _shape(effects: effects, paints: paints),
        );
        _expectSamePixels(fill, full);
      }
    });

    testWidgets('spreads into a matte like any other layer', (tester) async {
      var (fill, full) = await withAndWithoutShortcut(
        tester,
        (paints) =>
            _shape(effects: [_dropShadow(softness: 20)], paints: paints)
              ..['tt'] = 1,
        above: [_solid(left: 55, width: 45)..['td'] = 1],
      );
      _expectSamePixels(fill, full);
    });

    testWidgets('keeps its color filter', (tester) async {
      var (fill, full) = await withAndWithoutShortcut(
        tester,
        (paints) =>
            _shape(effects: [_dropShadow(softness: 20)], paints: paints),
        delegates: LottieDelegates(
          values: [
            ValueDelegate.colorFilter([
              'shape',
              'Group',
              'Fill',
            ], value: const ColorFilter.mode(Colors.red, BlendMode.srcATop)),
          ],
        ),
      );
      expect(_pixel(fill, 50, 50).g, lessThan(100));
      _expectSamePixels(fill, full);
    });

    test('needs no offscreen buffer', () async {
      Future<int> buffers(Map<String, Object?> effect, String paint) async {
        var composition = await LottieComposition.fromBytes(
          _bytes(
            _composition([
              _shape(effects: [effect], paints: [paint]),
            ]),
          ),
        );
        var canvas = _BufferCountingCanvas();
        (LottieDrawable(
          composition,
        )..setProgress(0)).draw(canvas, const Rect.fromLTWH(0, 0, 100, 100));
        return canvas.buffers;
      }

      for (var effect in [_gaussianBlur(20), _dropShadow()]) {
        expect(await buffers(effect, 'Fill'), 0);
        expect(await buffers(effect, 'Stroke'), 1);
      }
    });
  });
}

class _BufferCountingCanvas extends TestRecordingCanvas {
  int get buffers =>
      invocations.where((i) => i.invocation.memberName == #saveLayer).length;

  @override
  Rect getLocalClipBounds() => const Rect.fromLTWH(0, 0, 100, 100);
}

/// The two ways to blur are not computed with the same precision.
void _expectSamePixels(ByteData actual, ByteData expected) {
  var largest = 0;
  for (var i = 0; i < expected.lengthInBytes; i++) {
    largest = max(largest, (actual.getUint8(i) - expected.getUint8(i)).abs());
  }
  expect(largest, lessThanOrEqualTo(8));
}

Future<void> _pumpLottie(
  WidgetTester tester,
  List<int> bytes, {
  double size = 100,
  LottieComposition? composition,
  LottieDelegates? delegates,
}) async {
  tester.view.physicalSize = Size(size, size);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);

  composition ??= await LottieComposition.fromBytes(bytes);
  await tester.pumpWidget(
    RepaintBoundary(
      key: const Key('capture'),
      child: ColoredBox(
        color: const Color(0x00000000),
        child: Lottie(
          composition: composition,
          animate: false,
          fit: BoxFit.fill,
          delegates: delegates,
        ),
      ),
    ),
  );
  await tester.pump();
}

Future<ByteData> _pixels(WidgetTester tester) async {
  var boundary = tester.renderObject<RenderRepaintBoundary>(
    find.byKey(const Key('capture')),
  );
  var image = await tester.runAsync(() => boundary.toImage());
  var data = await tester.runAsync(() => image!.toByteData());
  image!.dispose();
  return data!;
}

_Rgba _pixel(ByteData data, int x, int y, {int width = 100}) {
  var offset = (y * width + x) * 4;
  return _Rgba(
    data.getUint8(offset),
    data.getUint8(offset + 1),
    data.getUint8(offset + 2),
    data.getUint8(offset + 3),
  );
}

class _Rgba {
  final int r;
  final int g;
  final int b;
  final int a;

  _Rgba(this.r, this.g, this.b, this.a);
}

List<int> _bytes(Map<String, Object?> composition) {
  return utf8.encode(jsonEncode(composition));
}

Map<String, Object?> _blurAnimation(num blurriness) {
  return _composition([
    _shape(effects: [_gaussianBlur(blurriness)]),
  ]);
}

Map<String, Object?> _nestedShadow() {
  return _composition(
    [
      _precomp(name: 'outer', refId: 'mid', effects: [_dropShadow()]),
    ],
    assets: [
      _asset('mid', [_precomp(name: 'inner precomp', refId: 'inner')]),
      _asset('inner', [_shape()]),
    ],
  );
}

Map<String, Object?> _composition(
  List<Map<String, Object?>> layers, {
  List<Map<String, Object?>> assets = const [],
}) {
  return {
    'v': '5.7.0',
    'fr': 30,
    'ip': 0,
    'op': 30,
    'w': 100,
    'h': 100,
    'nm': 'effects',
    'ddd': 0,
    'assets': assets,
    'layers': layers,
  };
}

Map<String, Object?> _asset(String id, List<Map<String, Object?>> layers) {
  return {'id': id, 'layers': layers};
}

Map<String, Object?> _gaussianBlur(num blurriness, {int dimensions = 1}) {
  return {
    'ty': 29,
    'nm': 'Gaussian Blur',
    'en': 1,
    'ef': [
      {
        'ty': 0,
        'nm': 'Blurriness',
        'v': {'a': 0, 'k': blurriness},
      },
      {
        'ty': 7,
        'nm': 'Blur Dimensions',
        'v': {'a': 0, 'k': dimensions},
      },
    ],
  };
}

Map<String, Object?> _strokeEffect() {
  return {'ty': 5, 'nm': 'Stroke', 'en': 1, 'ef': <Object?>[]};
}

Map<String, Object?> _dropShadow({num distance = 20, num softness = 2}) {
  return {
    'ty': 25,
    'nm': 'Drop Shadow',
    'en': 1,
    'ef': [
      {
        'ty': 2,
        'nm': 'Shadow Color',
        'v': {
          'a': 0,
          'k': [0, 0, 0],
        },
      },
      {
        'ty': 0,
        'nm': 'Opacity',
        'v': {'a': 0, 'k': 255},
      },
      {
        'ty': 1,
        'nm': 'Direction',
        'v': {'a': 0, 'k': 90},
      },
      {
        'ty': 0,
        'nm': 'Distance',
        'v': {'a': 0, 'k': distance},
      },
      {
        'ty': 0,
        'nm': 'Softness',
        'v': {'a': 0, 'k': softness},
      },
      {
        'ty': 7,
        'nm': 'Shadow Only',
        'v': {'a': 0, 'k': 0},
      },
    ],
  };
}

Map<String, Object?> _maskedBlur() {
  var layer = _shape(effects: [_gaussianBlur(24)]);
  layer['masksProperties'] = [_mask(50, 100)];
  return _composition([layer]);
}

/// A mask that keeps the top left of the layer's parent.
Map<String, Object?> _mask(num width, num height) {
  var flat = [
    for (var i = 0; i < 4; i++) [0, 0],
  ];
  return {
    'inv': false,
    'mode': 'a',
    'pt': {
      'a': 0,
      'k': {
        'i': flat,
        'o': flat,
        'v': [
          [0, 0],
          [width, 0],
          [width, height],
          [0, height],
        ],
        'c': true,
      },
    },
    'o': {'a': 0, 'k': 100},
    'nm': 'Mask 1',
  };
}

/// As high as the composition.
Map<String, Object?> _solid({
  required int left,
  required int width,
  List<Map<String, Object?>> effects = const [],
}) {
  return {
    'ddd': 0,
    'ty': 1,
    'nm': 'solid',
    'sr': 1,
    'ks': _transform(position: [left, 0, 0]),
    'ao': 0,
    if (effects.isNotEmpty) 'ef': effects,
    'sw': width,
    'sh': 100,
    'sc': '#ffffff',
    'ip': 0,
    'op': 30,
    'st': 0,
    'bm': 0,
  };
}

Map<String, Object?> _shape({
  List<Map<String, Object?>> effects = const [],
  List<String> paints = const ['Fill'],
}) {
  return {
    'ddd': 0,
    'ind': 1,
    'ty': 4,
    'nm': 'shape',
    'sr': 1,
    'ks': _transform(),
    'ao': 0,
    if (effects.isNotEmpty) 'ef': effects,
    'shapes': [
      {
        'ty': 'gr',
        'nm': 'Group',
        'it': [
          {
            'ty': 'rc',
            'd': 1,
            's': {
              'a': 0,
              'k': [20, 20],
            },
            'p': {
              'a': 0,
              'k': [0, 0],
            },
            'r': {'a': 0, 'k': 0},
            'nm': 'Rect',
          },
          ...paints.map(_paint),
          {
            'ty': 'tr',
            'p': {
              'a': 0,
              'k': [0, 0],
            },
            'a': {
              'a': 0,
              'k': [0, 0],
            },
            's': {
              'a': 0,
              'k': [100, 100],
            },
            'r': {'a': 0, 'k': 0},
            'o': {'a': 0, 'k': 100},
            'sk': {'a': 0, 'k': 0},
            'sa': {'a': 0, 'k': 0},
            'nm': 'Transform',
          },
        ],
      },
    ],
    'ip': 0,
    'op': 30,
    'st': 0,
    'bm': 0,
  };
}

Map<String, Object?> _paint(String name) {
  var white = {
    'a': 0,
    'k': [1, 1, 1, 1],
  };
  return {
    // The parser needs the type first.
    ...switch (name) {
      'Fill' || 'Invisible' => {'ty': 'fl', 'c': white, 'r': 1},
      'Stroke' => {
        'ty': 'st',
        'c': white,
        'w': {'a': 0, 'k': 6},
        'lc': 1,
        'lj': 1,
        'ml': 4,
      },
      _ => {
        'ty': 'gf',
        't': 1,
        'r': 1,
        'g': {
          'p': 2,
          'k': {
            'a': 0,
            'k': [0, 1, 1, 1, 1, 1, 0, 0],
          },
        },
        's': {
          'a': 0,
          'k': [-10, 0],
        },
        'e': {
          'a': 0,
          'k': [10, 0],
        },
      },
    },
    'nm': name,
    'o': {'a': 0, 'k': name == 'Invisible' ? 0 : 100},
  };
}

Map<String, Object?> _precomp({
  required String name,
  required String refId,
  List<Map<String, Object?>> effects = const [],
}) {
  return {
    'ddd': 0,
    'ind': 1,
    'ty': 0,
    'nm': name,
    'refId': refId,
    'sr': 1,
    'ks': _transform(position: [0, 0, 0]),
    'ao': 0,
    if (effects.isNotEmpty) 'ef': effects,
    'w': 100,
    'h': 100,
    'ip': 0,
    'op': 30,
    'st': 0,
    'bm': 0,
  };
}

Map<String, Object?> _transform({
  List<num> position = const [50, 50, 0],
  List<num> scale = const [100, 100, 100],
  num opacity = 100,
  num rotation = 0,
}) {
  return {
    'o': {'a': 0, 'k': opacity},
    'r': {'a': 0, 'k': rotation},
    'p': {'a': 0, 'k': position},
    'a': {
      'a': 0,
      'k': [0, 0, 0],
    },
    's': {'a': 0, 'k': scale},
  };
}
