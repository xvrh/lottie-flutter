import 'dart:convert';
import 'dart:typed_data';
import 'dart:ui';

import 'package:flutter_test/flutter_test.dart';
import 'package:lottie/lottie.dart';

void main() {
  for (var (name, keyPath, json) in [
    ('layer', ['Layer'], (_Json transform) => _composition(layer: transform)),
    (
      'group',
      ['Layer', 'Group'],
      (_Json transform) => _composition(group: transform),
    ),
  ]) {
    group('A $name without skew', () {
      ValueDelegate skew(double value) =>
          ValueDelegate.transformSkew(keyPath, value: value);
      ValueDelegate skewAngle(double value) =>
          ValueDelegate.transformSkewAngle(keyPath, value: value);

      for (var (description, delegates, transform) in [
        ('a skew', [skew(30)], _skew(30)),
        ('a negative skew', [skew(-30)], _skew(-30)),
        ('a skew and an angle', [skew(30), skewAngle(45)], _skew(30, 45)),
        ('an angle and a skew', [skewAngle(45), skew(30)], _skew(30, 45)),
      ]) {
        test('is drawn with $description from delegates', () async {
          var drawable = _drawable(json({}), delegates);

          var pixels = await _render(drawable);
          expect(pixels, await _render(_drawable(json(transform))));
          expect(pixels, isNot(await _render(_drawable(json({})))));
        });
      }

      for (var (description, delegate) in [
        ('a skew of 0', skew(0)),
        ('only an angle', skewAngle(45)),
      ]) {
        test('does not change with $description', () async {
          expect(
            await _render(_drawable(json({}), [delegate])),
            await _render(_drawable(json({}))),
          );
        });
      }

      test('keeps the angle of the file', () async {
        var angle = {
          'sa': {'k': 45},
        };
        expect(
          await _render(_drawable(json(angle), [skew(30)])),
          await _render(_drawable(json(_skew(30, 45)))),
        );
      });

      test('is drawn like the file once the delegate is removed', () async {
        var drawable = _drawable(json({}), [skew(30)]);
        await _render(drawable);
        drawable.delegates = null;

        expect(await _render(drawable), await _render(_drawable(json({}))));
      });
    });

    test('A $name with a skew takes the one of the delegate', () async {
      var drawable = _drawable(json(_skew(30, 45)), [
        ValueDelegate.transformSkew(keyPath, value: -20),
      ]);
      expect(
        await _render(drawable),
        await _render(_drawable(json(_skew(-20, 45)))),
      );

      drawable.delegates = null;
      expect(
        await _render(drawable),
        await _render(_drawable(json(_skew(30, 45)))),
      );
    });
  }

  test('The skew of a layer follows the callback', () async {
    var drawable = _drawable(_composition(), [
      ValueDelegate.transformSkew([
        'Layer',
      ], callback: (frame) => frame.overallProgress < 0.5 ? 10 : 40),
    ]);
    for (var (progress, skew) in [(0.25, 10.0), (0.75, 40.0), (0.25, 10.0)]) {
      drawable.setProgress(progress);
      expect(
        await _render(drawable),
        await _render(_drawable(_composition(layer: _skew(skew)))),
      );
    }
  });
}

typedef _Json = Map<String, Object>;

_Json _skew(double skew, [double? angle]) => {
  'sk': {'k': skew},
  if (angle != null) 'sa': {'k': angle},
};

/// A square in a group, both with a transform that a skew has to be combined
/// with.
_Json _composition({_Json layer = const {}, _Json group = const {}}) {
  const transform = {
    'a': {
      'k': [5, 5],
    },
    'p': {
      'k': [30, 20],
    },
    's': {
      'k': [120, 80],
    },
    'r': {'k': 15},
  };
  return {
    'v': '5.7.4',
    'fr': 60,
    'ip': 0,
    'op': 60,
    'w': 100,
    'h': 100,
    'layers': [
      {
        'ty': 4,
        'nm': 'Layer',
        'ind': 1,
        'ip': 0,
        'op': 60,
        'ks': {...transform, ...layer},
        'shapes': [
          {
            'ty': 'gr',
            'nm': 'Group',
            'it': [
              {
                'ty': 'rc',
                'p': {
                  'k': [10, 10],
                },
                's': {
                  'k': [30, 30],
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
              {'ty': 'tr', ...transform, ...group},
            ],
          },
        ],
      },
    ],
  };
}

LottieDrawable _drawable(_Json json, [List<ValueDelegate>? delegates]) =>
    LottieDrawable(
      LottieComposition.parseJsonBytes(utf8.encode(jsonEncode(json))),
      delegates: LottieDelegates(values: delegates),
    );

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
