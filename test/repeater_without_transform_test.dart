import 'dart:convert';
import 'dart:typed_data';
import 'dart:ui';

import 'package:flutter_test/flutter_test.dart';
import 'package:lottie/lottie.dart';

typedef _Json = Map<String, Object?>;

const _repeater = {
  'ty': 'rp',
  'nm': 'Repeater',
  'c': {'k': 3},
  'o': {'k': 0},
};

const _defaultTransform = {
  'a': {
    'k': [0, 0],
  },
  'p': {
    'k': [0, 0],
  },
  's': {
    'k': [100, 100],
  },
  'r': {'k': 0},
  'so': {'k': 100},
  'eo': {'k': 100},
};

const _withDefaultTransform = {..._repeater, 'tr': _defaultTransform};

const _withoutTransform = <String, _Json>{
  'no transform': _repeater,
  'a null transform': {..._repeater, 'tr': null},
  'a null transform before the copies': {'tr': null, ..._repeater},
  'an empty transform': {..._repeater, 'tr': <String, Object>{}},
  'an empty transform before the copies': {
    'tr': <String, Object>{},
    ..._repeater,
  },
};

const _keyPath = ['Layer', 'Repeater'];

final _delegates = <String, ValueDelegate>{
  'anchor point': ValueDelegate.transformAnchorPoint(
    _keyPath,
    value: const Offset(5, 0),
  ),
  'position': ValueDelegate.transformPosition(
    _keyPath,
    value: const Offset(20, 0),
  ),
  'scale': ValueDelegate.transformScale(_keyPath, value: const Offset(2, 1)),
  'rotation': ValueDelegate.transformRotation(_keyPath, value: 20),
  'start opacity': ValueDelegate.transformStartOpacity(_keyPath, value: 0),
  'end opacity': ValueDelegate.transformEndOpacity(_keyPath, value: 0),
  'changing position': ValueDelegate.transformPosition(
    _keyPath,
    callback: (info) => Offset(40 * info.overallProgress, 0),
  ),
  'changing start opacity': ValueDelegate.transformStartOpacity(
    _keyPath,
    callback: (info) => 60 * info.overallProgress,
  ),
  'changing end opacity': ValueDelegate.transformEndOpacity(
    _keyPath,
    callback: (info) => 60 * info.overallProgress,
  ),
  'copies': ValueDelegate.repeaterCopies(_keyPath, value: 2),
};

void main() {
  for (var MapEntry(key: name, value: repeater) in _withoutTransform.entries) {
    group('A repeater with $name', () {
      test('draws all its copies at the same place', () async {
        // Three copies with an opacity of 50% on top of each other.
        expect(await _copyAlphas([..._square(50), repeater]), [224, 0, 0]);
      });

      for (var MapEntry(key: role, value: shapes) in {
        'after a fill': (_Json repeater) => [..._square(50), repeater],
        'before a fill': (_Json repeater) {
          var [rectangle, fill] = _square(50);
          return [rectangle, repeater, fill];
        },
        'with animated copies': (_Json repeater) => [
          ..._square(50),
          {
            ...repeater,
            'c': {
              'a': 1,
              'k': [
                {
                  't': 0,
                  's': [0],
                  'e': [4],
                },
                {'t': 60},
              ],
            },
          },
        ],
        'inside another repeater': (_Json repeater) => [
          ..._square(50),
          repeater,
          _movingRepeater(const {'so': 100, 'eo': 40}),
        ],
        'around another repeater': (_Json repeater) => [
          ..._square(50),
          _movingRepeater(const {'so': 100, 'eo': 40}),
          repeater,
        ],
      }.entries) {
        test('$role renders like with a default transform', () async {
          expect(
            await _render(shapes(repeater)),
            await _render(shapes(_withDefaultTransform)),
          );
        });
      }

      for (var MapEntry(key: property, value: delegate) in _delegates.entries) {
        test('follows a $property delegate', () async {
          var rendered = await _render([..._square(50), repeater], [delegate]);
          expect(
            rendered,
            await _render([..._square(50), _withDefaultTransform], [delegate]),
          );
          if (property != 'anchor point') {
            expect(
              rendered,
              isNot(await _render([..._square(50), _withDefaultTransform])),
            );
          }
        });
      }
    });
  }

  group('A repeater without', () {
    const fadeIn = {
      'a': 1,
      'k': [
        {
          't': 0,
          's': [0],
          'e': [100],
        },
        {'t': 60},
      ],
    };

    for (var (description, opacities, complete, alphas) in [
      ('a start opacity', {'eo': 0}, {'so': 100, 'eo': 0}, [255, 170, 85]),
      ('an end opacity', {'so': 0}, {'so': 0, 'eo': 100}, [0, 85, 170]),
      (
        'start and end opacities',
        <String, Object>{},
        {'so': 100, 'eo': 100},
        [255, 255, 255],
      ),
      (
        'a start opacity and with an animated end opacity',
        {'eo': fadeIn},
        {'so': 100, 'eo': fadeIn},
        [255, 213, 170],
      ),
      (
        'an end opacity and with an animated start opacity',
        {'so': fadeIn},
        {'so': fadeIn, 'eo': 100},
        [128, 170, 213],
      ),
    ]) {
      test('$description draws it at 100%', () async {
        var shapes = [..._square(100), _movingRepeater(opacities)];
        var completeShapes = [..._square(100), _movingRepeater(complete)];

        expect(await _copyAlphas(shapes), [
          for (var alpha in alphas) closeTo(alpha, 1),
        ]);
        expect(await _render(shapes), await _render(completeShapes));

        for (var MapEntry(key: property, value: delegate)
            in _delegates.entries) {
          expect(
            await _render(shapes, [delegate]),
            await _render(completeShapes, [delegate]),
            reason: 'with a $property delegate',
          );
        }
      });
    }
  });
}

List<_Json> _square(int opacity) => [
  {
    'ty': 'rc',
    'p': {
      'k': [10, 10],
    },
    's': {
      'k': [10, 10],
    },
    'r': {'k': 0},
  },
  {
    'ty': 'fl',
    'c': {
      'k': [0, 0, 1, 1],
    },
    'o': {'k': opacity},
  },
];

/// Moves each copy by 20.
_Json _movingRepeater(Map<String, Object> opacities) => {
  ..._repeater,
  'tr': {
    'p': {
      'k': [20, 0],
    },
    for (var MapEntry(:key, :value) in opacities.entries)
      key: value is int ? {'k': value} : value,
  },
};

const _width = 80;
const _height = 20;

Future<Uint8List> _render(
  List<_Json> shapes, [
  List<ValueDelegate> delegates = const [],
]) async {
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
  var drawable = LottieDrawable(composition)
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

/// The alpha in the middle of the square, and where [_movingRepeater] moves it.
Future<List<int>> _copyAlphas(List<_Json> shapes) async {
  var pixels = await _render(shapes);
  return [
    for (var x in [10, 30, 50]) pixels[(10 * _width + x) * 4 + 3],
  ];
}
