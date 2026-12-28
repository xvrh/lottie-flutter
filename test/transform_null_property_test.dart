import 'dart:convert';
import 'dart:typed_data';
import 'dart:ui';

import 'package:flutter_test/flutter_test.dart';
import 'package:lottie/lottie.dart';

typedef _Json = Map<String, Object?>;

final _transform2D = <String, Object?>{
  'a': _value([2, 3, 0]),
  'p': _value([22, 18, 0]),
  's': _value([80, 60, 100]),
  'r': _value(20),
  'o': _value(60),
  'sk': _value(15),
  'sa': _value(30),
};

final _transform3D = <String, Object?>{
  'a': _value([2, 3, 0]),
  'p': _value([22, 18, 0]),
  's': _value([80, 60, 100]),
  'rx': _value(30),
  'ry': _value(25),
  'rz': _value(20),
  'or': _value([0, 0, 15]),
  'o': _value(60),
};

final _repeaterTransform = <String, Object?>{
  'a': _value([1, 2, 0]),
  'p': _value([9, 4, 0]),
  's': _value([90, 80, 100]),
  'r': _value(15),
  'so': _value(90),
  'eo': _value(40),
};

const _shapes = [
  {
    'ty': 'rc',
    'p': {
      'k': [4, 3],
    },
    's': {
      'k': [12, 8],
    },
    'r': {'k': 0},
  },
  {
    'ty': 'fl',
    'c': {
      'k': [0, 0, 1, 1],
    },
    'o': {'k': 100},
  },
];

_Json _layer(_Json transform) => {'ty': 4, 'ks': transform, 'shapes': _shapes};

_Json _group(_Json transform) => {
  'ty': 4,
  'shapes': [
    {
      'ty': 'gr',
      'it': [
        ..._shapes,
        {'ty': 'tr', ...transform},
      ],
    },
  ],
};

_Json _repeater(_Json transform) => {
  'ty': 4,
  'shapes': [
    ..._shapes,
    {
      'ty': 'rp',
      'c': {'k': 3},
      'o': {'k': 0},
      'tr': transform,
    },
  ],
};

void main() {
  for (var (name, layer, transform, properties) in [
    ('a layer', _layer, _transform2D, _transform2D.keys),
    ('a 3D layer', _layer, _transform3D, _transform3D.keys),
    ('a shape group', _group, _transform2D, _transform2D.keys),
    ('a repeater', _repeater, _repeaterTransform, _repeaterTransform.keys),
  ]) {
    group('In the transform of $name', () {
      for (var property in properties) {
        test('a null "$property" is ignored', () async {
          var others = {...transform}..remove(property);
          var expected = await _render(layer(others));

          expect(await _render(layer({property: null, ...others})), expected);
          expect(await _render(layer({...others, property: null})), expected);
          expect(await _render(layer(transform)), isNot(expected));
        });

        test('a "$property" without a value is ignored', () async {
          var others = {...transform}..remove(property);
          var expected = await _render(layer(others));

          for (var noValue in _noValues) {
            expect(
              await _render(layer({property: noValue, ...others})),
              expected,
            );
            expect(
              await _render(layer({...others, property: noValue})),
              expected,
            );
          }
        });

        test('a "$property" with a null value and a slot', () async {
          expect(
            await _render(
              layer({
                ...transform,
                property: {'sid': 'slot', 'k': null},
              }),
              slots: {
                'slot': {'p': transform[property]},
              },
            ),
            await _render(layer(transform)),
          );
        });
      }
    });
  }

  for (var (name, layer, transform, properties) in [
    ('A layer', _layer, _transform2D, ['so', 'eo']),
    ('A repeater', _repeater, _repeaterTransform, ['o', 'sk', 'sa']),
  ]) {
    for (var property in properties) {
      test('$name with a null "$property" loads', () async {
        var others = {...transform}..remove(property);

        for (var nullProperty in [null, ..._noValues]) {
          await _load(layer({property: nullProperty, ...others}));
          await _load(layer({...others, property: nullProperty}));
        }
      });
    }
  }

  test('A null "r" does not replace the rotation of "rz"', () async {
    for (var nullProperty in [null, ..._noValues]) {
      expect(
        await _render(_layer({..._transform3D, 'r': nullProperty})),
        await _render(_layer(_transform3D)),
      );
    }
  });

  for (var (type, property, properties) in [
    ('rc', 'p', _shapeProperties),
    ('rc', 's', _shapeProperties),
    ('el', 'p', _shapeProperties),
    ('sr', 'p', _starProperties),
    ('fl', 'c', _shapes.last),
    ('tm', 's', _trimProperties),
  ]) {
    test('A "$type" shape without a value for "$property" fails to load, not '
        'to draw', () async {
      _Json layer(_Json shape) => {
        'ty': 4,
        'shapes': [
          {'ty': type, ...shape},
        ],
      };

      await _load(layer(properties));
      for (var noValue in _noValues) {
        await expectLater(
          _load(layer({...properties, property: noValue})),
          throwsA(isNot(isA<TestFailure>())),
        );
      }
    });
  }
}

final _shapeProperties = <String, Object?>{
  'p': _value([4, 3]),
  's': _value([12, 8]),
  'r': _value(0),
};

final _starProperties = <String, Object?>{
  'sy': 1,
  'pt': _value(5),
  'p': _value([4, 3]),
  'r': _value(0),
  'ir': _value(3),
  'is': _value(0),
  'or': _value(6),
  'os': _value(0),
};

final _trimProperties = <String, Object?>{
  's': _value(0),
  'e': _value(50),
  'o': _value(0),
};

const _noValues = [
  {'a': 0, 'k': null},
  {'k': null, 'ix': 1},
  {'a': 0},
];

_Json _value(Object value) => {'a': 0, 'k': value};

Future<LottieComposition> _load(_Json layer, {_Json slots = const {}}) async {
  var composition = await LottieComposition.fromBytes(
    utf8.encode(
      jsonEncode({
        'v': '5.7.4',
        'fr': 60,
        'ip': 0,
        'op': 60,
        'w': 40,
        'h': 40,
        'slots': slots,
        'layers': [
          {'ind': 1, 'ip': 0, 'op': 60, ...layer},
        ],
      }),
    ),
  );
  expect(composition.warnings, isEmpty);
  return composition;
}

Future<Uint8List> _render(_Json layer, {_Json slots = const {}}) async {
  var composition = await _load(layer, slots: slots);
  var drawable = LottieDrawable(composition)..setProgress(0.5);
  var recorder = PictureRecorder();
  drawable.draw(Canvas(recorder), const Rect.fromLTWH(0, 0, 40, 40));
  var picture = recorder.endRecording();
  var image = await picture.toImage(40, 40);
  picture.dispose();
  var pixels = (await image.toByteData())!;
  image.dispose();
  return pixels.buffer.asUint8List();
}
