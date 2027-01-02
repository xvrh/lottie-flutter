import 'dart:convert';
import 'dart:ui';

import 'package:flutter_test/flutter_test.dart';
import 'package:lottie/lottie.dart';

const _none = Color(0x00000000);
const _red = Color(0xffff0000);
const _green = Color(0xff00ff00);
const _blue = Color(0xff0000ff);

const _video = {'ty': 9, 'tt': 1};

final _above = _solid(0, 5, '#ff0000', {'nm': 'above'});
final _matte = _solid(5, 5, '#ffff00', {'nm': 'matte', 'td': 1});
final _below = _solid(10, 5, '#00ff00');

void main() {
  group('The matte of an unsupported layer is not drawn', () {
    for (var MapEntry(key: name, value: type) in {
      'audio': 6,
      'video': 9,
      'camera': 13,
      'data': 15,
      'unknown': 99,
    }.entries) {
      test('when the type of the layer is $name', () async {
        expect(
          await _colors([
            _above,
            _matte,
            {'ty': type, 'tt': 1},
            _below,
          ]),
          [_red, _none, _green, _none],
        );
      });
    }

    for (var MapEntry(key: name, value: matteType) in {
      'an inverted': 2,
      'a luma': 3,
      'an inverted luma': 4,
    }.entries) {
      test('when it is $name matte', () async {
        expect(
          await _colors([
            _above,
            _matte,
            {..._video, 'tt': matteType},
            _below,
          ]),
          [_red, _none, _green, _none],
        );
      });
    }

    for (var matteType in [1, 2, 3, 4]) {
      test('when the matte has its own matte, of type $matteType', () async {
        expect(
          await _colors([
            _above,
            _solid(5, 15, '#0000ff', {'td': 1}),
            {..._matte, 'tt': matteType},
            _video,
            _below,
          ]),
          [_red, _none, _green, _none],
        );
      });
    }

    test('when several mattes are above several layers', () async {
      expect(
        await _colors([
          _above,
          _solid(15, 5, '#0000ff', {'td': 1}),
          _matte,
          {..._video, 'tp': 2},
          {..._video, 'tp': 3},
          _below,
        ]),
        [_red, _none, _green, _none],
      );
    });

    for (var MapEntry(key: name, value: (matte, expected)) in {
      'a layer and its matte': (_solid(15, 5, '#ff0000', {'td': 1}), _none),
      'a layer and its unsupported matte': ({'ty': 9, 'td': 1}, _blue),
    }.entries) {
      test('when $name are between them', () async {
        expect(
          await _colors([
            _matte,
            matte,
            _solid(10, 10, '#0000ff', {'tt': 1, 'tp': 2}),
            {..._video, 'tp': 1},
          ]),
          [_none, _none, expected, _blue],
        );
      });
    }

    test('when it is above an unsupported luma matte', () async {
      expect(
        await _colors([
          _matte,
          _video,
          {'ty': 9, 'td': 1},
          _solid(0, 5, '#0000ff', {'tt': 3}),
        ]),
        [_blue, _none, _none, _none],
      );
    });

    test('when several follow each other', () async {
      expect(
        await _colors([
          _above,
          _solid(15, 5, '#0000ff', {'td': 1}),
          _video,
          _matte,
          _video,
          _below,
        ]),
        [_red, _none, _green, _none],
      );
    });

    test('in a pre-composition', () async {
      expect(
        await _colors(
          [
            {'ty': 0, 'refId': 'comp', 'w': 20, 'h': 10},
          ],
          preComposition: [_above, _matte, _video, _below],
        ),
        [_red, _none, _green, _none],
      );
    });

    for (var matteType in [1, 2]) {
      test('when the unsupported layer is a matte itself, '
          'of type $matteType', () async {
        expect(
          await _colors([
            _matte,
            {..._video, 'td': 1},
            _solid(0, 20, '#0000ff', {'tt': matteType}),
          ]),
          [_blue, _blue, _blue, _blue],
        );
      });
    }

    for (var MapEntry(key: name, value: (between, expected)) in {
      'a layer': (_above, _red),
      'an unsupported layer': ({'ty': 9}, _none),
    }.entries) {
      test('when $name is between them', () async {
        expect(
          await _colors([
            _matte,
            between,
            {..._video, 'tp': 1},
            _below,
          ]),
          [expected, _none, _green, _none],
        );
      });
    }
  });

  test('The layer above an unsupported layer is drawn '
      'when it is not marked as a matte', () async {
    expect(await _colors([_above, _solid(5, 5, '#0000ff'), _video, _below]), [
      _red,
      _blue,
      _green,
      _none,
    ]);
  });

  for (var MapEntry(key: name, value: layers) in {
    'an unsupported layer without a matte': [
      {'ty': 9},
    ],
    'an unsupported layer and its matte': [_matte, _video],
    'an unsupported layer and its unsupported matte': [
      {'ty': 9, 'td': 1},
      _video,
    ],
  }.entries) {
    test('A luma matte above $name is still applied', () async {
      expect(
        await _colors([
          _solid(15, 5, '#ffffff', {'td': 1}),
          _solid(10, 10, '#0000ff', {'tt': 3}),
          ...layers,
        ]),
        [_none, _none, _none, _blue],
      );
    });
  }

  test('The mattes around are still applied', () async {
    var matted = [
      _solid(15, 5, '#ff0000', {'td': 1}),
      _solid(10, 10, '#0000ff', {'tt': 1}),
    ];
    var expected = [_none, _none, _none, _blue];

    expect(await _colors([...matted, _matte, _video]), expected);
    expect(await _colors([_matte, _video, ...matted]), expected);
  });

  test('A matte is still applied to a supported layer '
      'when an unsupported layer shares it', () async {
    expect(
      await _colors([
        _matte,
        _solid(0, 20, '#0000ff', {'tt': 1, 'tp': 1}),
        {..._video, 'tp': 1},
      ]),
      [_none, _blue, _none, _none],
    );
  });

  group('The matte of an unsupported layer', () {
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
      _video,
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
          [_above, _matte, _video, _below],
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

List<Map<String, Object>> _layers(List<Map<String, Object>> layers) => [
  for (var (index, layer) in layers.indexed)
    {'ind': index + 1, 'ip': 0, 'op': 60, ...layer},
];

/// The colors in each quarter of the 20 pixels.
Future<List<Color>> _colors(
  List<Map<String, Object>> layers, {
  List<Map<String, Object>> preComposition = const [],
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
