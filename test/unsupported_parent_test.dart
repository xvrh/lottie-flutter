import 'dart:convert';
import 'dart:typed_data';
import 'dart:ui';

import 'package:flutter_test/flutter_test.dart';
import 'package:lottie/lottie.dart';

typedef _Layer = Map<String, Object?>;

const _null = 3;
const _video = 9;

final _transform = {
  'p': _value([50, 30, 0]),
  'a': _value([5, 5, 0]),
  'r': _value(30),
  's': _value([150, 120, 100]),
};

final _animatedTransform = {
  'p': _animated([20, 20, 0], [70, 60, 0]),
  'r': _animated([0], [90]),
  's': _animated([50, 50, 100], [200, 200, 100]),
};

final _outerTransform = {
  'p': _animated([0, 0, 0], [20, -10, 0]),
  'r': _animated([0], [20]),
  's': _animated([100, 100, 100], [60, 60, 100]),
};

void main() {
  for (var MapEntry(key: name, value: type) in {
    'an audio': 6,
    'a placeholder': 7,
    'a video': _video,
    'a camera': 13,
    'a data': 15,
    'an unknown': 99,
  }.entries) {
    group('A layer follows its parent, $name layer,', () {
      for (var MapEntry(key: situation, value: layers)
          in <String, List<_Layer> Function(int type)>{
            'with a transform': (type) => [
              _child(),
              {'ty': type, 'ind': 2, 'ks': _transform},
            ],
            'below it in the file': (type) => [
              {'ty': type, 'ind': 2, 'ks': _transform},
              _child(),
            ],
            'that is animated': (type) => [
              _child(),
              {'ty': type, 'ind': 2, 'ks': _animatedTransform},
            ],
            'that has a parent': (type) => [
              _child(),
              {'ty': type, 'ind': 2, 'parent': 3, 'ks': _transform},
              {'ty': _null, 'ind': 3, 'ks': _outerTransform},
            ],
            'through a supported layer': (type) => [
              _child(),
              {'ty': _null, 'ind': 2, 'parent': 3, 'ks': _transform},
              {'ty': type, 'ind': 3, 'ks': _outerTransform},
            ],
            'whose parent is unsupported too': (type) => [
              _child(),
              {'ty': type, 'ind': 2, 'parent': 3, 'ks': _transform},
              {'ty': type, 'ind': 3, 'ks': _outerTransform},
            ],
            'that is hidden': (type) => [
              _child(),
              {'ty': type, 'ind': 2, 'hd': true, 'ks': _transform},
            ],
            'that has ended': (type) => [
              _child(),
              {'ty': type, 'ind': 2, 'op': 5, 'ks': _transform},
            ],
            'that is transparent': (type) => [
              _child(),
              {
                'ty': type,
                'ind': 2,
                'ks': {..._transform, 'o': _value(0)},
              },
            ],
            'when it is a matte': (type) => [
              _child({'td': 1}),
              {
                'ty': 1,
                'ind': 3,
                'tt': 1,
                'sw': 100,
                'sh': 100,
                'sc': '#0000ff',
              },
              {'ty': type, 'ind': 2, 'ks': _transform},
            ],
          }.entries) {
        test(situation, () async {
          await _expectSame(layers(type), layers(_null));
        });
      }

      test('in a pre-composition', () async {
        var preComposition = [
          {'ty': 0, 'refId': 'comp', 'w': 100, 'h': 100, 'st': 10},
        ];
        List<_Layer> layers(int type) => [
          _child(),
          {'ty': type, 'ind': 2, 'ks': _animatedTransform},
        ];

        await _expectSame(
          preComposition,
          preComposition,
          assetLayers: layers(type),
          expectedAssetLayers: layers(_null),
        );
      });
    });
  }

  group('An unsupported parent', () {
    var video = {'ty': _video, 'ind': 2, 'ks': _transform};

    test('is not used as a matte', () async {
      List<_Layer> layers(_Layer parent) => [
        {'ty': 1, 'ind': 3, 'td': 1, 'sw': 50, 'sh': 100, 'sc': '#ffffff'},
        parent,
        _child({'tt': 1}),
      ];

      expect(
        await _render(_drawable(layers(video))),
        isNot(await _render(_drawable([_child(), video]))),
      );
      await _expectSame(layers(video), [
        ...layers(video).where((layer) => layer != video),
        {...video, 'ty': _null},
      ]);
    });

    test('ignores the value delegates', () async {
      expect(
        await _render(
          _drawable([_child(), video])
            ..delegates = LottieDelegates(
              values: [
                ValueDelegate.transformPosition([
                  'Layer 2',
                ], value: const Offset(80, 80)),
              ],
            ),
        ),
        await _render(_drawable([_child(), video])),
      );
    });

    test('warns once', () {
      expect(_drawable([_child(), video]).composition.warnings, [
        'Unknown layer type LayerType.unknown',
      ]);
    });

    test('repaints only when a layer follows it', () {
      var movingVideo = {...video, 'ks': _animatedTransform};

      expect(_repaints(_drawable([_child(), movingVideo])), 10);
      expect(
        _repaints(
          _drawable([
            _child({'parent': null}),
            movingVideo,
          ]),
        ),
        0,
      );
    });

    test('does not replace a supported layer with the same index', () async {
      var parent = {'ty': _null, 'ind': 2, 'ks': _animatedTransform};

      await _expectSame([_child(), video, parent], [_child(), parent]);
      await _expectSame([_child(), parent, video], [_child(), parent]);
    });
  });
}

Map<String, Object> _value(Object value) => {'a': 0, 'k': value};

Map<String, Object> _animated(List<num> from, List<num> to) => {
  'a': 1,
  'k': [
    {
      't': 0,
      's': from,
      'e': to,
      'i': {
        'x': [1],
        'y': [1],
      },
      'o': {
        'x': [0],
        'y': [0],
      },
    },
    {'t': 60, 's': to},
  ],
};

_Layer _child([_Layer properties = const {}]) => {
  'ty': 1,
  'ind': 1,
  'parent': 2,
  'sw': 20,
  'sh': 12,
  'sc': '#00b000',
  'ks': {
    'p': _value([5, 5, 0]),
  },
  ...properties,
};

LottieDrawable _drawable(
  List<_Layer> layers, {
  List<_Layer> assetLayers = const [],
}) {
  List<_Layer> withDefaults(List<_Layer> layers) => [
    for (var layer in layers)
      {'nm': 'Layer ${layer['ind']}', 'ip': 0, 'op': 60, ...layer}
        ..removeWhere((key, value) => value == null),
  ];

  return LottieDrawable(
    LottieComposition.parseJsonBytes(
      utf8.encode(
        jsonEncode({
          'v': '5.7.4',
          'fr': 60,
          'ip': 0,
          'op': 60,
          'w': 100,
          'h': 100,
          'assets': [
            {'id': 'comp', 'layers': withDefaults(assetLayers)},
          ],
          'layers': withDefaults(layers),
        }),
      ),
    ),
  )..setProgress(0);
}

Future<Uint8List> _render(LottieDrawable drawable) async {
  var recorder = PictureRecorder();
  drawable.draw(Canvas(recorder), const Rect.fromLTWH(0, 0, 100, 100));
  var picture = recorder.endRecording();
  var image = await picture.toImage(100, 100);
  picture.dispose();
  var pixels = (await image.toByteData())!;
  image.dispose();
  return pixels.buffer.asUint8List();
}

Future<void> _expectSame(
  List<_Layer> layers,
  List<_Layer> expected, {
  List<_Layer> assetLayers = const [],
  List<_Layer> expectedAssetLayers = const [],
}) async {
  var drawable = _drawable(layers, assetLayers: assetLayers);
  var expectedDrawable = _drawable(expected, assetLayers: expectedAssetLayers);
  for (var progress in [0.2, 0.5, 0.8]) {
    var pixels = await _render(drawable..setProgress(progress));
    expect(pixels, contains(isNot(0)));
    expect(
      pixels,
      await _render(expectedDrawable..setProgress(progress)),
      reason: 'at $progress',
    );
  }
}

int _repaints(LottieDrawable drawable) => [
  for (var i = 1; i <= 10; i++)
    if (drawable.setProgress(i / 20)) i,
].length;
