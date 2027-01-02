import 'dart:convert';
import 'dart:typed_data';
import 'dart:ui';

import 'package:flutter_test/flutter_test.dart';
import 'package:lottie/lottie.dart';
import 'package:lottie/src/parser/color_parser.dart';
import 'package:lottie/src/parser/moshi/json_reader.dart';

typedef _Json = Map<String, Object?>;

_Json _value(Object? k) => {'a': 0, 'k': k};

_Json _keyframes(List<Object?> start, List<Object?> end) => {
  'a': 1,
  'k': [
    {
      't': 0,
      's': start,
      'i': {
        'x': [1],
        'y': [1],
      },
      'o': {
        'x': [0],
        'y': [0],
      },
    },
    {'t': 60, 's': end},
  ],
};

_Json _rect(num x, num y, num width, num height) => {
  'ty': 'rc',
  'p': _value([x, y]),
  's': _value([width, height]),
  'r': _value(0),
};

_Json _fill(_Json color) => {'ty': 'fl', 'c': color, 'o': _value(100)};

_Json _shapeLayer(List<_Json> shapes, {List<_Json> effects = const []}) => {
  'ty': 4,
  'ip': 0,
  'op': 60,
  'ks': <String, Object?>{},
  'shapes': shapes,
  'ef': effects,
};

_Json _composition(_Json layer) => {
  'v': '5.5.7',
  'fr': 30,
  'ip': 0,
  'op': 60,
  'w': 100,
  'h': 100,
  'layers': [layer],
};

_Json _fillAnimation(_Json color) =>
    _composition(_shapeLayer([_rect(50, 50, 40, 40), _fill(color)]));

/// Animations that paint [_center] with the color.
final _animations = <String, _Json Function(_Json color)>{
  'a fill': _fillAnimation,
  'a stroke': (color) => _composition(
    _shapeLayer([
      _rect(50, 50, 10, 10),
      {'ty': 'st', 'c': color, 'o': _value(100), 'w': _value(30)},
    ]),
  ),
  'a drop shadow': (color) => _composition(
    _shapeLayer(
      [
        _rect(10, 50, 20, 40),
        _fill(_value([0, 1, 0])),
      ],
      effects: [
        {
          'ty': 25,
          'ef': [
            {'nm': 'Shadow Color', 'v': color},
            {'nm': 'Opacity', 'v': _value(255)},
            {'nm': 'Direction', 'v': _value(90)},
            {'nm': 'Distance', 'v': _value(40)},
            {'nm': 'Softness', 'v': _value(0)},
          ],
        },
      ],
    ),
  ),
  'a Fill effect': (color) => _composition(
    _shapeLayer(
      [
        _rect(50, 50, 40, 40),
        _fill(_value([0, 1, 0])),
      ],
      effects: [
        {
          'ty': 21,
          'ef': [
            for (var i = 0; i < 7; i++)
              {
                'v': switch (i) {
                  2 => color,
                  6 => _value(1),
                  _ => _value(0),
                },
              },
          ],
        },
      ],
    ),
  ),
  'the color of a text animator': (color) => {
    ..._composition({
      'ty': 5,
      'ip': 0,
      'op': 60,
      'ks': <String, Object?>{
        'p': _value([0, 100]),
      },
      't': {
        'd': {
          'k': [
            {
              't': 0,
              's': {
                's': 100,
                'f': 'Font',
                't': 'A',
                'j': 0,
                'tr': 0,
                'lh': 100,
                'ls': 0,
                'fc': [0, 1, 0],
              },
            },
          ],
        },
        'p': <String, Object?>{},
        'a': [
          {
            'a': {'fc': color},
          },
        ],
      },
    }),
    'fonts': {
      'list': [
        {'fName': 'Font', 'fFamily': 'Font', 'fStyle': 'Regular', 'ascent': 75},
      ],
    },
    'chars': [
      {
        'ch': 'A',
        'size': 100,
        'style': 'Regular',
        'w': 100,
        'fFamily': 'Font',
        'data': {
          'shapes': [
            {
              'ty': 'gr',
              'it': [
                {
                  'ty': 'sh',
                  'ks': _value({
                    'c': true,
                    'v': [
                      [0, -100],
                      [100, -100],
                      [100, 0],
                      [0, 0],
                    ],
                    'i': List.filled(4, [0, 0]),
                    'o': List.filled(4, [0, 0]),
                  }),
                },
              ],
            },
          ],
        },
      },
    ],
  },
};

const _center = Offset(50, 50);
const _red = Color(0xffff0000);

Future<LottieComposition> _load(_Json json) =>
    LottieComposition.fromBytes(utf8.encode(jsonEncode(json)));

Future<Uint8List> _render(LottieDrawable drawable, double progress) async {
  drawable.setProgress(progress);
  var recorder = PictureRecorder();
  drawable.draw(Canvas(recorder), const Rect.fromLTWH(0, 0, 100, 100));
  var image = await recorder.endRecording().toImage(100, 100);
  var bytes = (await image.toByteData())!.buffer.asUint8List();
  image.dispose();
  return bytes;
}

Color _colorAt(Uint8List pixels, Offset position) {
  var i = (position.dy.toInt() * 100 + position.dx.toInt()) * 4;
  return Color.fromARGB(pixels[i + 3], pixels[i], pixels[i + 1], pixels[i + 2]);
}

Future<void> _expectSameFrames(_Json actual, _Json expected) async {
  var actualDrawable = LottieDrawable(await _load(actual));
  var expectedDrawable = LottieDrawable(await _load(expected));
  for (var progress in [0.0, 0.5, 1.0]) {
    expect(
      await _render(actualDrawable, progress),
      await _render(expectedDrawable, progress),
      reason: 'progress $progress',
    );
  }
}

void main() {
  for (var (json, expected) in [
    ('[1, 0, 0, null]', _red),
    ('[1, 0, 0]', _red),
    ('[1, 0, 0, 1]', _red),
    ('[1, 0, 0, 0.2]', const Color(0x33ff0000)),
    ('[1, 0, 0, 255]', _red),
    ('[255, 0, 0, 255]', _red),
  ]) {
    test('The color $json is $expected', () {
      expect(colorParser(JsonReader.fromBytes(utf8.encode(json))), expected);
    });
  }

  _animations.forEach((name, animation) {
    test('A null alpha is opaque in $name', () async {
      var json = animation(_value([1, 0, 0, null]));
      var drawable = LottieDrawable(await _load(json));
      expect(_colorAt(await _render(drawable, 0), _center), _red);
      await _expectSameFrames(json, animation(_value([1, 0, 0])));
    });

    test('A null alpha is opaque in the keyframes of $name', () async {
      var json = animation(_keyframes([1, 0, 0, null], [0, 0, 1, null]));
      var drawable = LottieDrawable(await _load(json));
      expect(_colorAt(await _render(drawable, 0), _center), _red);
      await _expectSameFrames(
        json,
        animation(_keyframes([1, 0, 0], [0, 0, 1])),
      );
    });
  });

  for (var (start, end) in [
    ([1, 0, 0, null], [0, 0, 1, 1]),
    ([1, 0, 0, 1], [0, 0, 1, null]),
  ]) {
    test('Keyframes from $start to $end', () async {
      await _expectSameFrames(
        _fillAnimation(_keyframes(start, end)),
        _fillAnimation(_keyframes([1, 0, 0], [0, 0, 1])),
      );
    });
  }

  test('A null alpha is opaque in a color from 0 to 255', () async {
    var json = _fillAnimation(_value([255, 0, 0, null]));
    var drawable = LottieDrawable(await _load(json));
    expect(_colorAt(await _render(drawable, 0), _center), _red);
    await _expectSameFrames(json, _fillAnimation(_value([255, 0, 0])));
  });

  test('An old animation saved after lottie-web processed it', () async {
    var json = {
      ..._fillAnimation(_value([1, 0.5019607843137255, 0, null])),
      'v': '4.1.8',
      '__complete': true,
    };
    var drawable = LottieDrawable(await _load(json));
    expect(
      _colorAt(await _render(drawable, 0), _center),
      const Color(0xffff8000),
    );
  });

  for (var color in [
    [null, 0, 0, 1],
    [1, null, 0, 1],
    [1, 0, null, 1],
  ]) {
    test('The color $color is still an error', () async {
      await expectLater(
        _load(_fillAnimation(_value(color))),
        throwsA(isA<JsonDataException>()),
      );
    });

    test('The color $color is still an error in a keyframe', () async {
      await expectLater(
        _load(_fillAnimation(_keyframes(color, [0, 0, 1, 1]))),
        throwsA(isA<JsonDataException>()),
      );
    });
  }
}
