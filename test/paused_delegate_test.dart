import 'dart:convert';
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lottie/lottie.dart';
import 'package:lottie/src/animation/keyframe/double_keyframe_animation.dart';
import 'package:lottie/src/render_lottie.dart';
import 'package:lottie/src/value/keyframe.dart';
import 'package:lottie/src/value/lottie_frame_info.dart';
import 'package:lottie/src/value/lottie_value_callback.dart';

const _progress = 0.4;

void main() {
  for (var animated in [false, true]) {
    group('While paused, a shape ${animated ? 'animated' : 'fixed'} in the '
        'file follows a delegate of', () {
      for (var property in _properties(animated: animated)) {
        test(property.name, () => _expectFollowed(property));
      }
    });
  }

  group('While paused, a rectangle follows a delegate of its position', () {
    _Property<Offset> property(Object position) => _Property(
      'position',
      _rectangle(position: position),
      ValueDelegate.position,
      const Offset(70, 30),
      const Offset(50, 70),
      const Offset(9, 9),
    );

    test('with its x and y animated separately', () async {
      await _expectFollowed(
        property({
          's': true,
          'x': _animated([20], [60]),
          'y': _animated([30], [50]),
        }),
      );
    });

    test('with a trim path', () async {
      await _expectFollowed(
        property(_fixed([30, 30])),
        paint: [
          {'ty': 'tm', 's': _fixed(0), 'e': _fixed(60), 'o': _fixed(0), 'm': 1},
          {
            'ty': 'st',
            'c': _fixed([0, 0, 1, 1]),
            'o': _fixed(100),
            'w': _fixed(4),
            'lc': 1,
            'lj': 1,
          },
        ],
      );
    });

    test('in a pre-composition', () async {
      await _expectFollowed(property(_fixed([30, 30])), inPreComposition: true);
    });
  });

  for (var (name, create, first, second) in [
    (
      'position',
      ValueDelegate.position,
      const Offset(50, 70),
      const Offset(40, 20),
    ),
    (
      'size',
      ValueDelegate.rectangleSize,
      const Offset(10, 40),
      const Offset(30, 10),
    ),
  ]) {
    test('While paused, all the shapes follow a delegate of their '
        '$name', () async {
      ValueDelegate<Offset> all(Offset value) => create(['**'], value: value);
      ValueDelegate<Offset> one(Offset value) =>
          create(['Layer', 'Group 1', 'Shape'], value: value);

      await _expectSteps(_threeRectangles, [
        ('added', () => all(first)),
        ('changed', () => all(second)),
        ('removed', () => null),
        ('added again', () => all(first)),
        ('replaced by one for a single shape', () => one(second)),
        ('replaced by one for all the shapes', () => all(first)),
        ('removed again', () => null),
      ]);
    });
  }

  group('A paused Lottie widget', () {
    for (var (description, cache) in [
      ('without a cache', null),
      ('with RenderCache.drawingCommands', RenderCache.drawingCommands),
      ('with RenderCache.raster', RenderCache.raster),
    ]) {
      testWidgets('follows its delegates $description', (tester) async {
        ValueDelegate<Offset> one({Offset? value, Offset? relative}) =>
            ValueDelegate.position(
              ['Layer', 'Group 1', 'Shape'],
              value: value,
              relative: relative,
            );
        ValueDelegate<Offset> all(Offset value) =>
            ValueDelegate.position(['**'], value: value);
        var steps = <(String, ValueDelegate? Function())>[
          ('added', () => one(value: const Offset(40, 60))),
          ('changed', () => one(value: const Offset(60, 20))),
          ('relative', () => one(relative: const Offset(9, 9))),
          ('removed', () => null),
          ('added to all', () => all(const Offset(40, 60))),
          ('changed for all', () => all(const Offset(60, 20))),
          ('removed from all', () => null),
        ];

        await tester.pumpWidget(_widget(null, cache: cache));
        var images = <Uint8List>[];
        for (var (_, delegate) in steps) {
          await tester.pumpWidget(
            _widget(_delegates(delegate()), cache: cache),
          );
          images.add(await _capture(tester));
        }

        for (var (i, (step, delegate)) in steps.indexed) {
          await tester.pumpWidget(const SizedBox());
          await tester.pumpWidget(_widget(_delegates(delegate())));
          expect(
            listEquals(images[i], await _capture(tester)),
            isTrue,
            reason: step,
          );
          if (i > 0) {
            expect(listEquals(images[i], images[i - 1]), isFalse, reason: step);
          }
        }
      });
    }

    testWidgets('only repaints when it gets other delegates', (tester) async {
      LottieDelegates create() => LottieDelegates(
        values: [
          ValueDelegate.position(['**'], value: const Offset(40, 60)),
        ],
      );
      var delegates = create();
      var paints = 0;
      debugOnProfilePaint = (renderObject) {
        if (renderObject is RenderLottie) paints++;
      };

      for (var (description, build, expected) in [
        ('no delegates', () => null, 0),
        ('the same delegates', () => delegates, 0),
        (
          'the same list of values',
          () => LottieDelegates(values: delegates.values),
          0,
        ),
        ('new delegates', create, 5),
      ]) {
        await tester.pumpWidget(_widget(build()));
        paints = 0;
        for (var i = 0; i < 5; i++) {
          await tester.pumpWidget(_widget(build()));
        }
        expect(paints, expected, reason: description);
      }

      debugOnProfilePaint = null;
    });
  });

  test('A value callback notifies the animations that use it', () {
    var notified = <String>[];
    DoubleKeyframeAnimation animation(String name) =>
        DoubleKeyframeAnimation([Keyframe.nonAnimated(1.0)])
          ..addUpdateListener(() => notified.add(name));
    List<String> takeNotified() {
      var result = notified.toList();
      notified.clear();
      return result;
    }

    var a = animation('a');
    var b = animation('b');
    var shared = LottieValueCallback<double>(2);
    a.setValueCallback(shared);
    b.setValueCallback(shared);
    expect(takeNotified(), ['a', 'b']);

    a.setValueCallback(shared);
    expect(takeNotified(), isEmpty);
    shared.setValue(3);
    expect(takeNotified(), ['a', 'b']);

    b.setValueCallback(LottieValueCallback<double>(4));
    expect(takeNotified(), ['b']);
    shared.setValue(5);
    expect(takeNotified(), ['a']);

    a.setValueCallback(null);
    expect(takeNotified(), ['a']);
    shared.setValue(6);
    expect(takeNotified(), isEmpty);
  });
}

typedef _Create<T> = ValueDelegate<T> Function(
  List<String> keyPath, {
  T? value,
  T Function(LottieFrameInfo<T>)? callback,
  T? relative,
});

/// A property of [shape], and the values that its delegates give.
class _Property<T> {
  final String name;
  final Map<String, Object> shape;
  final _Create<T> create;
  final T first;
  final T second;
  final T relative;

  _Property(
    this.name,
    this.shape,
    this.create,
    this.first,
    this.second,
    this.relative,
  );

  List<(String, ValueDelegate? Function())> steps(List<String> keyPath) => [
    ('added', () => create(keyPath, value: first)),
    ('changed', () => create(keyPath, value: second)),
    ('removed', () => null),
    ('added again', () => create(keyPath, value: second)),
    ('changed to a callback', () => create(keyPath, callback: (_) => first)),
    ('changed to a relative value', () => create(keyPath, relative: relative)),
    ('replaced', () => create(['**', 'Shape'], value: first)),
    ('removed again', () => null),
  ];
}

List<_Property> _properties({required bool animated}) {
  Object value(Object start, Object end) =>
      animated ? _animated(start, end) : _fixed(start);

  var rectangle = _rectangle(
    position: value([30, 30], [40, 50]),
    size: value([20, 20], [30, 24]),
    radius: value([1], [3]),
  );
  var ellipse = {
    'ty': 'el',
    'p': value([30, 30], [40, 50]),
    's': value([20, 20], [30, 24]),
  };
  Map<String, Object> polystar({required bool isStar}) => {
    'ty': 'sr',
    'sy': isStar ? 1 : 2,
    'p': value([40, 40], [50, 50]),
    'pt': value([5], [6]),
    'r': value([0], [30]),
    'or': value([20], [25]),
    'os': value([0], [10]),
    if (isStar) ...{
      'ir': value([8], [12]),
      'is': value([0], [10]),
    },
  };

  _Property<Offset> position(String name, Map<String, Object> shape) =>
      _Property(
        '$name position',
        shape,
        ValueDelegate.position,
        const Offset(70, 30),
        const Offset(50, 70),
        const Offset(9, 9),
      );
  _Property<Offset> size(
    String name,
    Map<String, Object> shape,
    _Create<Offset> create,
  ) => _Property(
    '$name size',
    shape,
    create,
    const Offset(40, 20),
    const Offset(10, 40),
    const Offset(9, 9),
  );

  var star = polystar(isStar: true);
  var polygon = polystar(isStar: false);
  return [
    position('rectangle', rectangle),
    size('rectangle', rectangle, ValueDelegate.rectangleSize),
    _Property<double>(
      'rectangle corner radius',
      rectangle,
      ValueDelegate.cornerRadius,
      8.0,
      4.0,
      3.0,
    ),
    position('ellipse', ellipse),
    size('ellipse', ellipse, ValueDelegate.ellipseSize),
    for (var (shapeName, shape) in [('star', star), ('polygon', polygon)]) ...[
      position(shapeName, shape),
      for (var (name, create, first, second, relative) in [
        ('points', ValueDelegate.polystarPoints, 7.0, 3.0, 1.0),
        ('rotation', ValueDelegate.polystarRotation, 20.0, 50.0, 9.0),
        ('outer radius', ValueDelegate.polystarOuterRadius, 30.0, 12.0, 3.0),
        (
          'outer roundness',
          ValueDelegate.polystarOuterRoundedness,
          80.0,
          40.0,
          30.0,
        ),
      ])
        _Property<double>(
          '$shapeName $name',
          shape,
          create,
          first,
          second,
          relative,
        ),
    ],
    for (var (name, create, first, second, relative) in [
      ('inner radius', ValueDelegate.polystarInnerRadius, 15.0, 3.0, 3.0),
      (
        'inner roundness',
        ValueDelegate.polystarInnerRoundedness,
        80.0,
        40.0,
        30.0,
      ),
    ])
      _Property<double>('star $name', star, create, first, second, relative),
  ];
}

Future<void> _expectFollowed(
  _Property property, {
  List<Object>? paint,
  bool inPreComposition = false,
}) => _expectSteps(
  _composition([
    _group('Group', property.shape, paint: paint),
  ], inPreComposition: inPreComposition),
  property.steps([
    if (inPreComposition) 'Composition',
    'Layer',
    'Group',
    'Shape',
  ]),
);

/// Changes the delegate of a drawable already drawn, at the same progress: each
/// step must draw the same thing as a new drawable created with its delegate.
Future<void> _expectSteps(
  LottieComposition composition,
  List<(String, ValueDelegate? Function())> steps,
) async {
  var drawable = LottieDrawable(composition)..setProgress(_progress);
  var previous = await _render(drawable);
  for (var (step, delegate) in steps) {
    drawable.delegates = _delegates(delegate());
    var pixels = await _render(drawable);
    var expected = await _render(
      LottieDrawable(composition, delegates: _delegates(delegate()))
        ..setProgress(_progress),
    );

    expect(listEquals(expected, previous), isFalse, reason: step);
    expect(listEquals(pixels, expected), isTrue, reason: step);
    previous = pixels;
  }
}

LottieDelegates? _delegates(ValueDelegate? delegate) =>
    delegate == null ? null : LottieDelegates(values: [delegate]);

Future<Uint8List> _render(LottieDrawable drawable) async {
  var recorder = ui.PictureRecorder();
  drawable.draw(Canvas(recorder), const Rect.fromLTWH(0, 0, 100, 100));
  var picture = recorder.endRecording();
  var image = await picture.toImage(100, 100);
  picture.dispose();
  return _pixels(image);
}

Future<Uint8List> _pixels(ui.Image image) async {
  var pixels = (await image.toByteData())!;
  image.dispose();
  return pixels.buffer.asUint8List();
}

final _boundaryKey = GlobalKey();

Widget _widget(LottieDelegates? delegates, {RenderCache? cache}) => Center(
  child: RepaintBoundary(
    key: _boundaryKey,
    child: Lottie(
      composition: _threeRectangles,
      controller: const AlwaysStoppedAnimation(_progress),
      delegates: delegates,
      renderCache: cache,
      width: 100,
      height: 100,
    ),
  ),
);

Future<Uint8List> _capture(WidgetTester tester) async {
  var boundary = tester.renderObject<RenderRepaintBoundary>(
    find.byKey(_boundaryKey),
  );
  return (await tester.runAsync(
    () async => _pixels(await boundary.toImage()),
  ))!;
}

final _threeRectangles = _composition([
  for (var (i, color) in [
    [1, 0, 0, 1],
    [0, 1, 0, 1],
    [0, 0, 1, 1],
  ].indexed)
    _group(
      'Group $i',
      _rectangle(position: _fixed([20 + 30 * i, 30])),
      paint: [
        {'ty': 'fl', 'c': _fixed(color), 'o': _fixed(50)},
      ],
    ),
]);

LottieComposition _composition(
  List<Object> groups, {
  bool inPreComposition = false,
}) {
  var layer = {
    'ty': 4,
    'nm': 'Layer',
    'ind': 1,
    'ip': 0,
    'op': 40,
    'ks': <String, Object>{},
    'shapes': groups,
  };
  return LottieComposition.parseJsonBytes(
    utf8.encode(
      jsonEncode({
        'v': '5.7.4',
        'fr': 10,
        'ip': 0,
        'op': 40,
        'w': 100,
        'h': 100,
        'assets': [
          {
            'id': 'composition',
            'layers': [layer],
          },
        ],
        'layers': [
          if (inPreComposition)
            {
              'ty': 0,
              'nm': 'Composition',
              'refId': 'composition',
              'ind': 1,
              'ip': 0,
              'op': 40,
              'w': 100,
              'h': 100,
              'ks': <String, Object>{},
            }
          else
            layer,
        ],
      }),
    ),
  );
}

Object _group(String name, Map<String, Object> shape, {List<Object>? paint}) =>
    {
      'ty': 'gr',
      'nm': name,
      'it': [
        {...shape, 'nm': 'Shape'},
        ...paint ??
            [
              {
                'ty': 'fl',
                'c': _fixed([0, 0, 1, 1]),
                'o': _fixed(100),
              },
            ],
        {'ty': 'tr'},
      ],
    };

Map<String, Object> _rectangle({
  required Object position,
  Object? size,
  Object? radius,
}) => {
  'ty': 'rc',
  'p': position,
  's': size ?? _fixed([20, 20]),
  'r': radius ?? _fixed(0),
};

Object _fixed(Object value) => {'a': 0, 'k': value};

Object _animated(Object start, Object end) => {
  'a': 1,
  'k': [
    {
      't': 0,
      's': start,
      'o': {'x': 0.6, 'y': 0},
      'i': {'x': 0.4, 'y': 1},
    },
    {'t': 40, 's': end},
  ],
};
