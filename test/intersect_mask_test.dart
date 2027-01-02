import 'dart:convert';
import 'dart:typed_data';
import 'dart:ui';

import 'package:flutter_test/flutter_test.dart';
import 'package:lottie/lottie.dart';

void main() {
  for (var (name, masks, expected) in [
    ('alone', [_mask('i', _first)], [0, 255, 255, 0]),
    ('inverted', [_mask('i', _first, inverted: true)], [255, 0, 0, 255]),
    ('translucent', [_mask('i', _first, opacity: 50)], [0, 128, 128, 0]),
    (
      'after a mask set to None',
      [_mask('n', _second), _mask('i', _first)],
      [0, 255, 255, 0],
    ),
    (
      'before a mask set to None',
      [_mask('i', _first), _mask('n', _second)],
      [0, 255, 255, 0],
    ),
    (
      'before another one',
      [_mask('i', _first), _mask('i', _second)],
      [0, 0, 255, 0],
    ),
    (
      'before an inverted one',
      [_mask('i', _first), _mask('i', _second, inverted: true)],
      [0, 255, 0, 0],
    ),
    (
      'before an add mask',
      [_mask('i', _first), _mask('a', _second)],
      [0, 255, 255, 255],
    ),
    (
      'before a subtract mask',
      [_mask('i', _first), _mask('s', _second)],
      [0, 255, 0, 0],
    ),
    (
      'after an add mask',
      [_mask('a', _first), _mask('i', _second)],
      [0, 0, 255, 0],
    ),
    (
      'after an add mask at 0%',
      [_mask('a', _first, opacity: 0), _mask('i', _second)],
      [0, 0, 0, 0],
    ),
    (
      'after a subtract mask',
      [_mask('s', _first), _mask('i', _second)],
      [0, 0, 0, 255],
    ),
  ]) {
    test('An intersect mask $name', () async {
      var pixels = await _draw(await _load(_solid(masks: masks)));
      expect(
        [
          for (var (x, y) in [(5, 5), (25, 25), (50, 50), (75, 75)])
            _alpha(pixels, x, y),
        ],
        [for (var alpha in expected) closeTo(alpha, 1)],
      );
    });
  }

  test('An inverted intersect mask on a translucent layer with an effect '
      'does not apply the opacity twice', () async {
    var pixels = await _draw(
      await _load({
        ..._solid(opacity: 50, masks: [_mask('i', _first, inverted: true)]),
        'ef': [_blur],
      }),
    );
    expect(_alpha(pixels, 35, 35), 0);
    expect(_alpha(pixels, 80, 80), closeTo(128, 1));
  });

  test('An intersect mask that covers the layer keeps its edges', () async {
    Future<Uint8List> draw(List<_Json> masks, {double scale = 1}) async =>
        _draw(
          await _load(_solid(size: 50, position: 10.5, masks: masks)),
          scale: scale,
        );

    var mask = _mask('i', (-50, 250));
    var unmasked = await draw([]);
    expect(_alpha(unmasked, 10, 30), closeTo(128, 1));
    expect(await draw([mask]), unmasked);
    expect(await draw([mask], scale: 0.25), await draw([], scale: 0.25));
  });

  test(
    'A first intersect mask needs no more buffers than another one',
    () async {
      Future<int> buffers(List<_Json> masks) async {
        var canvas = _BufferCountingCanvas();
        (await _load(_solid(masks: masks))).draw(canvas, _rect);
        return canvas.buffers;
      }

      expect(await buffers([_mask('a', _first)]), 2);
      expect(await buffers([_mask('a', _first), _mask('i', _second)]), 3);
      expect(await buffers([_mask('i', _first)]), 3);
    },
  );
}

typedef _Json = Map<String, Object?>;

const _rect = Rect.fromLTWH(0, 0, 100, 100);

/// Two squares that overlap, from the first to the second coordinate.
const _first = (10, 60), _second = (40, 90);

_Json _value(Object value) => {'a': 0, 'k': value};

_Json _mask(
  String mode,
  (int, int) square, {
  bool inverted = false,
  int opacity = 100,
}) {
  var (start, end) = square;
  return {
    'mode': mode,
    'inv': inverted,
    'o': _value(opacity),
    'pt': _value({
      'c': true,
      'v': [
        [start, start],
        [start, end],
        [end, end],
        [end, start],
      ],
      'i': List.filled(4, [0, 0]),
      'o': List.filled(4, [0, 0]),
    }),
  };
}

_Json _solid({
  int size = 100,
  double position = 0,
  int opacity = 100,
  List<_Json> masks = const [],
}) => {
  'ty': 1,
  'ip': 0,
  'op': 60,
  'st': 0,
  'ks': {
    'o': _value(opacity),
    'p': _value([position, position]),
  },
  'sw': size,
  'sh': size,
  'sc': '#ff0000',
  'hasMask': masks.isNotEmpty,
  'masksProperties': masks,
};

final _blur = {
  'ty': 29,
  'nm': 'Gaussian Blur',
  'ef': [
    {'ty': 0, 'nm': 'Blurriness', 'v': _value(5)},
  ],
};

Future<LottieDrawable> _load(_Json layer) async {
  var json = {
    'v': '5.7.4',
    'fr': 60,
    'ip': 0,
    'op': 60,
    'w': 100,
    'h': 100,
    'layers': [layer],
  };
  return LottieDrawable(
    await LottieComposition.fromBytes(utf8.encode(jsonEncode(json))),
  );
}

Future<Uint8List> _draw(LottieDrawable drawable, {double scale = 1}) async {
  var recorder = PictureRecorder();
  drawable.draw(Canvas(recorder)..scale(scale), _rect);
  var image = await recorder.endRecording().toImage(100, 100);
  return (await image.toByteData())!.buffer.asUint8List();
}

int _alpha(Uint8List pixels, int x, int y) => pixels[(y * 100 + x) * 4 + 3];

class _BufferCountingCanvas extends TestRecordingCanvas {
  int get buffers =>
      invocations.where((i) => i.invocation.memberName == #saveLayer).length;

  @override
  Rect getLocalClipBounds() => _rect;
}
