import 'dart:convert';
import 'dart:typed_data';
import 'dart:ui';

import 'package:flutter_test/flutter_test.dart';
import 'package:lottie/lottie.dart';

void main() {
  group('A group without a transform is drawn like with a default one', () {
    void check(
      String description,
      _Json Function(List<_Json> transform) json,
      List<ValueDelegate> Function() delegates,
    ) {
      test(description, () async {
        var original = await _render(_drawable(json([])));
        var expected = await _render(
          _drawable(json([_defaultTransform]), delegates()),
        );
        expect(expected, isNot(original));

        var drawable = _drawable(json([]), delegates());
        expect(await _render(drawable), expected);

        drawable.delegates = null;
        expect(await _render(drawable), original);
      });
    }

    const keyPath = ['Layer', 'Group'];
    for (var (description, delegates) in [
      (
        'an anchor point',
        () => [
          ValueDelegate.transformAnchorPoint(
            keyPath,
            value: const Offset(10, 5),
          ),
        ],
      ),
      ('a position', () => [_position(keyPath)]),
      (
        'a relative position',
        () => [
          ValueDelegate.transformPosition(
            keyPath,
            relative: const Offset(10, 15),
          ),
        ],
      ),
      (
        'a scale',
        () => [
          ValueDelegate.transformScale(keyPath, value: const Offset(1.4, 0.6)),
        ],
      ),
      (
        'a rotation',
        () => [ValueDelegate.transformRotation(keyPath, value: 20)],
      ),
      (
        'an opacity',
        () => [ValueDelegate.transformOpacity(keyPath, value: 40)],
      ),
      ('a skew', () => [ValueDelegate.transformSkew(keyPath, value: 30)]),
      (
        'a skew and its angle',
        () => [
          ValueDelegate.transformSkew(keyPath, value: 30),
          ValueDelegate.transformSkewAngle(keyPath, value: 45),
        ],
      ),
    ]) {
      check(
        'with $description',
        (transform) => _composition([
          _group('Group', [..._square, ...transform]),
        ]),
        delegates,
      );
    }

    check(
      'inside another group',
      (transform) => _composition([
        _group('Outer', [
          _group('Group', [..._square, ...transform]),
          _defaultTransform,
        ]),
      ]),
      () => [
        _position(['Layer', 'Outer', 'Group']),
      ],
    );

    check(
      'around another group',
      (transform) => _composition([
        _group('Group', [
          _group('Inner', [..._square, _defaultTransform]),
          ...transform,
        ]),
      ]),
      () => [_position(keyPath)],
    );

    check(
      'when its path is filled outside of it',
      (transform) => _composition([
        _group('Group', [_square.first, ...transform]),
        _square.last,
      ]),
      () => [_position(keyPath)],
    );

    for (var keyPath in [
      ['**'],
      ['Layer', '**'],
      ['Layer', '*'],
    ]) {
      check(
        'with the key path $keyPath',
        (transform) => _composition([
          _group(null, [
            _group('Inner', [..._square, ...transform]),
            ...transform,
          ]),
        ]),
        () => [_position(keyPath)],
      );
    }
  });

  for (var keyPath in [
    ['Layer', 'Group'],
    ['**'],
  ]) {
    test(
      'A group without a transform fades with the key path $keyPath',
      () async {
        LottieDrawable drawable(List<_Json> transform) => _drawable(
          _composition([
            _group('Group', [..._square, ...transform]),
          ]),
          [
            ValueDelegate.transformOpacity(
              keyPath,
              callback: (frame) => (frame.overallProgress * 100).round(),
            ),
          ],
        );

        var actual = drawable([]);
        var expected = drawable([_defaultTransform]);
        var frames = <Uint8List>[];
        for (var progress in [0.0, 0.25, 0.75, 0.5]) {
          actual.setProgress(progress);
          expected.setProgress(progress);
          var frame = await _render(expected);
          expect(await _render(actual), frame);
          expect(frames, isNot(contains(equals(frame))));
          frames.add(frame);
        }
      },
    );
  }

  test('A group without a transform follows a new value', () async {
    var json = _composition([_group('Group', _square)]);
    LottieDelegates rotation(double value) => LottieDelegates(
      values: [
        ValueDelegate.transformRotation(['Layer', 'Group'], value: value),
      ],
    );

    var drawable = _drawable(json)..delegates = rotation(20);
    var before = await _render(drawable);
    drawable.delegates = rotation(40);

    var after = await _render(drawable);
    expect(after, isNot(before));
    expect(after, await _render(_drawable(json)..delegates = rotation(40)));
  });
}

typedef _Json = Map<String, Object>;

ValueDelegate _position(List<String> keyPath) =>
    ValueDelegate.transformPosition(keyPath, value: const Offset(10, 15));

const _defaultTransform = <String, Object>{
  'ty': 'tr',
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
  'o': {'k': 100},
  'sk': {'k': 0},
  'sa': {'k': 0},
};

const _square = <_Json>[
  {
    'ty': 'rc',
    'p': {
      'k': [40, 40],
    },
    's': {
      'k': [30, 20],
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

_Json _group(String? name, List<_Json> items) => {
  'ty': 'gr',
  'nm': ?name,
  'it': items,
};

_Json _composition(List<_Json> shapes) => {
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
      'ks': <String, Object>{},
      'shapes': shapes,
    },
  ],
};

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
