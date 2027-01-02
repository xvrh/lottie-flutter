import 'dart:convert';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lottie/lottie.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  for (var (kind, effect, parameters) in [
    ('blur', _blur, ['Blurriness', 'Blur Dimensions']),
    (
      'shadow',
      _shadow,
      ['Shadow Color', 'Opacity', 'Direction', 'Distance', 'Softness'],
    ),
  ]) {
    group('A $kind that can not be read is ignored:', () {
      for (var (name, malformed) in [
        ('null parameters', effect()..['ef'] = null),
        ('parameters that are not a list', effect()..['ef'] = {'v': 1}),
        ('parameters that are not objects', effect()..['ef'] = [1, 2, 3, 4, 5]),
        ('a parameter with a null name', _with(effect(), 'nm', null)),
        for (var parameter in parameters) ...[
          for (var (name, value) in _malformedValues)
            ('$name for $parameter', effect({parameter: value})),
        ],
      ]) {
        test(name, () => _expectIgnored(malformed));
      }
    });
  }

  group('A shadow that can not be read is ignored:', () {
    for (var (name, color) in <(String, Object?)>[
      ('a color of two numbers', [0, 1]),
      ('a color of one number', [0]),
      ('a color with a null', [0, null, 0, 1]),
      ('a color of strings', ['0', '1', '0', '1']),
      ('a color that is a string', '#00ff00'),
    ]) {
      test(
        name,
        () => _expectIgnored(_shadow({'Shadow Color': _value(color)})),
      );
    }
  });

  group('A blur that can not be read is ignored:', () {
    for (var (name, malformed) in [
      ('a parameter with a null type', _with(_blur(), 'ty', null)),
      ('null for Repeat Edge Pixels', _blur({'Repeat Edge Pixels': null})),
      (
        'a null value for Repeat Edge Pixels',
        _blur({'Repeat Edge Pixels': _value(null)}),
      ),
    ]) {
      test(name, () => _expectIgnored(malformed));
    }
  });

  group('A slot without a value makes its effect ignored:', () {
    for (var (name, malformed) in [
      ('a blur', _blur({'Blurriness': _emptySlot})),
      ('a shadow', _shadow({'Shadow Color': _emptySlot})),
    ]) {
      test(name, () => _expectIgnored(malformed));
    }
  });

  group('An effect without a value that it needs is ignored:', () {
    for (var (name, incomplete) in [
      ('a blur', _blur({'Blurriness': #missing})),
      ('a shadow', _shadow({'Softness': #missing})),
    ]) {
      test(name, () => _expectIgnored(incomplete));
    }
  });

  test('A blur applies in both directions without its dimensions', () async {
    _expectSame(
      await _draw([
        _blur({'Blur Dimensions': #missing}),
      ]),
      await _draw([
        _blur({'Blur Dimensions': _value(1)}),
      ]),
    );
  });

  test('A parameter that is not supported can have no value', () async {
    _expectSame(
      await _draw([
        _blur({
          'Repeat Edge Pixels': _value([
            {'t': 0},
            {'t': 60},
          ]),
        }),
      ]),
      await _draw([_blur()]),
    );
    _expectSame(
      await _draw([
        _shadow({'Shadow Only': null}),
      ]),
      await _draw([_shadow()]),
    );
  });

  group('A delegate replaces an ignored effect at the same place:', () {
    for (var (name, delegate, effect, incomplete, other) in [
      (
        'a blur',
        ValueDelegate.blurRadius(const ['Shape'], value: 20),
        _blur({'Blur Dimensions': _value(1)}),
        _blur({'Blurriness': #missing}),
        _shadow(),
      ),
      (
        'a shadow',
        ValueDelegate.dropShadow(
          const ['Shape'],
          value: const DropShadow(
            color: Color(0xFF00FF00),
            direction: 90,
            distance: 20,
            radius: 10,
          ),
        ),
        _shadow(),
        _shadow({'Softness': #missing}),
        _blur(),
      ),
    ]) {
      test(name, () async {
        var delegates = LottieDelegates(values: [delegate]);
        var first = await _draw([effect, other], delegates: delegates);
        var last = await _draw([other, effect], delegates: delegates);
        expect(_same(first, last), isFalse);
        _expectSame(
          await _draw([incomplete, other], delegates: delegates),
          first,
        );
        _expectSame(
          await _draw([other, incomplete], delegates: delegates),
          last,
        );
      });
    }
  });

  group('An animation fails to load when it is', () {
    for (var effect in [_blur(), _shadow()]) {
      var json = _animation([effect]);
      var start = json.indexOf('"ef":[{"ty"');
      var end = json.indexOf('"shapes"');

      test('cut in a ${effect['nm']}', () {
        for (var i = start; i < end; i++) {
          expect(
            () => LottieComposition.parseJsonBytes(
              utf8.encode(json.substring(0, i)),
            ),
            throwsA(
              isA<Exception>().having(
                (e) => '$e',
                'message',
                contains('The animation is incomplete'),
              ),
            ),
            reason: json.substring(start, i),
          );
        }
      });

      test('not valid JSON in a ${effect['nm']}', () {
        for (var i = start; i < end; i++) {
          if (!'0123456789[{'.contains(json[i])) continue;
          var broken = json.replaceRange(i, i, 'x');
          expect(
            () => LottieComposition.parseJsonBytes(utf8.encode(broken)),
            throwsException,
            reason: broken.substring(start, i + 2),
          );
        }
      });
    }
  });
}

final _malformedValues = <(String, Object?)>[
  ('null', null),
  ('a number', 20),
  ('an expression', 'wiggle()'),
  ('a list', [20]),
  ('no value', <String, Object?>{}),
  for (var (name, value) in <(String, Object?)>[
    ('a null value', null),
    ('an empty list', <Object>[]),
    ('a list of null', [null]),
    ('an object', <String, Object?>{}),
    ('a boolean', true),
    ('a text', 'text'),
    (
      'keyframes without a value',
      [
        {'t': 0},
        {'t': 60},
      ],
    ),
    (
      'a keyframe without a value after the animation',
      [
        {
          't': 0,
          's': [20],
        },
        {'t': 70},
        {
          't': 80,
          's': [5],
        },
      ],
    ),
    (
      'keyframes whose values are null',
      [
        {'t': 0, 's': null},
        {'t': 60, 's': null},
      ],
    ),
  ])
    (name, _value(value)),
];

/// Expects [malformed] to have no effect, on its own or with other effects,
/// whatever their order.
Future<void> _expectIgnored(_Json malformed) async {
  for (var progress in [0.0, 0.75]) {
    for (var others in [
      <_Json>[],
      [_blur()],
      [_shadow()],
      [_blur(), _shadow()],
      [_shadow(), _blur()],
    ]) {
      var expected = await _draw(others, progress: progress);
      for (var i = 0; i <= others.length; i++) {
        _expectSame(
          await _draw([...others]..insert(i, malformed), progress: progress),
          expected,
        );
      }
    }
  }
}

typedef _Json = Map<String, Object?>;

_Json _value(Object? value) => {'k': value};

const _emptySlot = <String, Object?>{'sid': 'empty'};

_Json _blur([_Json values = const {}]) => _effect(29, 'Gaussian Blur', [
  (0, 'Blurriness', _value(20)),
  (7, 'Blur Dimensions', _value(2)),
  (7, 'Repeat Edge Pixels', _value(0)),
], values);

/// A green shadow on the right of the content.
_Json _shadow([_Json values = const {}]) => _effect(25, 'Drop Shadow', [
  (2, 'Shadow Color', _value([0, 1, 0, 1])),
  (0, 'Opacity', _value(255)),
  (1, 'Direction', _value(90)),
  (0, 'Distance', _value(20)),
  (0, 'Softness', _value(10)),
  (7, 'Shadow Only', _value(0)),
], values);

/// An effect with [values] instead of the ones of its [parameters]. `#missing`
/// removes the value.
_Json _effect(
  int type,
  String name,
  List<(int, String, _Json)> parameters,
  _Json values,
) => {
  'ty': type,
  'nm': name,
  'en': 1,
  'ef': [
    for (var (type, name, value) in parameters)
      <String, Object?>{
        'ty': type,
        'nm': name,
        if (values[name] != #missing)
          'v': values.containsKey(name) ? values[name] : value,
      },
  ],
};

/// [effect] with another [value] for the [key] of its first parameter.
_Json _with(_Json effect, String key, Object? value) {
  (effect['ef']! as List<_Json>).first[key] = value;
  return effect;
}

/// A red square with [effects].
String _animation(List<_Json> effects) => jsonEncode({
  'v': '5.7.4',
  'fr': 60,
  'ip': 0,
  'op': 60,
  'w': 100,
  'h': 100,
  'slots': {
    'empty': {'p': _value(null)},
  },
  'layers': [
    {
      'ty': 4,
      'nm': 'Shape',
      'ip': 0,
      'op': 60,
      'st': 0,
      'ks': <String, Object?>{},
      'ef': effects,
      'shapes': [
        {
          'ty': 'rc',
          'p': _value([40, 50]),
          's': _value([30, 30]),
          'r': _value(0),
        },
        {
          'ty': 'fl',
          'c': _value([1, 0, 0, 1]),
          'o': _value(100),
        },
      ],
    },
  ],
});

Future<Uint8List> _draw(
  List<_Json> effects, {
  double progress = 0,
  LottieDelegates? delegates,
}) async {
  var composition = LottieComposition.parseJsonBytes(
    utf8.encode(_animation(effects)),
  );
  var drawable = LottieDrawable(composition)
    ..delegates = delegates
    ..setProgress(progress);
  var recorder = ui.PictureRecorder();
  drawable.draw(ui.Canvas(recorder), const Rect.fromLTWH(0, 0, 100, 100));
  var picture = recorder.endRecording();
  var image = await picture.toImage(100, 100);
  var pixels = (await image.toByteData())!.buffer.asUint8List();
  image.dispose();
  picture.dispose();
  return pixels;
}

bool _same(Uint8List a, Uint8List b) {
  for (var i = 0; i < a.length; i++) {
    if (a[i] != b[i]) return false;
  }
  return true;
}

void _expectSame(Uint8List actual, Uint8List expected) {
  expect(_same(actual, expected), isTrue);
}
