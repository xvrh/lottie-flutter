import 'dart:convert';
import 'dart:ui';

import 'package:flutter_test/flutter_test.dart';
import 'package:lottie/lottie.dart';

const _none = Color(0x00000000);
const _red = Color(0xffff0000);
const _green = Color(0xff00ff00);
const _blue = Color(0xff0000ff);
const _yellow = Color(0xffffff00);

final _above = _solid(0, 5, '#ff0000', {'nm': 'above'});
final _matte = _solid(5, 5, '#ffff00', {'nm': 'matte', 'td': 1});
final _below = _solid(10, 5, '#00ff00');

void main() {
  group('A matte that no layer uses is not drawn', () {
    for (var MapEntry(key: name, value: (layers, expected)) in {
      'when it is the only layer': ([_matte], [_none, _none, _none, _none]),
      'when it is the top layer': (
        [_matte, _above, _below],
        [_red, _none, _green, _none],
      ),
      'when it is between two layers': (
        [_above, _matte, _below],
        [_red, _none, _green, _none],
      ),
      'when it is the bottom layer': (
        [_above, _below, _matte],
        [_red, _none, _green, _none],
      ),
      'when several follow each other': (
        [
          _above,
          _matte,
          _solid(15, 5, '#0000ff', {'td': 1}),
          _matte,
          _below,
        ],
        [_red, _none, _green, _none],
      ),
    }.entries) {
      test(name, () async {
        expect(await _colors(layers), expected);
      });
    }

    for (var matteType in [1, 2, 3, 4]) {
      test('when it has its own matte, of type $matteType', () async {
        expect(
          await _colors([
            _above,
            _solid(5, 15, '#0000ff', {'td': 1}),
            {..._matte, 'tt': matteType},
            _below,
          ]),
          [_red, _none, _green, _none],
        );
      });
    }

    test('in a pre-composition', () async {
      expect(
        await _colors(
          [
            {'ty': 0, 'refId': 'comp', 'w': 20, 'h': 10},
          ],
          preComposition: [_above, _matte, _below],
        ),
        [_red, _none, _green, _none],
      );
    });

    test('when the layer below uses another one', () async {
      expect(
        await _colors([
          _matte,
          _solid(0, 5, '#0000ff', {'tt': 3, 'tp': 3}),
          _solid(15, 5, '#ff0000', {'td': 1}),
        ]),
        [_blue, _none, _none, _red],
      );
    });

    test('when it is below the unsupported layer that uses it', () async {
      expect(
        await _colors([
          {'ty': 9, 'tt': 1, 'tp': 2},
          _matte,
          _below,
        ]),
        [_none, _none, _green, _none],
      );
    });
  });

  test('The mattes around an unused one are still applied', () async {
    var matted = [
      _solid(15, 5, '#ff0000', {'td': 1}),
      _solid(10, 10, '#0000ff', {'tt': 1}),
    ];
    var expected = [_none, _none, _none, _blue];

    expect(await _colors([...matted, _matte]), expected);
    expect(await _colors([_matte, ...matted]), expected);
  });

  for (var matteType in [1, 2, 3, 4]) {
    test('The layer above an unused matte of type $matteType is drawn '
        'when it is not marked as a matte', () async {
      expect(
        await _colors([
          _above,
          {..._matte, 'tt': matteType},
          _below,
        ]),
        [_red, _none, _green, _none],
      );
    });
  }

  group('A matte that is used, but not supported, is drawn as before', () {
    for (var MapEntry(key: name, value: (layers, expected)) in {
      for (var matteType in [3, 4])
        'when it is a luma matte, of type $matteType': (
          [
            _above,
            _matte,
            _solid(15, 5, '#0000ff', {'tt': matteType}),
            _below,
          ],
          [_red, _yellow, _green, _blue],
        ),
      'when it is a luma matte above an unused one': (
        [
          _matte,
          _solid(15, 5, '#0000ff', {'tt': 3}),
          _solid(0, 5, '#ff0000', {'td': 1, 'tt': 1}),
          _below,
        ],
        [_none, _yellow, _green, _blue],
      ),
      'when a layer is between it and the one that uses it': (
        [
          _matte,
          _above,
          _solid(0, 20, '#0000ff', {'tt': 1, 'tp': 1}),
          _below,
        ],
        [_blue, _yellow, _green, _none],
      ),
      'when several layers use it': (
        [
          _solid(15, 5, '#ffff00', {'td': 1}),
          _solid(0, 10, '#0000ff', {'tt': 1, 'tp': 1}),
          _solid(5, 10, '#ff0000', {'tt': 1, 'tp': 1}),
        ],
        [_none, _red, _none, _yellow],
      ),
      'when it is below the layer that uses it': (
        [
          _solid(0, 5, '#0000ff', {'tt': 1, 'tp': 3}),
          _solid(15, 5, '#ff0000'),
          _matte,
          _below,
        ],
        [_blue, _yellow, _green, _red],
      ),
      'when it is the matte of a matte': (
        [
          _solid(15, 5, '#0000ff', {'td': 1}),
          {..._matte, 'tt': 1},
          _solid(0, 20, '#ff0000', {'tt': 1}),
          _below,
        ],
        [_none, _red, _green, _blue],
      ),
    }.entries) {
      test(name, () async {
        expect(await _colors(layers), expected);
      });
    }
  });

  for (var tp in [null, true, '1', 1.5, 1e20, <String, Object>{}]) {
    test('A layer loads when its tp is $tp', () async {
      expect(
        await _colors([
          _solid(0, 5, '#ffff00', {'td': 1}),
          {
            ..._solid(0, 10, '#ff0000', {'tt': 1}),
            'tp': tp,
          },
        ]),
        [_red, _none, _none, _none],
      );
    });
  }

  group('An unused matte', () {
    var layers = [
      _solid(5, 5, '#0000ff', {'parent': 2}),
      {
        ..._matte,
        'ks': {
          'p': {
            'a': 1,
            'k': [
              {
                't': 0,
                's': [0, 0, 0],
                'i': {'x': 1, 'y': 1},
                'o': {'x': 0, 'y': 0},
              },
              {
                't': 60,
                's': [10, 0, 0],
              },
            ],
          },
        },
      },
    ];

    test('still moves its children', () async {
      expect(await _colors(layers), [_none, _none, _blue, _none]);
    });

    test('is still the target of a delegate', () async {
      expect(
        await _colors(
          layers,
          delegate: ValueDelegate.transformPosition([
            'matte',
          ], value: const Offset(10, 0)),
        ),
        [_none, _none, _none, _blue],
      );
    });

    test('leaves the delegates of the other layers alone', () async {
      expect(
        await _colors(
          [_above, _matte, _below],
          delegate: ValueDelegate.transformPosition([
            'above',
          ], value: const Offset(15, 0)),
        ),
        [_none, _none, _green, _red],
      );
    });
  });
}

Map<String, Object> _solid(
  int x,
  int width,
  String color, [
  Map<String, Object> properties = const {},
]) => {
  'ty': 1,
  'sw': width,
  'sh': 10,
  'sc': color,
  'ks': {
    'p': {
      'k': [x, 0, 0],
    },
  },
  ...properties,
};

List<Map<String, Object?>> _layers(List<Map<String, Object?>> layers) => [
  for (var (index, layer) in layers.indexed)
    {'ind': index + 1, 'ip': 0, 'op': 60, ...layer},
];

/// The colors in each quarter of the 20 pixels.
Future<List<Color>> _colors(
  List<Map<String, Object?>> layers, {
  List<Map<String, Object?>> preComposition = const [],
  ValueDelegate? delegate,
}) async {
  var composition = await LottieComposition.fromBytes(
    utf8.encode(
      jsonEncode({
        'v': '5.7.4',
        'fr': 60,
        'ip': 0,
        'op': 60,
        'w': 20,
        'h': 10,
        'assets': [
          {'id': 'comp', 'layers': _layers(preComposition)},
        ],
        'layers': _layers(layers),
      }),
    ),
  );
  var drawable = LottieDrawable(composition);
  if (delegate != null) {
    drawable.delegates = LottieDelegates(values: [delegate]);
  }
  drawable.setProgress(0.5);
  var recorder = PictureRecorder();
  drawable.draw(Canvas(recorder), const Rect.fromLTWH(0, 0, 20, 10));
  var picture = recorder.endRecording();
  var image = await picture.toImage(20, 10);
  picture.dispose();
  var pixels = (await image.toByteData())!;
  image.dispose();
  return [
    for (var x in [2, 7, 12, 17])
      Color.fromARGB(
        pixels.getUint8((5 * 20 + x) * 4 + 3),
        pixels.getUint8((5 * 20 + x) * 4),
        pixels.getUint8((5 * 20 + x) * 4 + 1),
        pixels.getUint8((5 * 20 + x) * 4 + 2),
      ),
  ];
}
