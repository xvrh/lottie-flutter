import 'dart:convert';
import 'dart:typed_data';
import 'dart:ui';

import 'package:flutter_test/flutter_test.dart';
import 'package:lottie/lottie.dart';

const _size = 200;

typedef _Json = Map<String, Object?>;

void main() {
  group('enableApplyingOpacityToLayers fades a group as a whole', () {
    for (var (name, scene) in <(String, _Json Function(Object opacity))>[
      ('without a transform', (o) => _shapes([_translucent(o)])),
      (
        'with a position',
        (o) => _shapes([
          _translucent(o, {
            'p': _value([100, 90]),
          }),
        ]),
      ),
      (
        'scaled up',
        (o) => _shapes([
          _translucent(o, {
            's': _value([250, 150]),
          }),
        ]),
      ),
      (
        'scaled down',
        (o) => _shapes([
          _translucent(o, {
            's': _value([50, 50]),
          }),
        ]),
      ),
      ('rotated', (o) => _shapes([_translucent(o, _rotated)])),
      (
        'skewed',
        (o) => _shapes([
          _translucent(o, {'sk': _value(20), 'sa': _value(30)}),
        ]),
      ),
      ('with a whole transform', (o) => _shapes([_translucent(o, _whole)])),
      (
        'in a transformed group',
        (o) => _shapes([
          _group([_translucent(o, _rotated)], _whole),
        ]),
      ),
      (
        'around a transformed group',
        (o) => _shapes([
          _group(
            [
              _group(_twoShapes, _rotated),
              _group([_rectangle(60, 60), _fill(0, 1, 0)]),
            ],
            {..._whole, 'o': o},
          ),
        ]),
      ),
      (
        'in a repeater',
        (o) => _shapes([
          _translucent(o, {
            'p': _value([10, 5]),
          }),
          _repeater(3, [0, 50]),
        ]),
      ),
      (
        'in a transformed layer',
        (o) => _shapes([_translucent(o, _rotated)], layerTransform: _whole),
      ),
      (
        'when its layer is the translucent one',
        (o) => _shapes(
          [
            _group([_rectangle(50, 50), _stroke(10), _fill(1, 0, 0)], _whole),
          ],
          layerTransform: {'o': o},
        ),
      ),
    ]) {
      test(name, () async {
        await _expectFadesAsAWhole(scene);
      });
    }

    test('on every frame of an animated opacity', () async {
      var animated = _drawable(
        _shapes([_translucent(_fadeIn, _whole)]),
        opacityToLayers: true,
      );
      for (var progress in [0.0, 0.25, 0.5, 0.5, 0.75, 0.25]) {
        animated.setProgress(progress);
        _expectSamePixels(
          await _draw(animated),
          await _draw(
            _drawable(_shapes([_translucent(_value(100), _whole)])),
            alpha: ((20 + 80 * progress) * 2.55).round(),
          ),
          reason: 'at $progress',
        );
      }
    });

    for (var (name, delegate) in [
      (
        'position',
        ValueDelegate.transformPosition([
          'Layer',
          'Translucent',
        ], value: const Offset(80, 60)),
      ),
      (
        'scale',
        ValueDelegate.transformScale([
          'Layer',
          'Translucent',
        ], value: const Offset(2, 2)),
      ),
      (
        'rotation',
        ValueDelegate.transformRotation(['Layer', 'Translucent'], value: 20),
      ),
    ]) {
      test('with a $name delegate', () async {
        await _expectFadesAsAWhole(
          (o) => _shapes([
            _translucent(o, {
              'p': _value([30, 20]),
            }),
          ]),
          delegates: [delegate],
        );
      });
    }

    test('without moving it', () async {
      var scene = _shapes([_translucent(_value(60), _whole)]);
      expect(
        _drawnArea(await _draw(_drawable(scene, opacityToLayers: true))),
        _drawnArea(await _draw(_drawable(scene))),
      );
    });
  });

  group('Nothing is cut off', () {
    for (var (name, items, transform) in <(String, List<_Json>, _Json)>[
      (
        'a stroke that is scaled up',
        [_rectangle(25, 25, 20), _stroke(8), _fill(1, 0, 0)],
        {
          's': _value([400, 400]),
        },
      ),
      (
        'a stroke that is scaled up on one axis',
        [_rectangle(25, 25, 20), _stroke(8), _fill(1, 0, 0)],
        {
          's': _value([100, 400]),
        },
      ),
      (
        'a stroke that is skewed',
        [_rectangle(0, 0), _stroke(20), _fill(1, 0, 0)],
        {
          'p': _value([100, 100]),
          'sk': _value(50),
        },
      ),
      (
        'the corners of a stroke that is rotated',
        [_rectangle(0, 0, 60), _stroke(20, miterLimit: 4), _fill(1, 0, 0)],
        {
          'p': _value([100, 100]),
          'r': _value(45),
        },
      ),
      (
        'the miter of a stroke',
        [
          _path([
            [30, 30],
            [130, 45],
            [30, 60],
          ], closed: true),
          _stroke(12, miterLimit: 20),
          _fill(1, 0, 0),
        ],
        {},
      ),
      (
        'the copies of a repeater',
        [
          _rectangle(20, 20),
          _fill(1, 0, 0),
          _repeater(4, [30, 30], offset: 2),
          _group([_rectangle(30, 30), _fill(0, 0, 1)]),
        ],
        {},
      ),
      (
        // The scale of each copy is a power of the scale: it is not a number
        // when it is negative and the offset has decimals.
        'the shapes next to a repeater whose copies have no valid scale',
        [
          _rectangle(20, 20),
          _stroke(4),
          _fill(1, 0, 0),
          _repeater(2, [30, 30], offset: 0.5, scale: [-100, 100]),
          _group([_rectangle(60, 60), _fill(0, 0, 1)]),
        ],
        {},
      ),
    ]) {
      test('$name, in a translucent group', () async {
        await _expectFadesAsAWhole(
          (o) => _shapes([
            _group(items, {...transform, 'o': o}),
          ]),
        );
      });

      test('$name, in a layer with a mask', () async {
        var shapes = [_group(items, transform)];
        _expectSamePixels(
          await _draw(_drawable(_shapes(shapes, masked: true))),
          await _draw(_drawable(_shapes(shapes))),
        );
      });
    }
  });
}

/// Compares a group at 60% with the same opaque group, drawn in a buffer that
/// has no bounds and that is faded to 60%.
Future<void> _expectFadesAsAWhole(
  _Json Function(Object opacity) scene, {
  List<ValueDelegate>? delegates,
}) async {
  _expectSamePixels(
    await _draw(
      _drawable(scene(_value(60)), opacityToLayers: true, delegates: delegates),
    ),
    await _draw(
      _drawable(scene(_value(100)), delegates: delegates),
      alpha: 153,
    ),
  );
}

void _expectSamePixels(Uint8List actual, Uint8List expected, {String? reason}) {
  expect(_drawnArea(expected), isNot(Rect.zero), reason: 'nothing is drawn');
  var differences = 0;
  for (var i = 0; i < expected.length; i++) {
    // The size of a buffer slightly changes the antialiasing of slanted edges.
    if ((actual[i] - expected[i]).abs() > 8) {
      differences++;
    }
  }
  expect(differences, 0, reason: reason);
}

Rect _drawnArea(Uint8List pixels) {
  var area = Rect.zero;
  for (var y = 0; y < _size; y++) {
    for (var x = 0; x < _size; x++) {
      if (pixels[(y * _size + x) * 4 + 3] > 2) {
        var pixel = Rect.fromLTWH(x.toDouble(), y.toDouble(), 1, 1);
        area = area == Rect.zero ? pixel : area.expandToInclude(pixel);
      }
    }
  }
  return area;
}

LottieDrawable _drawable(
  _Json json, {
  bool opacityToLayers = false,
  List<ValueDelegate>? delegates,
}) => LottieDrawable(
  LottieComposition.parseJsonBytes(utf8.encode(jsonEncode(json))),
  delegates: LottieDelegates(values: delegates),
)..isApplyingOpacityToLayersEnabled = opacityToLayers;

Future<Uint8List> _draw(LottieDrawable drawable, {int? alpha}) async {
  var recorder = PictureRecorder();
  var canvas = Canvas(recorder);
  if (alpha != null) {
    canvas.saveLayer(null, Paint()..color = Color.fromARGB(alpha, 0, 0, 0));
  }
  drawable.draw(canvas, Rect.fromLTWH(0, 0, _size + .0, _size + .0));
  if (alpha != null) {
    canvas.restore();
  }
  var image = await recorder.endRecording().toImage(_size, _size);
  return (await image.toByteData())!.buffer.asUint8List();
}

_Json _value(Object value) => {'a': 0, 'k': value};

final _fadeIn = {
  'a': 1,
  'k': [
    {
      't': 0,
      's': [20],
      'o': {'x': 0, 'y': 0},
      'i': {'x': 1, 'y': 1},
    },
    {
      't': 60,
      's': [100],
    },
  ],
};

final _rotated = {
  'p': _value([40, 10]),
  'r': _value(25),
};

final _whole = {
  'a': _value([30, 30]),
  'p': _value([80, 70]),
  's': _value([140, 110]),
  'r': _value(15),
  'sk': _value(10),
};

_Json _shapes(
  List<_Json> shapes, {
  _Json layerTransform = const {},
  bool masked = false,
}) => {
  'v': '5.7.4',
  'fr': 60,
  'ip': 0,
  'op': 60,
  'w': _size,
  'h': _size,
  'layers': [
    {
      'ty': 4,
      'nm': 'Layer',
      'ind': 1,
      'ip': 0,
      'op': 60,
      'ks': layerTransform,
      if (masked) ...{
        'hasMask': true,
        'masksProperties': [
          {
            'inv': false,
            'mode': 'a',
            'o': _value(100),
            'pt': _value(
              _bezier([
                [-_size, -_size],
                [2 * _size, -_size],
                [2 * _size, 2 * _size],
                [-_size, 2 * _size],
              ], closed: true),
            ),
          },
        ],
      },
      'shapes': shapes,
    },
  ],
};

_Json _group(
  List<_Json> items, [
  _Json transform = const {},
  String name = 'Group',
]) => {
  'ty': 'gr',
  'nm': name,
  'it': [
    ...items,
    {'ty': 'tr', ...transform},
  ],
};

/// Two shapes that overlap, so a group faded as a whole looks different from
/// each shape faded on its own.
final _twoShapes = [
  _group([_rectangle(30, 30), _fill(1, 0, 0)]),
  _group([_rectangle(40, 38), _fill(0, 0, 1)]),
];

_Json _translucent(Object opacity, [_Json transform = const {}]) =>
    _group(_twoShapes, {...transform, 'o': opacity}, 'Translucent');

_Json _rectangle(num x, num y, [num size = 30]) => {
  'ty': 'rc',
  'p': _value([x, y]),
  's': _value([size, size]),
  'r': _value(0),
};

_Json _path(List<List<num>> points, {bool closed = false}) => {
  'ty': 'sh',
  'ks': _value(_bezier(points, closed: closed)),
};

_Json _bezier(List<List<num>> points, {required bool closed}) => {
  'c': closed,
  'v': points,
  'i': [
    for (var _ in points) [0, 0],
  ],
  'o': [
    for (var _ in points) [0, 0],
  ],
};

_Json _fill(num r, num g, num b) => {
  'ty': 'fl',
  'c': _value([r, g, b, 1]),
  'o': _value(100),
};

_Json _stroke(num width, {num miterLimit = 1}) => {
  'ty': 'st',
  'c': _value([0, 0, 1, 1]),
  'o': _value(100),
  'w': _value(width),
  'lc': 1,
  'lj': 1,
  'ml': miterLimit,
};

_Json _repeater(
  int copies,
  List<num> position, {
  num offset = 0,
  List<num> scale = const [100, 100],
}) => {
  'ty': 'rp',
  'c': _value(copies),
  'o': _value(offset),
  'm': 1,
  'tr': {
    'ty': 'tr',
    'p': _value(position),
    's': _value(scale),
    'so': _value(100),
    'eo': _value(100),
  },
};
