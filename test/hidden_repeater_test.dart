import 'dart:convert';
import 'dart:typed_data';
import 'dart:ui';

import 'package:flutter_test/flutter_test.dart';
import 'package:lottie/lottie.dart';

typedef _Json = Map<String, Object?>;

/// The shapes of a layer around `repeater`: empty, visible or hidden.
typedef _Shapes = List<_Json> Function(List<_Json> repeater);

final _layers = <String, _Shapes>{
  'after a rectangle and its fill': (repeater) => [
    _rectangle,
    _fill,
    ...repeater,
  ],
  'after a group': (repeater) => [_group, ...repeater],
  'inside a group': (repeater) => [
    {
      'ty': 'gr',
      'it': [_rectangle, _fill, ...repeater],
    },
  ],
  'after a visible repeater': (repeater) => [_group, _down, ...repeater],
  'before a visible repeater': (repeater) => [_group, ...repeater, _down],
  'between two visible repeaters': (repeater) => [
    _group,
    _down,
    ...repeater,
    _right,
  ],
  'after another hidden repeater': (repeater) => [
    _group,
    for (var hidden in repeater) {...hidden, ..._down},
    ...repeater,
  ],
  'before a fill': (repeater) => [_rectangle, ...repeater, _fill],
  'before a stroke': (repeater) => [_rectangle, ...repeater, _stroke],
  'before trim paths and a stroke': (repeater) => [
    _rectangle,
    ...repeater,
    _trimPaths,
    _stroke,
  ],
  'with animated copies': (repeater) => [
    _group,
    for (var hidden in repeater)
      {
        ...hidden,
        'c': {
          'a': 1,
          'k': [
            {
              't': 0,
              's': [1],
              'e': [3],
            },
            {'t': 60},
          ],
        },
      },
  ],
};

void main() {
  test('a hidden repeater draws all its copies', () async {
    var pixels = await _render([
      _group,
      {..._repeater, 'hd': true},
    ]);

    expect(
      [
        for (var x in [16, 40, 64]) _alpha(pixels, x, 16),
      ],
      [255, 255, 255],
    );
    expect(
      [
        for (var x in [28, 52, 76]) _alpha(pixels, x, 16),
      ],
      [0, 0, 0],
    );
  });

  for (var enableMergePaths in [false, true]) {
    group('with enableMergePaths: $enableMergePaths, a hidden repeater', () {
      for (var MapEntry(key: place, value: shapes) in _layers.entries) {
        test('$place renders like a visible one', () async {
          Future<Uint8List> render(List<_Json> repeater) =>
              _render(shapes(repeater), enableMergePaths: enableMergePaths);

          var visible = await render([_repeater]);
          expect(visible, isNot(await render([])));
          expect(
            await render([
              {..._repeater, 'hd': true},
            ]),
            visible,
          );
        });
      }
    });
  }

  test('a hidden repeater follows a copies delegate', () async {
    var delegate = ValueDelegate.repeaterCopies(const [
      'Layer',
      'Repeater',
    ], value: 2);
    var visible = await _render([_group, _repeater], delegates: [delegate]);

    expect(visible, isNot(await _render([_group, _repeater])));
    expect(
      await _render(
        [
          _group,
          {..._repeater, 'hd': true},
        ],
        delegates: [delegate],
      ),
      visible,
    );
  });
}

const _rectangle = {
  'ty': 'rc',
  'p': {
    'k': [16, 16],
  },
  's': {
    'k': [16, 16],
  },
  'r': {'k': 0},
};

const _fill = {
  'ty': 'fl',
  'c': {
    'k': [1, 0, 0, 1],
  },
  'o': {'k': 100},
};

const _stroke = {
  'ty': 'st',
  'c': {
    'k': [0, 0, 1, 1],
  },
  'o': {'k': 100},
  'w': {'k': 2},
};

const _trimPaths = {
  'ty': 'tm',
  's': {'k': 0},
  'e': {'k': 50},
  'o': {'k': 0},
  'm': 1,
};

const _group = {
  'ty': 'gr',
  'it': [_rectangle, _fill],
};

final _repeater = _repeat(3, [24, 0]);
final _right = _repeat(2, [12, 0]);
final _down = _repeat(2, [0, 24]);

_Json _repeat(int copies, List<int> position) => {
  'ty': 'rp',
  'nm': 'Repeater',
  'c': {'k': copies},
  'o': {'k': 0},
  'tr': {
    'p': {'k': position},
  },
};

const _width = 80;
const _height = 60;

Future<Uint8List> _render(
  List<_Json> shapes, {
  bool enableMergePaths = false,
  List<ValueDelegate> delegates = const [],
}) async {
  var composition = await LottieComposition.fromBytes(
    utf8.encode(
      jsonEncode({
        'v': '5.7.4',
        'fr': 60,
        'ip': 0,
        'op': 60,
        'w': _width,
        'h': _height,
        'layers': [
          {
            'ty': 4,
            'nm': 'Layer',
            'ind': 1,
            'ip': 0,
            'op': 60,
            'ks': <String, Object>{},
            'shapes': shapes,
          },
        ],
      }),
    ),
  );
  var drawable = LottieDrawable(composition, enableMergePaths: enableMergePaths)
    ..delegates = LottieDelegates(values: delegates)
    ..setProgress(0.5);
  var recorder = PictureRecorder();
  drawable.draw(
    Canvas(recorder),
    Rect.fromLTWH(0, 0, _width.toDouble(), _height.toDouble()),
  );
  var picture = recorder.endRecording();
  var image = await picture.toImage(_width, _height);
  picture.dispose();
  var pixels = (await image.toByteData())!;
  image.dispose();
  return pixels.buffer.asUint8List();
}

int _alpha(Uint8List pixels, int x, int y) => pixels[(y * _width + x) * 4 + 3];
