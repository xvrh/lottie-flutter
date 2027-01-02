import 'dart:convert';
import 'dart:typed_data';
import 'dart:ui';

import 'package:flutter_test/flutter_test.dart';
import 'package:lottie/lottie.dart';

void main() {
  // The mattes cover (30, 30, 70, 70), these layers are next to them.
  const sides = {
    'on the right of': (74, 30, 16, 40),
    'on the left of': (10, 30, 16, 40),
    'below': (30, 74, 40, 16),
    'above': (30, 10, 40, 16),
  };
  const right = (74, 30, 16, 40);

  /// The opaque layer [matted] takes the opacity of the [matte] that it touches.
  void check(
    String name,
    _Json matte, {
    (int, int, int, int) matted = right,
    _Json? parent,
    List<_Json> children = const [],
    List<ValueDelegate>? delegates,
  }) {
    test(name, () async {
      Future<ByteData> draw(List<_Json> layers) async => _pixels(
        await _drawable(layers, children: children, delegates: delegates),
      );

      var alone = await draw([matte, ?parent]);
      var actual = await draw([
        {...matte, 'td': 1},
        {..._solid(matted), 'tt': 1},
        ?parent,
      ]);

      var (left, top, width, height) = matted;
      var rect = Rect.fromLTWH(
        left.toDouble(),
        top.toDouble(),
        width.toDouble(),
        height.toDouble(),
      );
      var strongest = 0;
      for (var y = 0; y < 100; y++) {
        for (var x = 0; x < 100; x++) {
          var offset = (y * 100 + x) * 4 + 3;
          var isInside = rect.contains(Offset(x + 0.5, y + 0.5));
          var expected = isInside ? alone.getUint8(offset) : 0;
          expect(
            actual.getUint8(offset),
            // Impeller samples a blur differently in a smaller buffer: up to 10
            // levels, also when the layer touches the matte itself.
            closeTo(expected, 12),
            reason: 'at ($x, $y)',
          );
          if (expected > strongest) strongest = expected;
        }
      }
      expect(
        strongest,
        greaterThan(40),
        reason: 'the effect reaches the layer',
      );
    });
  }

  group('A layer that only touches the effect of its matte is drawn:', () {
    for (var MapEntry(key: side, value: matted) in sides.entries) {
      check('$side a blurred solid', _matteSolid([_blur(60)]), matted: matted);
      check('$side a blurred shape', _matteShape([_blur(60)]), matted: matted);
    }

    for (var (side, direction) in [
      ('on the right of', 90),
      ('on the left of', 270),
      ('below', 180),
      ('above', 0),
    ]) {
      check(
        '$side a solid, in its shadow',
        _matteSolid([_shadow(direction: direction)]),
        matted: sides[side]!,
      );
    }

    check('a shadow that turns with its solid', {
      ..._solid((30, 70, 40, 40), effects: [_shadow(direction: 180)]),
      'ks': _transform(30, 70, rotation: -90),
    });
    var hardShadow = _shadow(distance: 10, softness: 0);
    check(
      'a scaled solid, in its hard shadow',
      {
        ..._solid((30, 30, 10, 10), effects: [hardShadow]),
        'ks': _transform(30, 30, scale: 400),
      },
      matted: (85, 30, 12, 40),
    );
    check(
      'a solid with a scaled parent, in its hard shadow',
      {
        ..._solid((0, 0, 10, 10), effects: [hardShadow]),
        'parent': 9,
      },
      parent: {
        'ty': 3,
        'nm': 'parent',
        'ind': 9,
        'ks': _transform(30, 30, scale: 400),
        ..._time,
      },
      matted: (85, 30, 12, 40),
    );
    check(
      'a solid with a blur and a shadow',
      _matteSolid([_blur(20), _shadow()]),
    );
    check('a blurred image', {
      'ty': 2,
      'nm': 'matte',
      'refId': 'image',
      'ks': _transform(30, 30),
      'ef': [_blur(60)],
      ..._time,
    });
    check(
      'a blurred pre-composition',
      _precomp(effects: [_blur(60)]),
      children: [_solid((10, 10, 40, 40))],
    );
    for (var (name, effect) in [
      ('blurred', _blur(60)),
      ('shadowed', _shadow()),
    ]) {
      check(
        'a pre-composition that contains a $name layer',
        _precomp(),
        children: [
          _solid((10, 10, 40, 40), effects: [effect]),
        ],
      );
    }
    check(
      'a pre-composition that contains a pre-composition of a blurred layer',
      _precomp(left: 10, top: 10),
      children: [_precomp(left: 10, top: 10, refId: 'inner')],
    );
    check(
      'a scaled pre-composition that contains a blurred layer',
      _precomp(left: 24, top: 24, scale: 200),
      children: [
        _solid((3, 3, 20, 20), effects: [_blur(30)]),
      ],
    );
    check(
      'a solid blurred by a delegate',
      _matteSolid(),
      delegates: [
        ValueDelegate.blurRadius(['matte'], value: 60),
      ],
    );
  });

  test('A layer out of the canvas is drawn when its shadow is visible and its '
      'matte is a pre-composition without a size', () async {
    var matte = _precomp(left: 40, top: 130, refId: 'inner')
      ..remove('w')
      ..remove('h');
    var drawable = await _drawable(
      [
        {
          ..._precomp(
            left: -100,
            top: -100,
            effects: [_shadow(distance: 60, softness: 0)],
          ),
          'w': 300,
          'h': 300,
        },
      ],
      children: [
        {...matte, 'td': 1},
        {..._solid((50, 140, 40, 40)), 'tt': 1},
      ],
    );
    expect(_alpha(await _pixels(drawable), 30, 60), greaterThan(40));
  });

  test('A layer next to its matte needs no offscreen buffer', () async {
    for (var (name, matte, children) in [
      ('no effect', _matteSolid(), <_Json>[]),
      ('no blur', _matteSolid([_blur(0)]), <_Json>[]),
      (
        'no effect in a pre-composition',
        _precomp(),
        [_solid((10, 10, 40, 40))],
      ),
    ]) {
      var drawable = await _drawable([
        {...matte, 'td': 1},
        {..._solid(right), 'tt': 1},
      ], children: children);
      var canvas = _RecordingCanvas();
      drawable.draw(canvas, _rect);
      expect(
        canvas.invocations.where((i) => i.invocation.memberName == #saveLayer),
        isEmpty,
        reason: name,
      );
    }
  });

  test(
    'A blur that a delegate no longer gives does not extend the matte',
    () async {
      var drawable = await _drawable(
        [
          {..._matteSolid(), 'td': 1},
          {..._solid(right), 'tt': 1},
        ],
        delegates: [
          ValueDelegate.blurRadius(['matte'], value: 60),
        ],
      );
      expect(_alpha(await _pixels(drawable), 75, 50), greaterThan(40));

      drawable.delegates = const LottieDelegates(values: []);
      expect(_alpha(await _pixels(drawable), 75, 50), 0);
    },
  );
}

typedef _Json = Map<String, Object?>;

const _rect = Rect.fromLTWH(0, 0, 100, 100);
const _time = {'ip': 0, 'op': 30, 'st': 0};

class _RecordingCanvas extends TestRecordingCanvas {
  @override
  Rect getLocalClipBounds() => _rect;
}

Future<LottieDrawable> _drawable(
  List<_Json> layers, {
  List<_Json> children = const [],
  List<ValueDelegate>? delegates,
}) async {
  var composition = await LottieComposition.fromBytes(
    utf8.encode(
      jsonEncode({
        'v': '5.7.0',
        'fr': 30,
        'ip': 0,
        'op': 30,
        'w': 100,
        'h': 100,
        'assets': [
          {'id': 'image', 'w': 40, 'h': 40, 'u': '', 'p': 'image.png', 'e': 0},
          {'id': 'children', 'layers': children},
          {
            'id': 'inner',
            'layers': [
              _solid((10, 10, 40, 40), effects: [_blur(60)]),
            ],
          },
        ],
        'layers': layers,
      }),
    ),
  );
  var recorder = PictureRecorder();
  Canvas(recorder).drawColor(const Color(0xffffffff), BlendMode.src);
  composition.images['image']!.loadedImage = await recorder
      .endRecording()
      .toImage(40, 40);
  return LottieDrawable(composition)
    ..delegates = LottieDelegates(values: delegates)
    ..setProgress(0);
}

Future<ByteData> _pixels(LottieDrawable drawable) async {
  var recorder = PictureRecorder();
  drawable.draw(Canvas(recorder), _rect);
  var image = await recorder.endRecording().toImage(100, 100);
  return (await image.toByteData())!;
}

int _alpha(ByteData pixels, int x, int y) =>
    pixels.getUint8((y * 100 + x) * 4 + 3);

_Json _matteSolid([List<_Json> effects = const []]) => {
  ..._solid((30, 30, 40, 40), effects: effects),
  'nm': 'matte',
};

_Json _solid((int, int, int, int) rect, {List<_Json> effects = const []}) {
  var (left, top, width, height) = rect;
  return {
    'ty': 1,
    'nm': 'solid',
    'sw': width,
    'sh': height,
    'sc': '#ffffff',
    'ks': _transform(left, top),
    'ef': effects,
    ..._time,
  };
}

_Json _matteShape(List<_Json> effects) => {
  'ty': 4,
  'nm': 'matte',
  'ks': _transform(0, 0),
  'ef': effects,
  'shapes': [
    {
      'ty': 'rc',
      'd': 1,
      'p': _value([50, 50]),
      's': _value([40, 40]),
      'r': _value(0),
    },
    {
      'ty': 'fl',
      'c': _value([1, 1, 1, 1]),
      'o': _value(100),
    },
  ],
  ..._time,
};

_Json _precomp({
  int left = 20,
  int top = 20,
  int scale = 100,
  String refId = 'children',
  List<_Json> effects = const [],
}) => {
  'ty': 0,
  'nm': 'matte',
  'refId': refId,
  'w': 80,
  'h': 80,
  'ks': _transform(left, top, scale: scale),
  'ef': effects,
  ..._time,
};

_Json _transform(int left, int top, {int rotation = 0, int scale = 100}) => {
  'p': _value([left, top]),
  'a': _value([0, 0]),
  's': _value([scale, scale]),
  'r': _value(rotation),
  'o': _value(100),
};

_Json _blur(num blurriness) => {
  'ty': 29,
  'ef': [
    {'ty': 0, 'nm': 'Blurriness', 'v': _value(blurriness)},
  ],
};

_Json _shadow({num direction = 90, num distance = 20, num softness = 10}) => {
  'ty': 25,
  'ef': [
    for (var (type, name, value) in [
      (2, 'Shadow Color', [0, 0, 0]),
      (0, 'Opacity', 255),
      (1, 'Direction', direction),
      (0, 'Distance', distance),
      (0, 'Softness', softness),
    ])
      {'ty': type, 'nm': name, 'v': _value(value)},
  ],
};

_Json _value(Object value) => {'a': 0, 'k': value};
