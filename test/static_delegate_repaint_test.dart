import 'dart:convert';
import 'dart:ui' hide TextStyle;

import 'package:flutter/foundation.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/widgets.dart' hide Image;
import 'package:flutter_test/flutter_test.dart';
import 'package:lottie/lottie.dart';
import 'package:lottie/src/animation/content/content_group.dart';
import 'package:lottie/src/animation/keyframe/base_keyframe_animation.dart';
import 'package:lottie/src/animation/keyframe/double_keyframe_animation.dart';
import 'package:lottie/src/frame_changes.dart';
import 'package:lottie/src/lottie_drawable.dart' show RenderCacheContext;
import 'package:lottie/src/lottie_property.dart';
import 'package:lottie/src/model/animatable/animatable_transform.dart';
import 'package:lottie/src/model/key_path_element.dart';
import 'package:lottie/src/model/layer/null_layer.dart';
import 'package:lottie/src/render_cache/store_raster.dart';
import 'package:lottie/src/render_lottie.dart';
import 'package:lottie/src/value/lottie_frame_info.dart';
import 'package:lottie/src/value/lottie_value_callback.dart';

typedef _Json = Map<String, Object>;

const _red = Color(0xffff0000);
const _blue = Color(0xff0000ff);

/// The compositions have 60 frames at 30 fps, and nothing moves in the file.
const _frameCount = 60;
const _frames = [5, 10, 15, 20, 25, 30, 35, 40, 45, 50];

const _shapePath = ['Layer', 'Group', 'Shape'];
const _paintPath = ['Layer', 'Group', 'Paint'];

final _fillColor = _Case<Color>(
  'the color of a fill',
  _shapeLayer(),
  _paintPath,
  _colorAt,
  ValueDelegate.color,
);

final _solidColor = _Case<Color>(
  'the color of a solid layer',
  _solid,
  const ['Layer'],
  _colorAt,
  ValueDelegate.color,
);

final _missingRotation = _Case<double>(
  'the missing rotation of a layer',
  _shapeLayer(),
  const ['Layer'],
  (progress) => 40 * progress,
  ValueDelegate.transformRotation,
);

final _dropShadow = _Case<DropShadow>(
  'the missing drop shadow of a layer',
  _shapeLayer(),
  const ['Layer'],
  _shadowAt,
  ValueDelegate.dropShadow,
);

final _path = _Case<Path>(
  'the path of a shape',
  _shapeLayer(
    shape: {
      'ty': 'sh',
      'ks': _fixed({
        'c': true,
        'v': [
          [20, 20],
          [50, 20],
          [50, 50],
        ],
        'i': List.filled(3, [0, 0]),
        'o': List.filled(3, [0, 0]),
      }),
    },
  ),
  _shapePath,
  (progress) => Path()..addRect(Rect.fromLTWH(20, 20, 10 + 50 * progress, 20)),
  ValueDelegate.path,
);

final _cases = <_Case<Object>>[
  _fillColor,
  _solidColor,
  _missingRotation,
  _dropShadow,
  _path,
  for (var (name, paint) in [
    ('fill', _fill),
    ('stroke', _stroke),
    ('gradient fill', _gradientFill),
    ('gradient stroke', _gradientStroke),
  ]) ...[
    _Case<int>(
      'the opacity of a $name',
      _shapeLayer(paint: paint),
      _paintPath,
      _opacityAt,
      ValueDelegate.opacity,
    ),
    _colorFilter('a $name', _shapeLayer(paint: paint), _paintPath),
    if (paint == _gradientFill || paint == _gradientStroke)
      _Case<List<Color>>(
        'the colors of a $name',
        _shapeLayer(paint: paint),
        _paintPath,
        (progress) => [_colorAt(progress), _blue],
        ValueDelegate.gradientColor,
      ),
  ],
  _Case<Color>(
    'the color of a stroke',
    _shapeLayer(paint: _stroke),
    _paintPath,
    _colorAt,
    ValueDelegate.strokeColor,
  ),
  _Case<double>(
    'the width of a stroke',
    _shapeLayer(paint: _stroke),
    _paintPath,
    (progress) => 1 + 20 * progress,
    ValueDelegate.strokeWidth,
  ),
  for (var (name, create) in [
    ('position', ValueDelegate.position),
    ('size', ValueDelegate.rectangleSize),
  ])
    _Case<Offset>(
      'the $name of a rectangle',
      _shapeLayer(),
      _shapePath,
      _offsetAt,
      create,
    ),
  _Case<double>(
    'the corner radius of a rectangle',
    _shapeLayer(),
    _shapePath,
    (progress) => 15 * progress,
    ValueDelegate.cornerRadius,
  ),
  for (var (name, create) in [
    ('position', ValueDelegate.position),
    ('size', ValueDelegate.ellipseSize),
  ])
    _Case<Offset>(
      'the $name of an ellipse',
      _shapeLayer(
        shape: {
          'ty': 'el',
          'p': _fixed([40, 40]),
          's': _fixed([40, 30]),
        },
      ),
      _shapePath,
      _offsetAt,
      create,
    ),
  _Case<Offset>(
    'the position of a star',
    _shapeLayer(shape: _star),
    _shapePath,
    _offsetAt,
    ValueDelegate.position,
  ),
  for (var (name, scale, create) in [
    ('points', 12.0, ValueDelegate.polystarPoints),
    ('rotation', 60.0, ValueDelegate.polystarRotation),
    ('inner radius', 30.0, ValueDelegate.polystarInnerRadius),
    ('outer radius', 40.0, ValueDelegate.polystarOuterRadius),
    ('inner roundness', 200.0, ValueDelegate.polystarInnerRoundedness),
    ('outer roundness', 200.0, ValueDelegate.polystarOuterRoundedness),
  ])
    _Case<double>(
      'the $name of a star',
      _shapeLayer(shape: _star),
      _shapePath,
      (progress) => 3 + scale * progress,
      create,
    ),
  for (var (name, scale, create) in [
    ('copies', 12.0, ValueDelegate.repeaterCopies),
    ('offset', 5.0, ValueDelegate.repeaterOffset),
  ])
    _Case<double>(
      'the $name of a repeater',
      _repeaterLayer({
        'p': _fixed([4, 4]),
      }),
      const ['Layer', 'Repeater'],
      (progress) => 1 + scale * progress,
      create,
    ),
  for (var (state, effects) in [
    ('fixed', _effects),
    ('missing', const <Object>[]),
  ])
    _Case<double>(
      'the $state blur of a layer',
      {..._shapeLayer(), 'ef': effects},
      const ['Layer'],
      (progress) => 2 + 30 * progress,
      ValueDelegate.blurRadius,
    ),
  _Case<DropShadow>(
    'the fixed drop shadow of a layer',
    {..._shapeLayer(), 'ef': _effects},
    const ['Layer'],
    _shadowAt,
    ValueDelegate.dropShadow,
  ),
  _colorFilter('a solid layer', _solid, const ['Layer']),
  _colorFilter('an image layer', _image, const ['Layer']),
  for (var (name, create) in [
    ('color', ValueDelegate.color),
    ('stroke color', ValueDelegate.strokeColor),
  ])
    _Case<Color>(
      'the $name of a text',
      _text,
      const ['Layer'],
      _colorAt,
      create,
    ),
  for (var (name, scale, create) in [
    ('stroke width', 15.0, ValueDelegate.strokeWidth),
    ('tracking', 20.0, ValueDelegate.textTracking),
    ('size', 40.0, ValueDelegate.textSize),
  ])
    _Case<double>(
      'the $name of a text',
      _text,
      const ['Layer'],
      (progress) => 2 + scale * progress,
      create,
    ),
  for (var property in _transformProperties) ...[
    for (var (state, transform) in [
      ('fixed', {...property.others, ...property.json}),
      ('missing', property.others),
    ]) ...[
      if (state == 'fixed' || property.name != 'rotation')
        property.toCase(
          'the $state ${property.name} of a layer',
          _shapeLayer(transform: transform),
          const ['Layer'],
        ),
      property.toCase(
        'the $state ${property.name} of a group',
        _shapeLayer(groupTransform: transform),
        const ['Layer', 'Group'],
      ),
    ],
    // The skew angle has no effect without a skew.
    if (property.others.isEmpty)
      property.toCase(
        'the ${property.name} of a group without a transform',
        _shapeLayer(groupTransform: null),
        const ['Layer', 'Group'],
      ),
  ],
  for (var property in _repeaterProperties)
    for (var (state, transform) in [
      ('fixed', {...property.others, ...property.json}),
      ('missing', property.others),
    ])
      property.toCase(
        'the $state ${property.name} of a repeater',
        _repeaterLayer(transform),
        const ['Layer', 'Repeater'],
      ),
];

const _add = 2, _subtract = 3;

/// Merge, add, subtract, intersect and exclude the intersections.
const _mergeModes = [1, _add, _subtract, 4, 5];

/// The properties of the shapes and of the groups that merge paths combine. The
/// opacity of such a group has no effect.
final _mergedCases = [
  for (var testCase in _cases)
    if (identical(testCase.path, _shapePath) ||
        listEquals(testCase.path, const ['Layer', 'Group']) &&
            !testCase.name.contains('opacity'))
      testCase,
];

final _position = _TransformProperty<Offset>(
  'position',
  {
    'p': _fixed([3, 4]),
  },
  (progress) => Offset(40 * progress, 10),
  ValueDelegate.transformPosition,
);

final _scale = _TransformProperty<Offset>(
  'scale',
  {
    's': _fixed([90, 90]),
  },
  (progress) => Offset(1 + progress, 1),
  ValueDelegate.transformScale,
);

final _rotation = _TransformProperty<double>(
  'rotation',
  {'r': _fixed(7)},
  (progress) => 40 * progress,
  ValueDelegate.transformRotation,
);

final _transformProperties = <_TransformProperty<Object>>[
  _position,
  _scale,
  _rotation,
  _TransformProperty<Offset>(
    'anchor point',
    {
      'a': _fixed([3, 4]),
    },
    (progress) => Offset(-40 * progress, 0),
    ValueDelegate.transformAnchorPoint,
  ),
  _TransformProperty<int>(
    'opacity',
    {'o': _fixed(90)},
    _opacityAt,
    ValueDelegate.transformOpacity,
  ),
  _TransformProperty<double>(
    'skew',
    {'sk': _fixed(7)},
    (progress) => 40 * progress,
    ValueDelegate.transformSkew,
  ),
  _TransformProperty<double>(
    'skew angle',
    {'sa': _fixed(7)},
    (progress) => 90 * progress,
    ValueDelegate.transformSkewAngle,
    others: {'sk': _fixed(30)},
  ),
];

final _repeaterProperties = <_TransformProperty<Object>>[
  _position,
  _scale,
  _rotation,
  _TransformProperty<Offset>(
    'anchor point',
    {
      'a': _fixed([3, 4]),
    },
    (progress) => Offset(40 * progress, 0),
    ValueDelegate.transformAnchorPoint,
    others: {'r': _fixed(20)},
  ),
  for (var (name, key, other, create) in [
    ('start opacity', 'so', 'eo', ValueDelegate.transformStartOpacity),
    ('end opacity', 'eo', 'so', ValueDelegate.transformEndOpacity),
  ])
    _TransformProperty<double>(
      name,
      {key: _fixed(90)},
      (progress) => 100 * progress,
      create,
      others: {
        'p': _fixed([10, 10]),
        other: _fixed(100),
      },
    ),
];

late Image _imageAsset;

void main() {
  setUpAll(() async {
    var recorder = PictureRecorder();
    Canvas(recorder).drawRect(
      const Rect.fromLTWH(0, 0, 60, 60),
      Paint()..color = const Color(0xff0000ff),
    );
    _imageAsset = await recorder.endRecording().toImage(60, 60);
  });

  group('A callback that follows the progress is drawn on each frame, for', () {
    for (var testCase in _cases) {
      test(testCase.name, () async {
        await _expectFollowed(
          testCase,
          LottieDrawable(
            testCase.composition(),
            delegates: testCase.callback(),
          ),
        );
      });

      test('${testCase.name} in a pre-composition', () async {
        await _expectFollowed(
          testCase,
          LottieDrawable(
            testCase.composition(inPreComposition: true),
            delegates: testCase.callback(inPreComposition: true),
          ),
        );
      });
    }
  });

  group('A widget repaints', () {
    testWidgets('each time its controller moves', (tester) async {
      var controller = AnimationController(
        vsync: tester,
        duration: const Duration(seconds: 2),
      );
      addTearDown(controller.dispose);
      await tester.pumpWidget(
        Lottie(
          composition: _fillColor.composition(),
          controller: controller,
          delegates: _fillColor.callback(),
        ),
      );

      var paints = await _countPaints(() async {
        for (var frame in _frames) {
          controller.value = frame / _frameCount;
          await tester.pump();
        }
      });
      expect(paints, _frames.length);
    });

    testWidgets('at the frame rate of the composition while it plays', (
      tester,
    ) async {
      await tester.pumpWidget(
        Lottie(
          composition: _fillColor.composition(),
          delegates: _fillColor.callback(),
          repeat: false,
        ),
      );

      var paints = await _countPaints(() async {
        for (var i = 0; i < 120; i++) {
          await tester.pump(const Duration(microseconds: 1000000 ~/ 60));
        }
      });
      expect(paints, _frameCount - 1);
    });

    testWidgets('once when the callback changes once', (tester) async {
      var delegates = LottieDelegates(
        values: [
          ValueDelegate.color(
            _paintPath,
            callback: (info) => info.overallProgress < 0.5 ? _red : _blue,
          ),
        ],
      );
      var composition = _fillColor.composition();
      await tester.pumpWidget(_widget(composition, 0, delegates));

      var paints = await _countPaints(() async {
        for (var frame in _frames) {
          await tester.pumpWidget(
            _widget(composition, frame / _frameCount, delegates),
          );
        }
      });
      expect(paints, 1);
      expect(await _shownColor(tester), _blue);
    });
  });

  group(
    'Nothing is repainted while the callback gives the same value, for',
    () {
      for (var testCase in _cases.where((testCase) => testCase != _path)) {
        test(testCase.name, () async {
          var drawable = LottieDrawable(
            testCase.composition(),
            delegates: testCase.constantCallback(),
          );
          expect(await _countRepaints(drawable), 0);
        });
      }
    },
  );

  test('A new path is drawn even when it looks the same', () async {
    var drawable = LottieDrawable(
      _path.composition(),
      delegates: _path.constantCallback(),
    );
    expect(await _countRepaints(drawable), _frames.length);
  });

  test('A path given again is not drawn again', () async {
    var path = _path.valueAt(0.5);
    var drawable = LottieDrawable(
      _path.composition(),
      delegates: LottieDelegates(
        values: [ValueDelegate.path(_shapePath, callback: (_) => path)],
      ),
    );
    expect(await _countRepaints(drawable), 0);
  });

  group('Nothing is repainted without a callback, for', () {
    for (var testCase in _cases) {
      test(testCase.name, () async {
        var composition = testCase.composition();
        expect(await _countRepaints(LottieDrawable(composition)), 0);
        expect(
          await _countRepaints(
            LottieDrawable(composition, delegates: testCase.value(0.5)),
          ),
          0,
        );
      });
    }

    for (var (name, layer, delegate) in [
      for (var (state, transform) in [
        ('fixed', _fixedTransform),
        ('missing', const <String, Object>{}),
      ])
        for (var (target, layer, path) in [
          ('layer', _shapeLayer(transform: transform), ['Layer']),
          ('group', _shapeLayer(groupTransform: transform), ['Layer', 'Group']),
        ])
          for (var (property, create) in [
            (
              'position',
              () => ValueDelegate.transformPosition(
                path,
                relative: const Offset(5, 5),
              ),
            ),
            (
              'scale',
              () => ValueDelegate.transformScale(
                path,
                relative: const Offset(0.5, 0.5),
              ),
            ),
            (
              'rotation',
              () => ValueDelegate.transformRotation(path, relative: 5),
            ),
            (
              'opacity',
              () => ValueDelegate.transformOpacity(path, relative: -5),
            ),
          ])
            ('the $state $property of a $target', layer, create),
      (
        'the size of a rectangle',
        _shapeLayer(),
        () => ValueDelegate.rectangleSize(
          _shapePath,
          relative: const Offset(5, 5),
        ),
      ),
      (
        'the opacity of a fill',
        _shapeLayer(),
        () => ValueDelegate.opacity(_paintPath, relative: -5),
      ),
    ]) {
      test('a relative delegate of $name', () async {
        var drawable = LottieDrawable(
          _composition([layer]),
          delegates: LottieDelegates(values: [delegate()]),
        );
        expect(await _countRepaints(drawable), 0);
      });
    }
  });

  for (var (name, cache) in const [
    ('RenderCache.drawingCommands', RenderCache.drawingCommands),
    ('RenderCache.raster', RenderCache.raster),
  ]) {
    testWidgets('A fixed value repaints at most once after the delegates '
        'change, with $name', (tester) async {
      var composition = _fillColor.composition();
      for (var delegates in [_fillColor.value(0.2), _fillColor.value(0.8)]) {
        await tester.pumpWidget(
          _widget(composition, 0, delegates, cache: cache),
        );
        var paints = [
          for (var frame in _frames)
            await _countPaints(
              () => tester.pumpWidget(
                _widget(
                  composition,
                  frame / _frameCount,
                  delegates,
                  cache: cache,
                ),
              ),
            ),
        ];
        expect(paints.first, lessThanOrEqualTo(1));
        expect(paints.skip(1), everyElement(0));
      }
    });
  }

  group('A value that was not read yet repaints at most once:', () {
    for (var (name, composition, before, after) in [
      (
        'a layer that is not shown yet',
        _composition([
          _shapeLayer(name: 'Other'),
          {..._shapeLayer(), 'ip': 55},
        ]),
        null,
        () => _fillColor.value(0.5),
      ),
      (
        'a drop shadow that is removed',
        _dropShadow.composition(),
        () => LottieDelegates(
          values: [
            ..._dropShadow.value(0.5).values!,
            ..._fillColor.value(0.5).values!,
          ],
        ),
        () => _fillColor.value(0.5),
      ),
      (
        'a transparent drop shadow',
        _dropShadow.composition(),
        null,
        () => LottieDelegates(
          values: [
            ValueDelegate.dropShadow(
              ['Layer'],
              value: const DropShadow(
                color: Color(0x00000000),
                direction: 90,
                distance: 5,
                radius: 3,
              ),
            ),
          ],
        ),
      ),
      (
        'a fixed time remapping',
        _composition(
          [
            {..._preComposition, 'tm': _fixed(1)},
          ],
          preComposition: [_shapeLayer()],
        ),
        null,
        () => LottieDelegates(
          values: [
            ValueDelegate.timeRemap(['Pre-composition'], value: 1.5),
          ],
        ),
      ),
    ]) {
      test(name, () async {
        var drawable = LottieDrawable(composition, delegates: before?.call())
          ..setProgress(0);
        await _render(drawable);
        drawable.delegates = after();
        await _render(drawable);

        expect((await _play(drawable, [1])).repaints, lessThanOrEqualTo(1));
        expect((await _play(drawable, _frames)).repaints, 0);
      });
    }
  });

  group('While it plays, delegates are added, replaced and removed for', () {
    for (var testCase in [_fillColor, _solidColor, _missingRotation]) {
      test(testCase.name, () async {
        var composition = testCase.composition();
        var original = await _render(LottieDrawable(composition));

        var drawable = LottieDrawable(composition)..setProgress(0.05);
        await _render(drawable);
        drawable.delegates = testCase.callback();
        await _expectFollowed(testCase, drawable);

        var first = testCase.valueAt(0.2);
        var second = testCase.valueAt(0.8);
        drawable
          ..delegates = testCase.delegates((_) => first)
          ..setProgress(0.4);
        var firstScreen = await _render(drawable);
        drawable.delegates = testCase.delegates(
          (info) => info.overallProgress < 0.5 ? second : first,
        );
        expect(await _render(drawable), isNot(firstScreen));
        expect(drawable.setProgress(0.6), isTrue);
        expect(await _render(drawable), firstScreen);

        drawable.delegates = null;
        var (:screens, :repaints) = await _play(drawable, _frames);
        expect(screens, everyElement(original));
        expect(repaints, lessThanOrEqualTo(1));
      });
    }
  });

  ContentGroup contentGroup(_TestLayer layer, AnimatableTransform? transform) =>
      ContentGroup.copy(
        layer.lottieDrawable,
        layer,
        'Group',
        [],
        transform,
        hidden: false,
      );
  for (var (name, create) in <(String, KeyPathElement Function(_TestLayer))>[
    ('layer', (layer) => layer),
    ('group', (layer) => contentGroup(layer, AnimatableTransform())),
    ('group without a transform', (layer) => contentGroup(layer, null)),
  ]) {
    test('Changing the callback of a $name does not pile up listeners', () {
      var layer = _TestLayer(LottieDrawable(_fillColor.composition()));
      var element = create(layer);
      layer.animations.clear();

      for (var i = 0; i < 6; i++) {
        element
          ..addValueCallback<double>(LottieProperty.transformRotation, null)
          ..addValueCallback(
            LottieProperty.transformRotation,
            LottieValueCallback<double>(1),
          );
      }

      var rotation = layer.animations
          .whereType<DoubleKeyframeAnimation>()
          .single;
      expect(rotation.listeners, hasLength(1));
    });
  }

  test('A callback replaced by the one of another delegate does not '
      'repaint', () async {
    var drawable = LottieDrawable(
      _solidColor.composition(),
      delegates: LottieDelegates(
        values: [
          ValueDelegate.color([
            '**',
          ], callback: (info) => _colorAt(info.overallProgress)),
          ValueDelegate.color(['Layer'], value: _red),
        ],
      ),
    );
    expect(await _countRepaints(drawable), 0);
  });

  for (var (name, cache) in const [
    ('without a cache', null),
    ('with RenderCache.drawingCommands', RenderCache.drawingCommands),
    ('with RenderCache.raster', RenderCache.raster),
  ]) {
    testWidgets('A callback added after a loop is drawn, $name', (
      tester,
    ) async {
      var composition = _fillColor.composition();
      for (var progress in [0.2, 0.4, 0.6, 0.8, 0.4]) {
        await tester.pumpWidget(
          _widget(composition, progress, null, cache: cache),
        );
      }

      var delegates = _fillColor.callback();
      for (var progress in [0.4, 0.6, 0.8, 0.2]) {
        await tester.pumpWidget(
          _widget(composition, progress, delegates, cache: cache),
        );
        expect(
          await _shownColor(tester),
          _colorAt(progress * _frameCount / composition.durationFrames),
          reason: 'at $progress',
        );
      }
    });

    testWidgets('A callback added to one of two widgets is drawn, $name', (
      tester,
    ) async {
      var composition = _fillColor.composition();
      Color callback(LottieFrameInfo<Color> info) =>
          info.overallProgress < 0.5 ? _red : _blue;
      LottieDelegates create() => LottieDelegates(
        values: [ValueDelegate.color(_paintPath, callback: callback)],
      );
      var delegates = create();
      var otherDelegates = create();
      Future<void> pump(double progress, LottieDelegates? delegates) =>
          tester.pumpWidget(
            Column(
              textDirection: TextDirection.ltr,
              children: [
                _widget(composition, progress, delegates, cache: cache),
                _widget(
                  composition,
                  progress,
                  otherDelegates,
                  cache: cache,
                  key: _otherBoundaryKey,
                ),
              ],
            ),
          );

      await pump(0.4, null);
      await pump(0.4, delegates);
      expect(await _shownColor(tester), _red);
      await pump(0.6, delegates);
      expect(await _shownColor(tester), _blue);
      expect(await _shownColor(tester, _otherBoundaryKey), _blue);
    });

    testWidgets('A callback replaced while its time is held is drawn, $name', (
      tester,
    ) async {
      var composition = _composition(
        [_preComposition],
        preComposition: [_shapeLayer()],
      );
      double hold(LottieFrameInfo<double> info) =>
          info.overallProgress < 0.5 ? 0.2 : 1.6;
      Color firstColor(LottieFrameInfo<Color> info) => _red;
      Color secondColor(LottieFrameInfo<Color> info) =>
          info.overallProgress < 0.5 ? _blue : _red;
      LottieDelegates create(Color Function(LottieFrameInfo<Color>) callback) =>
          LottieDelegates(
            values: [
              ValueDelegate.timeRemap(const [
                'Pre-composition',
              ], callback: hold),
              ValueDelegate.color(const [
                'Pre-composition',
                ..._paintPath,
              ], callback: callback),
            ],
          );
      var first = create(firstColor);
      var second = create(secondColor);
      var other = create(secondColor);
      Future<void> pump(double progress, LottieDelegates delegates) =>
          tester.pumpWidget(
            Column(
              textDirection: TextDirection.ltr,
              children: [
                _widget(
                  composition,
                  progress,
                  other,
                  cache: cache,
                  key: _otherBoundaryKey,
                ),
                _widget(composition, progress, delegates, cache: cache),
              ],
            ),
          );

      await pump(0.3, first);
      await pump(0.2, first);
      expect(await _shownColor(tester), _red);
      await pump(0.2, second);
      await pump(0.3, second);
      expect(await _shownColor(tester), _blue);
      await pump(0.7, second);
      expect(await _shownColor(tester), _red);
    });

    testWidgets('A layer that is hidden and shown again follows its callback, '
        '$name', (tester) async {
      var composition = _composition(
        [
          {
            ..._preComposition,
            'ef': [_effects.last],
          },
        ],
        preComposition: [
          {..._shapeLayer(), 'op': 30},
        ],
      );
      var delegates = LottieDelegates(
        values: [
          ValueDelegate.transformPosition(
            const ['Pre-composition', 'Layer'],
            callback: (info) =>
                (info.overallProgress * _frameCount).round() == 29
                ? const Offset(60, 0)
                : Offset.zero,
          ),
        ],
      );
      for (var frame in [20, 29, 30, 29, 28]) {
        await tester.pumpWidget(
          _widget(composition, frame / _frameCount, delegates, cache: cache),
        );
        expect(
          await _shownColor(tester) == _blue,
          frame == 20 || frame == 28,
          reason: 'frame $frame',
        );
      }
    });
  }

  testWidgets('RenderCache.raster shares the frames that look the same when '
      'the same value is given again on each build', (tester) async {
    const cache = RenderCacheRaster(maxMemory: 40000000);
    var composition = _fillColor.composition();
    for (var frame = 0; frame <= 20; frame++) {
      await tester.pumpWidget(
        _widget(
          composition,
          frame / _frameCount,
          _fillColor.value(0.5),
          cache: cache,
        ),
      );
    }
    expect(cache.store.imageCount, inInclusiveRange(1, 2));
  });

  for (var (name, paint) in [
    ('fill', _gradientFill),
    ('stroke', _gradientStroke),
  ]) {
    test('The callback of a gradient $name that is not shown yet receives the '
        'colors of the file', () {
      var composition = _composition([
        {..._shapeLayer(paint: paint), 'ip': 30},
      ]);
      for (var firstFrame in [6, 36]) {
        var received = <List<Color>>[];
        var drawable = LottieDrawable(composition)
          ..setProgress(firstFrame / _frameCount);
        drawable.delegates = LottieDelegates(
          values: [
            ValueDelegate.gradientColor(
              _paintPath,
              callback: (info) {
                received.add(info.startValue!);
                return [info.startValue!.first, _colorAt(info.overallProgress)];
              },
            ),
          ],
        );
        _draw(drawable);
        for (var frame = firstFrame + 1; frame < _frameCount; frame++) {
          if (drawable.setProgress(frame / _frameCount)) {
            _draw(drawable);
          }
        }
        expect(received, isNotEmpty);
        expect(received, everyElement([_red, _blue]));
      }
    });

    _Json moving({String? loop}) => _shapeLayer(
      shape: {
        ..._rectangle,
        's': _fixed([4, 4]),
      },
      paint: {
        ...paint,
        'g': {
          'p': 2,
          'k': {
            'a': 1,
            'k': [
              {
                't': 0,
                's': [0, 1, 0, 0, 1, 1, 0, 0],
                'o': {'x': 0, 'y': 0},
                'i': {'x': 1, 'y': 1},
              },
              {
                't': 12,
                's': [0, 0, 0, 1, 1, 0, 0, 1],
              },
            ],
            'x': ?loop,
          },
        },
      },
    );

    for (var (cacheName, cache) in const [
      ('without a cache', null),
      ('with RenderCache.drawingCommands', RenderCache.drawingCommands),
      ('with RenderCache.raster', RenderCache.raster),
    ]) {
      testWidgets('A second widget follows the callback of a gradient $name '
          'that moves then stops, $cacheName', (tester) async {
        var composition = _composition([moving()]);
        List<Color> colorsAt(LottieFrameInfo<List<Color>> info) =>
            info.overallProgress < 0.5
            ? List.of(info.startValue!)
            : [_red, _red];
        LottieDelegates create() => LottieDelegates(
          values: [ValueDelegate.gradientColor(_paintPath, callback: colorsAt)],
        );
        var delegates = [create(), create()];
        Future<void> pump(int first, int second) => tester.pumpWidget(
          Column(
            textDirection: TextDirection.ltr,
            children: [
              _widget(
                composition,
                first / _frameCount,
                delegates.first,
                cache: cache,
                key: _otherBoundaryKey,
              ),
              _widget(
                composition,
                second / _frameCount,
                delegates.last,
                cache: cache,
              ),
            ],
          ),
        );

        const frames = [0, 3, 6, 9, 12, 15, 20, 25, 35, 40, 50];
        for (var frame in frames) {
          await pump(frame, 0);
        }
        for (var frame in frames) {
          await pump(frames.last, frame);
          var expected = await tester.runAsync(
            () => _render(
              LottieDrawable(composition, delegates: create())
                ..setProgress(frame / _frameCount),
            ),
          );
          expect(
            await _shownColor(tester),
            _colorIn(expected!),
            reason: 'frame $frame',
          );
        }
      });
    }

    for (var (moment, layer, addedAt) in [
      ('while it is hidden', {...moving(), 'ip': 6}, 0),
      ('before the callback is added', moving(), 8),
      (
        'in a loop',
        moving(loop: "var \$bm_rt;\n\$bm_rt = loopOut('cycle');"),
        0,
      ),
    ]) {
      test('The callback of a gradient $name receives the colors that changed '
          '$moment', () async {
        var composition = _composition([layer]);
        var colors = <Color>{};
        var drawable = LottieDrawable(composition)..setProgress(0);
        for (var frame = 0; frame < 40; frame++) {
          if (frame == addedAt) {
            drawable.delegates = LottieDelegates(
              values: [
                ValueDelegate.gradientColor(
                  _paintPath,
                  callback: (info) {
                    colors.add(info.startValue!.first);
                    return List.of(info.startValue!);
                  },
                ),
              ],
            );
            _draw(drawable);
          }
          colors.clear();
          if (drawable.setProgress(frame / _frameCount)) {
            _draw(drawable);
          }
          if (colors.isNotEmpty) {
            var file = LottieDrawable(composition)
              ..setProgress(frame / _frameCount);
            expect(
              [for (var color in colors) color.toARGB32()],
              [_colorIn(await _render(file)).toARGB32()],
              reason: 'frame $frame',
            );
          }
        }
      });
    }

    for (var (others, layers) in [
      ('nothing else moves', const <_Json>[]),
      (
        'another layer moves',
        [
          {
            ..._shapeLayer(name: 'Other', transform: {'r': _turning}),
            'ind': 2,
          },
        ],
      ),
    ]) {
      test('The callback of a gradient $name can change startValue in place '
          'while $others', () async {
        var composition = _composition([_shapeLayer(paint: paint), ...layers]);
        LottieDrawable create(
          List<Color> Function(LottieFrameInfo<List<Color>>) callback,
        ) => LottieDrawable(
          composition,
          delegates: LottieDelegates(
            values: [
              ValueDelegate.gradientColor(_paintPath, callback: callback),
            ],
          ),
        );
        Color at(Color start, double progress) =>
            Color.lerp(start, const Color(0xff00ff00), progress)!;

        var frames = [for (var frame = 1; frame <= 20; frame++) frame];
        var (:screens, :repaints) = await _play(
          create((info) {
            var colors = info.startValue!;
            colors[0] = at(colors[0], info.overallProgress);
            return colors;
          })..setProgress(0),
          frames,
        );
        expect(repaints, frames.length);
        for (var (i, frame) in frames.indexed) {
          var expected = create(
            (info) => [
              at(info.startValue![0], info.overallProgress),
              info.startValue![1],
            ],
          )..setProgress(frame / _frameCount);
          expect(
            listEquals(screens[i], await _render(expected)),
            isTrue,
            reason: 'frame $frame',
          );
        }
      });
    }

    for (var (result, copy) in <(String, List<Color> Function(List<Color>))>[
      ('the same list', (colors) => colors),
      ('a copy', List.of),
    ]) {
      test('The callback of a gradient $name that always changes startValue '
          'the same way and returns $result is not repainted', () async {
        var drawable = LottieDrawable(
          _composition([_shapeLayer(paint: paint)]),
          delegates: LottieDelegates(
            values: [
              ValueDelegate.gradientColor(
                _paintPath,
                callback: (info) {
                  var colors = info.startValue!;
                  colors[0] = Color.lerp(colors[0], _blue, 0.1)!;
                  return copy(colors);
                },
              ),
            ],
          ),
        );
        expect(await _countRepaints(drawable), 0);
      });
    }
  }

  for (var (name, cache) in const [
    ('without a cache', null),
    ('with RenderCache.drawingCommands', RenderCache.drawingCommands),
    ('with RenderCache.raster', RenderCache.raster),
  ]) {
    testWidgets('The repaint after the delegates are removed is not recorded '
        'as a change of the composition, $name', (tester) async {
      var composition = _fillColor.composition();
      var delegates = _fillColor.value(0.5);
      Future<void> pump(int frame, LottieDelegates? delegates, int other) =>
          tester.pumpWidget(
            Column(
              textDirection: TextDirection.ltr,
              children: [
                _widget(
                  composition,
                  frame / _frameCount,
                  delegates,
                  cache: cache,
                ),
                _widget(
                  composition,
                  other / _frameCount,
                  null,
                  cache: cache,
                  key: _otherBoundaryKey,
                ),
              ],
            ),
          );

      await pump(5, delegates, 0);
      await pump(5, delegates, 6);
      await pump(5, null, 6);
      for (var loop = 0; loop < 2; loop++) {
        for (var frame = 6; frame < _frameCount; frame++) {
          await pump(frame, null, 6);
        }
        await pump(5, null, 6);
      }
      expect(FrameChanges.of(composition).nextChangeAfter(5), _frameCount);
    });

    for (var (moment, isReplaced) in [
      ('on a new frame', false),
      ('after the delegates are replaced', true),
    ]) {
      testWidgets('A frame is painted again when a callback threw in the paint '
          'before it, $moment, $name', (tester) async {
        // Its callback is not compared while the keyframes change.
        var composition = _composition([
          _shapeLayer(
            paint: {
              ..._fill,
              'c': {
                'a': 1,
                'k': [
                  {
                    't': 0,
                    's': [1, 0, 0, 1],
                    'o': {'x': 0, 'y': 0},
                    'i': {'x': 1, 'y': 1},
                  },
                  {
                    't': 30,
                    's': [0, 1, 0, 1],
                  },
                ],
              },
            },
          ),
        ]);
        var isThrowing = false;
        var throwing = LottieDelegates(
          values: [
            ValueDelegate.color(
              _paintPath,
              callback: (_) => isThrowing ? throw StateError('once') : _blue,
            ),
          ],
        );
        Future<void> pump(double progress, LottieDelegates? delegates) =>
            tester.pumpWidget(
              _widget(composition, progress, delegates, cache: cache),
            );

        if (isReplaced) {
          // The callback gives the same color: it is not a change.
          await pump(
            0.5,
            LottieDelegates(
              values: [ValueDelegate.color(_paintPath, value: _blue)],
            ),
          );
        } else {
          await pump(0.4, throwing);
        }
        isThrowing = true;
        await pump(0.5, throwing);
        expect(tester.takeException(), isStateError);

        isThrowing = false;
        await pump(0.7, throwing);
        expect(await _shownColor(tester), _blue);
      });
    }
  }

  group('With merge paths, a callback is drawn on each frame if it changes, '
      'for', () {
    for (var testCase in _mergedCases) {
      test(testCase.name, () async {
        for (var mode in _mergeModes) {
          var merged = testCase.merged(mode);
          await _expectFollowed(
            merged,
            LottieDrawable(
              merged.composition(),
              delegates: merged.callback(),
              enableMergePaths: true,
            ),
          );
          // A new path is always drawn again.
          if (testCase != _path) {
            var constant = LottieDrawable(
              merged.composition(),
              delegates: merged.constantCallback(),
              enableMergePaths: true,
            );
            expect(await _countRepaints(constant), 0, reason: 'mode $mode');
          }
        }
      });
    }
  });

  for (var (name, cache) in const [
    ('without a cache', null),
    ('with RenderCache.drawingCommands', RenderCache.drawingCommands),
    ('with RenderCache.raster', RenderCache.raster),
  ]) {
    testWidgets('The callbacks are followed after the merge paths are enabled '
        'or disabled, $name', (tester) async {
      for (var testCase in [
        ..._cases,
        for (var testCase in _mergedCases) testCase.merged(_subtract),
      ]) {
        for (var enabled in [true, false]) {
          var composition = testCase.composition();
          var delegates = testCase.callback();
          Future<void> pump(int frame, int other, {required bool isMerging}) =>
              tester.pumpWidget(
                Column(
                  textDirection: TextDirection.ltr,
                  children: [
                    _widget(
                      composition,
                      frame / _frameCount,
                      delegates,
                      cache: cache,
                      enableMergePaths: isMerging,
                    ),
                    _widget(
                      composition,
                      other / _frameCount,
                      delegates,
                      cache: cache,
                      enableMergePaths: enabled,
                      key: _otherBoundaryKey,
                    ),
                  ],
                ),
              );

          await tester.pumpWidget(const SizedBox());
          await pump(20, 20, isMerging: !enabled);
          var before = await _screen(tester, _otherBoundaryKey);
          await pump(20, 30, isMerging: !enabled);
          var after = await _screen(tester, _otherBoundaryKey);
          expect(listEquals(before, after), isFalse, reason: testCase.name);

          await pump(20, 30, isMerging: enabled);
          expect(
            listEquals(await _screen(tester), before),
            isTrue,
            reason: '${testCase.name}, enabled: $enabled',
          );
          await pump(30, 30, isMerging: enabled);
          expect(
            listEquals(await _screen(tester), after),
            isTrue,
            reason: '${testCase.name}, enabled: $enabled, on the next frame',
          );
        }
      }
    });

    testWidgets('Without a delegate, enabling the merge paths repaints once '
        'and is not recorded as a change, $name', (tester) async {
      var composition = _fillColor.composition();
      Future<void> pump(int frame, {required bool enabled}) =>
          tester.pumpWidget(
            _widget(
              composition,
              frame / _frameCount,
              null,
              cache: cache,
              enableMergePaths: enabled,
            ),
          );
      await pump(5, enabled: true);
      await pump(5, enabled: false);
      var paints = await _countPaints(() async {
        for (var frame = 5; frame < _frameCount; frame++) {
          await pump(frame, enabled: true);
        }
      });
      expect(paints, 1);
      expect(
        FrameChanges.of(composition, enableMergePaths: true).nextChangeAfter(5),
        _frameCount,
      );
    });

    testWidgets('A fixed value repaints at most once after the merge paths are '
        'enabled, $name', (tester) async {
      var composition = _fillColor.composition();
      var delegates = _fillColor.value(0.5);
      Future<int> pump(int frame, {required bool enabled}) => _countPaints(
        () => tester.pumpWidget(
          _widget(
            composition,
            frame / _frameCount,
            delegates,
            cache: cache,
            enableMergePaths: enabled,
          ),
        ),
      );
      await pump(5, enabled: true);
      await pump(5, enabled: false);
      expect(await pump(5, enabled: true), 1);
      expect(await pump(6, enabled: true), lessThanOrEqualTo(1));
      for (var frame in _frames) {
        expect(await pump(frame, enabled: true), 0, reason: 'frame $frame');
      }
    });
  }

  test('A drawable is painted again after a callback threw while the merge '
      'paths were enabled or disabled', () async {
    var composition = _composition(
      [
        _preComposition,
        {..._fillColor.merged(_subtract).layer, 'ind': 2},
      ],
      preComposition: [
        _shapeLayer(
          shape: {
            ..._rectangle,
            'p': _fixed([90, 90]),
            's': _fixed([10, 10]),
          },
        ),
      ],
    );
    for (var enabled in [true, false]) {
      for (var throwingCall = 1; ; throwingCall++) {
        var calls = 0;
        var isSwitching = false;
        LottieDrawable create({required bool enableMergePaths}) =>
            LottieDrawable(
              composition,
              delegates: LottieDelegates(
                values: [
                  ValueDelegate.timeRemap(
                    const ['Pre-composition'],
                    callback: (_) => isSwitching && ++calls == throwingCall
                        ? throw StateError('once')
                        : 0.5,
                  ),
                ],
              ),
              enableMergePaths: enableMergePaths,
            );
        var drawable = create(enableMergePaths: !enabled)..setProgress(0.5);
        _draw(drawable);

        isSwitching = true;
        var threw = false;
        try {
          drawable.enableMergePaths = enabled;
        } on StateError {
          threw = true;
        }
        isSwitching = false;
        if (!threw) {
          expect(throwingCall, greaterThan(1));
          break;
        }

        var reason = 'enabled: $enabled, call $throwingCall';
        expect(drawable.setProgress(0.7), isTrue, reason: reason);
        expect(
          listEquals(
            await _render(drawable),
            await _render(create(enableMergePaths: enabled)..setProgress(0.7)),
          ),
          isTrue,
          reason: reason,
        );
        expect(drawable.setProgress(0.8), isFalse, reason: reason);
      }
    }
  });

  testWidgets('A frame that looked like another one is not cached for it after '
      'a callback threw while the merge paths were enabled', (tester) async {
    await tester.pumpWidget(const Center(child: SizedBox.shrink()));
    var box = tester.renderObject<RenderBox>(find.byType(SizedBox));
    const cache = RenderCache.drawingCommands;
    var composition = _composition(
      [
        {
          ..._shapeLayer(),
          // Only the merge paths follow a trim path that starts to move.
          'shapes': [
            _rectangle,
            {'ty': 'tm', 's': _fixed(0), 'e': _turning, 'o': _fixed(0), 'm': 2},
            {'ty': 'mm', 'mm': _add},
            _fill,
          ],
        },
        {..._preComposition, 'ind': 2},
      ],
      preComposition: [
        {..._shapeLayer(), 'hd': true},
      ],
    );
    var isThrowing = false;
    LottieDrawable create({required bool enableMergePaths}) => LottieDrawable(
      composition,
      delegates: LottieDelegates(
        values: [
          ValueDelegate.timeRemap(const [
            'Pre-composition',
          ], callback: (_) => isThrowing ? throw StateError('once') : 0.5),
        ],
      ),
      enableMergePaths: enableMergePaths,
    );
    var drawable = create(enableMergePaths: false);
    Future<Uint8List> render() async {
      var recorder = PictureRecorder();
      drawable.draw(
        Canvas(recorder),
        const Rect.fromLTWH(0, 0, 100, 100),
        renderCache: RenderCacheContext(
          cache: cache.acquire(drawable),
          renderBox: box,
          devicePixelRatio: 1,
        ),
      );
      return (await tester.runAsync(
        () async => _pixels(await recorder.endRecording().toImage(100, 100)),
      ))!;
    }

    drawable.setProgress(0);
    await render();
    expect(drawable.setProgress(10 / _frameCount), isFalse);

    isThrowing = true;
    expect(() => drawable.enableMergePaths = true, throwsStateError);
    isThrowing = false;
    for (var frame in [20, 10, 0]) {
      expect(drawable.setProgress(frame / _frameCount), isTrue);
      var screen = await render();
      var expected = await tester.runAsync(
        () => _render(
          create(enableMergePaths: true)..setProgress(frame / _frameCount),
        ),
      );
      expect(listEquals(screen, expected), isTrue, reason: 'frame $frame');
    }
    cache.release(drawable);
  });

  for (var isReplaced in [false, true]) {
    test(
      'A drawable is painted again after a callback threw in draw '
      '${isReplaced ? 'once the delegates are replaced' : 'on a new frame'}',
      () {
        var composition = _composition([
          _shapeLayer(transform: {'r': _turning}),
        ]);
        var isThrowing = false;
        var delegates = LottieDelegates(
          values: [
            ValueDelegate.transformRotation(const [
              'Layer',
            ], callback: (_) => isThrowing ? throw StateError('once') : 10),
          ],
        );
        var drawable = LottieDrawable(
          composition,
          delegates: isReplaced
              ? LottieDelegates(
                  values: [
                    ValueDelegate.transformRotation(const ['Layer'], value: 10),
                  ],
                )
              : delegates,
        )..setProgress(0.4);
        _draw(drawable);

        drawable.setProgress(0.5);
        drawable.delegates = delegates;
        isThrowing = true;
        expect(() => _draw(drawable), throwsStateError);

        isThrowing = false;
        expect(drawable.setProgress(0.7), isTrue);
        _draw(drawable);
        expect(drawable.setProgress(0.8), isFalse);
      },
    );
  }

  for (var (name, position) in [
    ('missing', null),
    // At the origin, it would be the same as a missing one.
    ('fixed', _fixed([10, 10])),
  ]) {
    group('A layer oriented along its $name position', () {
      LottieComposition composition({int children = 0}) => _composition([
        _orientedLayer(position),
        for (var i = 0; i < children; i++)
          {..._shapeLayer(name: 'Child $i'), 'ind': i + 2, 'parent': 1},
      ]);
      LottieDelegates delegates(Offset Function(double progress) positionAt) =>
          LottieDelegates(
            values: [
              ValueDelegate.transformPosition(const [
                'Layer',
              ], callback: (info) => positionAt(info.overallProgress)),
            ],
          );

      for (var (rate, frameRate) in const [
        ('the frame rate of the composition', FrameRate.composition),
        ('60 fps', FrameRate(60)),
        ('FrameRate.max', FrameRate.max),
      ]) {
        test('keeps the right direction once it stops, at $rate', () async {
          var file = composition();
          LottieDrawable create() => LottieDrawable(
            file,
            frameRate: frameRate,
            delegates: delegates(_moveThenStop),
          );

          var drawable = create()..setProgress(0);
          var screen = await _render(drawable);
          for (var progress in [for (var i = 1; i <= 100; i++) i / 100, 0.0]) {
            if (drawable.setProgress(progress)) {
              screen = await _render(drawable);
            }
            expect(
              listEquals(
                screen,
                await _render(create()..setProgress(progress)),
              ),
              isTrue,
              reason: 'at $progress',
            );
          }
        });
      }

      for (var (kind, delegate) in [
        (
          'fixed value',
          () => ValueDelegate.transformPosition([
            'Layer',
          ], value: const Offset(30, 30)),
        ),
        (
          'relative value',
          () => ValueDelegate.transformPosition([
            'Layer',
          ], relative: const Offset(30, 30)),
        ),
      ]) {
        test('is not repainted with a $kind', () async {
          var drawable = LottieDrawable(
            composition(),
            delegates: LottieDelegates(values: [delegate()]),
          );
          expect(await _countRepaints(drawable), 0);
        });
      }

      for (var children in [0, 3]) {
        test('calls its callback 3 times to compare it, with $children '
            'children', () {
          var calls = 0;
          var drawable = LottieDrawable(
            composition(children: children),
            delegates: delegates((progress) {
              calls++;
              return _moveThenStop(progress);
            }),
          );
          _draw(drawable..setProgress(0));
          for (var frame in _frames) {
            calls = 0;
            var changed = drawable.setProgress(frame / _frameCount);
            expect(calls, 3, reason: 'frame $frame');
            if (changed) {
              _draw(drawable);
            }
            if (children == 0) {
              expect(calls, lessThanOrEqualTo(7), reason: 'frame $frame');
            }
          }
        });
      }

      for (var (name, timeRemap, delegate) in [
        ('the file', {'tm': _fixed(2)}, null),
        (
          'ValueDelegate.timeRemap',
          const <String, Object>{},
          ValueDelegate.timeRemap(const ['Pre-composition'], value: 2.0),
        ),
      ]) {
        test('is not repainted while $name holds its last frame', () async {
          var calls = 0;
          var drawable = LottieDrawable(
            _composition(
              [
                {..._preComposition, ...timeRemap},
              ],
              preComposition: [_orientedLayer(position)],
            ),
            delegates: LottieDelegates(
              values: [
                ?delegate,
                ValueDelegate.transformPosition(
                  const ['Pre-composition', 'Layer'],
                  callback: (info) {
                    calls++;
                    var progress = info.overallProgress;
                    return Offset(
                      20 + 40 * progress,
                      20 + 60 * progress * progress,
                    );
                  },
                ),
              ],
            ),
          );
          await _render(drawable..setProgress(0));

          calls = 0;
          var repaints = 0;
          for (var frame = 1; frame <= 40; frame++) {
            if (drawable.setProgress(frame / _frameCount)) {
              repaints++;
              await _render(drawable);
            }
          }
          expect(repaints, 0);
          expect(calls, 0);
        });
      }

      test('is still repainted after its callback threw once', () async {
        var calls = 0;
        int? throwsOn;
        var drawable = LottieDrawable(
          composition(),
          delegates: delegates((progress) {
            if (++calls == throwsOn) {
              throw StateError('once');
            }
            return Offset(80 * progress, 20);
          }),
        );
        _draw(drawable..setProgress(0));

        calls = 0;
        throwsOn = 2;
        expect(() => drawable.setProgress(0.1), throwsStateError);
        expect(
          (await _play(drawable, [10, 15, 20, 25, 30, 35, 40])).repaints,
          7,
        );
      });

      for (var (name, outFrame) in [
        ('while it is shown', _frameCount),
        ('after it is hidden', 50),
      ]) {
        test('gives its callback a progress of 0-1 $name', () {
          var drawable = LottieDrawable(
            _composition([
              {..._orientedLayer(position), 'op': outFrame},
            ]),
            delegates: delegates((progress) {
              var eased = Curves.easeIn.transform(progress);
              return progress < 0.5
                  ? Offset(80 * eased, 100 * progress)
                  : const Offset(60, 50);
            }),
          );
          _draw(drawable..setProgress(0));
          for (var frame in [for (var i = 1; i < _frameCount; i++) i, 0, 1]) {
            if (drawable.setProgress(frame / _frameCount)) {
              _draw(drawable);
            }
          }
        });
      }
    });
  }

  for (var (name, position) in [
    ('split', {'s': true, 'x': _fixed(5), 'y': _fixed(5)}),
    (
      'looped',
      {
        'a': 1,
        'k': [
          {
            't': 0,
            's': [0, 0],
            'o': {'x': 0, 'y': 0},
            'i': {'x': 1, 'y': 1},
          },
          {
            't': 10,
            's': [10, 0],
          },
        ],
        'x': "var \$bm_rt;\n\$bm_rt = loopOut('cycle');",
      },
    ),
  ]) {
    test('The callback of a $name position is only called to draw it', () {
      var calls = 0;
      var drawable = LottieDrawable(
        _composition([
          _shapeLayer(groupTransform: {'p': position}),
        ]),
        delegates: LottieDelegates(
          values: [
            ValueDelegate.transformPosition(
              ['Layer', 'Group'],
              callback: (info) {
                calls++;
                return Offset(40 * info.overallProgress, 0);
              },
            ),
          ],
        ),
      );
      _draw(drawable..setProgress(0));
      calls = 0;
      for (var frame in _frames) {
        expect(drawable.setProgress(frame / _frameCount), isTrue);
        _draw(drawable);
      }
      expect(calls, _frames.length);
    });
  }

  group('In a pre-composition', () {
    ({LottieDrawable drawable, List<double> received}) create(
      _Json preComposition,
    ) {
      var received = <double>[];
      const colors = [_red, _blue, Color(0xff00ff00)];
      return (
        received: received,
        drawable: LottieDrawable(
          _composition(
            [
              {..._preComposition, ...preComposition},
            ],
            preComposition: [
              {..._shapeLayer(), 'op': 2 * _frameCount},
            ],
          ),
          delegates: LottieDelegates(
            values: [
              ValueDelegate.colorFilter(
                const ['Pre-composition', ..._paintPath],
                callback: (info) {
                  var progress = info.overallProgress;
                  received.add(progress);
                  return ColorFilter.mode(
                    colors[(progress * 2.99).floor() % 3],
                    BlendMode.srcIn,
                  );
                },
              ),
              ValueDelegate.transformPosition(
                const ['Pre-composition', 'Layer'],
                callback: (info) {
                  var progress = info.overallProgress;
                  received.add(progress);
                  return Offset(40 * progress, 0);
                },
              ),
            ],
          ),
        ),
      );
    }

    test('that starts later, the callbacks are not called before it', () {
      var (:drawable, :received) = create({'st': 30, 'ip': 30});
      _draw(drawable..setProgress(0));
      for (var frame = 1; frame < _frameCount; frame++) {
        if (drawable.setProgress(frame / _frameCount)) {
          _draw(drawable);
        }
        if (frame < 30) {
          expect(received, isEmpty, reason: 'frame $frame');
        }
      }
      expect(received, isNotEmpty);
      expect(received, everyElement(inInclusiveRange(0, 1)));
    });

    test('shown after the end of the composition, the callbacks are not '
        'compared', () {
      var (:drawable, :received) = create({
        'st': -_frameCount,
        'op': 2 * _frameCount,
      });
      _draw(drawable..setProgress(0));
      expect(received, everyElement(greaterThan(1)));
      expect(received, isNotEmpty);

      received.clear();
      for (var frame in _frames) {
        drawable.setProgress(frame / _frameCount);
        expect(received, isEmpty, reason: 'frame $frame');
      }
    });

    const path = ['Pre-composition', 'Layer'];
    for (var (side, startFrame, backFrame, otherFrame) in [
      ('after 1', -40, 0, 25),
      ('before 0', 20, 20, 5),
    ]) {
      for (var (property, isOriented, delegate) in [
        (
          'color filter',
          false,
          (bool Function(double) isChanged) => ValueDelegate.colorFilter(
            const [...path, 'Group', 'Paint'],
            callback: (info) => ColorFilter.mode(
              isChanged(info.overallProgress) ? _red : _blue,
              BlendMode.srcIn,
            ),
          ),
        ),
        // The callback of a position receives 0 before 0.
        if (startFrame < 0)
          for (var isOriented in [false, true])
            (
              isOriented ? 'position of an oriented layer' : 'position',
              isOriented,
              (bool Function(double) isChanged) =>
                  ValueDelegate.transformPosition(
                    path,
                    callback: (info) => isChanged(info.overallProgress)
                        ? const Offset(60, 0)
                        : Offset.zero,
                  ),
            ),
      ]) {
        for (var (cacheName, cache) in const [
          ('without a cache', null),
          ('with RenderCache.drawingCommands', RenderCache.drawingCommands),
          ('with RenderCache.raster', RenderCache.raster),
        ]) {
          testWidgets('that goes $side, the callback of the $property is '
              'followed when it is back in 0-1, $cacheName', (tester) async {
            var composition = _composition(
              [
                {..._preComposition, 'st': startFrame},
                {
                  ..._shapeLayer(name: 'Other'),
                  'ind': 2,
                  'ip': otherFrame,
                  'op': otherFrame + 5,
                  'ks': {
                    'p': _fixed([80, 80]),
                  },
                },
              ],
              preComposition: [
                {
                  ..._shapeLayer(),
                  'op': 2 * _frameCount,
                  'ao': isOriented ? 1 : 0,
                },
              ],
            );
            var delegates = LottieDelegates(
              values: [
                delegate(
                  (progress) =>
                      progress < -0.1 ||
                      progress > 1.1 ||
                      (progress * _frameCount).round() ==
                          backFrame + 5 - startFrame,
                ),
              ],
            );
            for (var loop = 1; loop <= 4; loop++) {
              for (var frame in [0, 5, 10, 20, 25, 30, 45, 59]) {
                // Even loops come back at the frame where the value is changed.
                if (loop.isEven && frame == backFrame) continue;
                await tester.pumpWidget(
                  _widget(
                    composition,
                    frame / _frameCount,
                    delegates,
                    cache: cache,
                  ),
                );
                var childFrame = frame - startFrame;
                var isInRange = childFrame >= 0 && childFrame <= _frameCount;
                if (isInRange || frame == otherFrame + 5) {
                  expect(
                    await _shownColor(tester) == _blue,
                    isInRange && frame != backFrame + 5,
                    reason: 'frame $frame of the loop $loop',
                  );
                }
              }
            }
          });
        }
      }
    }

    for (var (name, startFrame, filterRepaints, positionRepaints) in [
      ('stays in 0-1', 0, 0, 0),
      ('goes after 1', -40, 2, 2),
      ('goes before 0', 20, 3, 0),
    ]) {
      for (var (kind, isOriented, delegate, repaints) in [
        ('no delegate', false, null, 0),
        (
          'a fixed color filter',
          false,
          ValueDelegate.colorFilter(const [
            ...path,
            'Group',
            'Paint',
          ], value: const ColorFilter.mode(_red, BlendMode.srcIn)),
          filterRepaints,
        ),
        (
          'a callback that always gives the same position',
          false,
          ValueDelegate.transformPosition(
            path,
            callback: (_) => const Offset(5, 5),
          ),
          positionRepaints,
        ),
        (
          'a relative position of an oriented layer',
          true,
          ValueDelegate.transformPosition(path, relative: const Offset(5, 5)),
          positionRepaints,
        ),
      ]) {
        test('that $name, $kind repaints $repaints times in 3 loops', () async {
          var drawable = LottieDrawable(
            _composition(
              [
                {..._preComposition, 'st': startFrame},
              ],
              preComposition: [
                {
                  ..._shapeLayer(),
                  'op': 2 * _frameCount,
                  'ao': isOriented ? 1 : 0,
                },
              ],
            ),
            delegates: LottieDelegates(values: [?delegate]),
          )..setProgress(0);
          var played = await _play(drawable, [
            for (var frame = 1; frame < 3 * _frameCount; frame++)
              frame % _frameCount,
          ]);
          expect(played.repaints, repaints);
        });
      }
    }
  });

  group('The callback is not called while it is not drawn, for', () {
    for (var (name, layers) in [
      (
        'a layer that is not shown yet',
        [
          {..._shapeLayer(), 'ip': 52},
        ],
      ),
      (
        'a hidden layer',
        [
          {..._shapeLayer(), 'hd': true},
        ],
      ),
      (
        'the matte of a layer that is not shown yet',
        [
          {..._shapeLayer(), 'td': 1},
          {..._shapeLayer(name: 'Matted'), 'ind': 2, 'tt': 1, 'ip': 52},
        ],
      ),
      (
        'the matte of an unsupported layer',
        [
          {..._shapeLayer(), 'td': 1},
          {'ty': 9, 'nm': 'Video', 'ind': 2, 'tt': 1, 'ip': 0, 'op': 60},
        ],
      ),
    ]) {
      test(name, () async {
        var calls = 0;
        var drawable = LottieDrawable(
          _composition([
            ...layers,
            {..._shapeLayer(name: 'Other'), 'ind': 3},
          ]),
          delegates: LottieDelegates(
            values: [
              ValueDelegate.color(
                const ['Layer', '**'],
                callback: (info) {
                  calls++;
                  return _colorAt(info.overallProgress);
                },
              ),
            ],
          ),
        );
        expect(await _countRepaints(drawable), 0);
        expect(calls, 0);
      });
    }
  });

  test('A callback that only supports the frames where its layer is shown does '
      'not throw', () async {
    const colors = [_red, _blue, Color(0xff00ff00)];
    Color colorAt(double progress) => colors[((progress - .5) * 5.9).floor()];
    var composition = _composition([
      {..._shapeLayer(), 'ip': 30},
      {..._shapeLayer(name: 'Other'), 'ind': 2},
    ]);
    var drawable = LottieDrawable(
      composition,
      delegates: LottieDelegates(
        values: [
          ValueDelegate.color(
            _paintPath,
            callback: (info) => colorAt(info.overallProgress),
          ),
        ],
      ),
    )..setProgress(0);

    var frames = [for (var i = 1; i < _frameCount; i++) i];
    var (:screens, repaints: _) = await _play(drawable, frames);
    for (var (i, frame) in frames.indexed) {
      if (frame < 30) continue;
      expect(
        _colorIn(screens[i]),
        colorAt(frame / composition.durationFrames),
        reason: 'frame $frame',
      );
    }
  });

  for (var (throwing, paint, delegates) in [
    (
      'color',
      _fill,
      (double Function(double) throwOnce) => [
        ValueDelegate.color(
          _paintPath,
          callback: (info) => info.overallProgress < 0.5 ? _red : _blue,
        ),
        ValueDelegate.color(const [
          'Pre-composition',
          ..._paintPath,
        ], callback: (info) => _colorAt(throwOnce(info.overallProgress))),
      ],
    ),
    (
      'time remapping',
      {
        ..._fill,
        'c': {
          'a': 1,
          'k': [
            {
              't': 0,
              's': [1, 0, 0, 1],
              'h': 1,
            },
            {
              't': 30,
              's': [0, 0, 1, 1],
            },
          ],
        },
      },
      (double Function(double) throwOnce) => [
        ValueDelegate.timeRemap(const [
          'Pre-composition',
        ], callback: (info) => throwOnce(info.overallProgress)),
      ],
    ),
  ]) {
    for (var isLast in [true, false]) {
      test('A change is still painted after a $throwing callback of a layer '
          '${isLast ? 'after' : 'before'} it threw once', () async {
        var layer = _shapeLayer(paint: paint);
        var preComposition = {..._preComposition, 'ind': 2};
        var drawable = LottieDrawable(
          _composition(
            isLast ? [layer, preComposition] : [preComposition, layer],
            preComposition: [
              _shapeLayer(
                shape: {
                  ..._rectangle,
                  'p': _fixed([90, 90]),
                  's': _fixed([10, 10]),
                },
              ),
            ],
          ),
          delegates: LottieDelegates(
            values: delegates((progress) {
              if (progress > 0.45 && progress < 0.55) {
                throw StateError('once');
              }
              return 0.5;
            }),
          ),
        )..setProgress(0.2);
        expect(_colorIn(await _render(drawable)), _red);

        expect(() => drawable.setProgress(0.5), throwsStateError);
        expect(drawable.setProgress(0.7), isTrue);
        expect(_colorIn(await _render(drawable)), _blue);
        expect(drawable.setProgress(0.8), isFalse);
      });
    }
  }

  group('A shown layer follows the callback of', () {
    const lateLayer = {'ip': 20};
    for (var (name, layers, delegate) in [
      (
        'the position of its hidden parent',
        [
          {..._shapeLayer(), ...lateLayer, 'parent': 2},
          {..._shapeLayer(name: 'Parent'), 'ind': 2, 'hd': true},
        ],
        () => ValueDelegate.transformPosition(const [
          'Parent',
        ], callback: (info) => Offset(60 * info.overallProgress, 0)),
      ),
      (
        'the position of the parent of its parent, that is over',
        [
          {..._shapeLayer(), ...lateLayer, 'parent': 2},
          {..._shapeLayer(name: 'Parent'), 'ind': 2, 'op': 1, 'parent': 3},
          {..._shapeLayer(name: 'Grandparent'), 'ind': 3, 'op': 1},
        ],
        () => ValueDelegate.transformPosition(const [
          'Grandparent',
        ], callback: (info) => Offset(60 * info.overallProgress, 0)),
      ),
      (
        'the size of its matte',
        [
          {..._shapeLayer(name: 'Matte'), 'td': 1},
          {..._shapeLayer(), ...lateLayer, 'ind': 2, 'tt': 1},
        ],
        () => ValueDelegate.rectangleSize(const [
          'Matte',
          'Group',
          'Shape',
        ], callback: (info) => Offset(40 * info.overallProgress, 30)),
      ),
      (
        'the color of a layer of its pre-composition',
        [
          {..._preComposition, ...lateLayer},
        ],
        () => ValueDelegate.color(const [
          'Pre-composition',
          ..._paintPath,
        ], callback: (info) => _colorAt(info.overallProgress)),
      ),
    ]) {
      test(name, () async {
        var composition = _composition(layers, preComposition: [_shapeLayer()]);
        LottieDrawable create() => LottieDrawable(
          composition,
          delegates: LottieDelegates(values: [delegate()]),
        );

        const frames = [25, 30, 35, 40, 10, 15, 32, 45, 10, 45];
        var drawable = create()..setProgress(0);
        var (:screens, repaints: _) = await _play(drawable, frames);
        for (var (i, frame) in frames.indexed) {
          var expected = create()..setProgress(frame / _frameCount);
          expect(
            listEquals(screens[i], await _render(expected)),
            isTrue,
            reason: 'frame $frame, at the index $i',
          );
        }
        expect(listEquals(screens[1], screens[2]), isFalse);
      });
    }
  });
}

/// A property that is fixed or missing in the file.
class _Case<T extends Object> {
  const _Case(this.name, this.layer, this.path, this.valueAt, this._delegate);

  final String name;
  final _Json layer;
  final List<String> path;
  final T Function(double progress) valueAt;
  final ValueDelegate<T> Function(
    List<String> keyPath, {
    T? value,
    T Function(LottieFrameInfo<T>)? callback,
  })
  _delegate;

  LottieComposition composition({bool inPreComposition = false}) =>
      inPreComposition
      ? _composition([_preComposition], preComposition: [layer])
      : _composition([layer]);

  LottieDelegates callback({bool inPreComposition = false}) => delegates(
    (info) => valueAt(info.overallProgress),
    inPreComposition: inPreComposition,
  );

  /// The shape or the group of [path] combined with another rectangle.
  _Case<T> merged(int mode) {
    var [_Json group, ...] = layer['shapes']! as List;
    var [shape, paint, ...transform] = group['it']! as List;
    var merge = [
      {
        ..._rectangle,
        'p': _fixed([52, 48]),
        's': _fixed([30, 30]),
      },
      {'ty': 'mm', 'nm': 'Merge', 'mm': mode},
      paint,
    ];
    return _Case(
      '$name, with the merge mode $mode',
      {
        ...layer,
        'shapes': path == _shapePath || path == _paintPath
            ? [
                {
                  ...group,
                  'it': [shape, ...merge, ...transform],
                },
              ]
            : [
                {
                  ...group,
                  'it': [shape, ...transform],
                },
                ...merge,
              ],
      },
      path,
      valueAt,
      _delegate,
    );
  }

  LottieDelegates constantCallback() => delegates((_) => valueAt(0.5));

  LottieDelegates delegates(
    Object Function(LottieFrameInfo info) callback, {
    bool inPreComposition = false,
  }) => _delegates(
    _delegate([
      if (inPreComposition) 'Pre-composition',
      ...path,
    ], callback: (info) => callback(info) as T),
  );

  LottieDelegates value(double progress, {bool inPreComposition = false}) =>
      _delegates(
        _delegate([
          if (inPreComposition) 'Pre-composition',
          ...path,
        ], value: valueAt(progress)),
      );

  LottieDelegates _delegates(ValueDelegate delegate) => LottieDelegates(
    values: [delegate],
    image: _imageDelegate,
    textStyle: _textStyleDelegate,
  );
}

Image? _imageDelegate(LottieComposition _, LottieImageAsset _) => _imageAsset;

TextStyle _textStyleDelegate(LottieFontStyle _) =>
    const TextStyle(fontFamily: 'Ahem');

_Case<ColorFilter> _colorFilter(String name, _Json layer, List<String> path) =>
    _Case(
      'the color filter of $name',
      layer,
      path,
      (progress) => ColorFilter.mode(_colorAt(progress), BlendMode.srcIn),
      ValueDelegate.colorFilter,
    );

class _TransformProperty<T extends Object> {
  const _TransformProperty(
    this.name,
    this.json,
    this._valueAt,
    this._delegate, {
    this.others = const {},
  });

  final String name;
  final _Json json;

  /// What the transform needs for the property to have an effect.
  final _Json others;

  final T Function(double progress) _valueAt;
  final ValueDelegate<T> Function(
    List<String> keyPath, {
    T? value,
    T Function(LottieFrameInfo<T>)? callback,
  })
  _delegate;

  _Case<T> toCase(String name, _Json layer, List<String> path) =>
      _Case(name, layer, path, _valueAt, _delegate);
}

class _TestLayer extends NullLayer {
  _TestLayer(LottieDrawable drawable)
    : super(drawable, drawable.compositionLayer.layerModel);

  final animations = <BaseKeyframeAnimation>[];

  @override
  void addAnimation(newAnimation) {
    if (newAnimation != null) {
      animations.add(newAnimation);
    }
    super.addAnimation(newAnimation);
  }
}

Color _colorAt(double progress) =>
    Color.fromARGB(255, (255 * progress).round(), 200, 0);

int _opacityAt(double progress) => (100 * progress).round();

Offset _offsetAt(double progress) =>
    Offset(20 + 50 * progress, 20 + 30 * progress);

DropShadow _shadowAt(double progress) => DropShadow(
  color: _colorAt(progress),
  direction: 90,
  distance: 40 * progress,
  radius: 3,
);

Offset _moveThenStop(double progress) => progress < 0.5
    ? Offset(20 + 80 * progress, 20 + 120 * progress * progress)
    : const Offset(60, 50);

Map<String, Object> _fixed(Object value) => {'a': 0, 'k': value};

final _fixedTransform = {
  'p': _fixed([3, 4]),
  's': _fixed([90, 90]),
  'r': _fixed(7),
  'o': _fixed(90),
};

final _fill = <String, Object>{
  'ty': 'fl',
  'c': _fixed([0, 0, 1, 1]),
  'o': _fixed(100),
};

/// Stops at the middle of the composition.
const _turning = <String, Object>{
  'a': 1,
  'k': [
    {
      't': 0,
      's': [0],
      'o': {'x': 0, 'y': 0},
      'i': {'x': 1, 'y': 1},
    },
    {
      't': 30,
      's': [90],
    },
  ],
};

final _strokeStyle = <String, Object>{'w': _fixed(8), 'lc': 1, 'lj': 1};

final _stroke = <String, Object>{
  'ty': 'st',
  'c': _fixed([0, 0, 1, 1]),
  'o': _fixed(100),
  ..._strokeStyle,
};

final _gradient = <String, Object>{
  'o': _fixed(100),
  'g': {
    'p': 2,
    'k': _fixed([0, 1, 0, 0, 1, 0, 0, 1]),
  },
  's': _fixed([20, 20]),
  'e': _fixed([60, 60]),
  't': 1,
};

final _gradientFill = <String, Object>{'ty': 'gf', ..._gradient};

final _gradientStroke = <String, Object>{
  'ty': 'gs',
  ..._gradient,
  ..._strokeStyle,
};

final _rectangle = <String, Object>{
  'ty': 'rc',
  'p': _fixed([40, 40]),
  's': _fixed([40, 30]),
  'r': _fixed(0),
};

final _star = <String, Object>{
  'ty': 'sr',
  'sy': 1,
  'p': _fixed([50, 50]),
  'pt': _fixed(5),
  'r': _fixed(0),
  'ir': _fixed(15),
  'is': _fixed(0),
  'or': _fixed(35),
  'os': _fixed(0),
};

final _effects = <Object>[
  {
    'ty': 29,
    'nm': 'Gaussian Blur',
    'en': 1,
    'ef': [
      {'ty': 0, 'nm': 'Blurriness', 'v': _fixed(10)},
    ],
  },
  {
    'ty': 25,
    'nm': 'Drop Shadow',
    'en': 1,
    'ef': [
      {
        'ty': 2,
        'nm': 'Shadow Color',
        'v': _fixed([0, 0, 0]),
      },
      {'ty': 0, 'nm': 'Opacity', 'v': _fixed(255)},
      {'ty': 1, 'nm': 'Direction', 'v': _fixed(90)},
      {'ty': 0, 'nm': 'Distance', 'v': _fixed(20)},
      {'ty': 0, 'nm': 'Softness', 'v': _fixed(2)},
    ],
  },
];

/// Without a [groupTransform], the group has no `tr`.
_Json _shapeLayer({
  String name = 'Layer',
  _Json? shape,
  _Json? repeater,
  _Json? paint,
  _Json transform = const {},
  _Json? groupTransform = const {},
}) => {
  'ty': 4,
  'nm': name,
  'ind': 1,
  'ip': 0,
  'op': _frameCount,
  'ks': transform,
  'shapes': [
    {
      'ty': 'gr',
      'nm': 'Group',
      'it': [
        {...shape ?? _rectangle, 'nm': 'Shape'},
        {...paint ?? _fill, 'nm': 'Paint'},
        if (groupTransform != null) {'ty': 'tr', ...groupTransform},
      ],
    },
    ?repeater,
  ],
};

_Json _repeaterLayer(_Json transform) => _shapeLayer(
  shape: {
    ..._rectangle,
    's': _fixed([10, 10]),
    'p': _fixed([20, 20]),
  },
  repeater: {
    'ty': 'rp',
    'nm': 'Repeater',
    'c': _fixed(4),
    'o': _fixed(0),
    'tr': transform,
  },
);

/// A bar that points where [position] goes.
_Json _orientedLayer(Object? position) => {
  ..._shapeLayer(
    shape: {
      ..._rectangle,
      's': _fixed([30, 6]),
      'p': _fixed([0, 0]),
    },
    transform: {'p': ?position},
  ),
  'ao': 1,
};

final _solid = <String, Object>{
  'ty': 1,
  'nm': 'Layer',
  'ind': 1,
  'ip': 0,
  'op': _frameCount,
  'ks': const <String, Object>{},
  'sw': 60,
  'sh': 60,
  'sc': '#0000ff',
};

final _image = <String, Object>{
  'ty': 2,
  'nm': 'Layer',
  'ind': 1,
  'ip': 0,
  'op': _frameCount,
  'ks': const <String, Object>{},
  'refId': 'image',
};

final _text = <String, Object>{
  'ty': 5,
  'nm': 'Layer',
  'ind': 1,
  'ip': 0,
  'op': _frameCount,
  'ks': {
    'p': _fixed([10, 60]),
  },
  't': {
    'd': {
      'k': [
        {
          't': 0,
          's': {
            's': 20,
            'f': 'Font',
            't': 'ab',
            'j': 0,
            'tr': 0,
            'lh': 20,
            'ls': 0,
            'fc': [0, 0, 1],
            'sc': [0, 1, 0],
            'sw': 2,
            'of': true,
          },
        },
      ],
    },
  },
};

const _preComposition = <String, Object>{
  'ty': 0,
  'nm': 'Pre-composition',
  'refId': 'composition',
  'ind': 1,
  'ip': 0,
  'op': _frameCount,
  'w': 100,
  'h': 100,
  'ks': <String, Object>{},
};

LottieComposition _composition(
  List<_Json> layers, {
  List<_Json> preComposition = const [],
}) => LottieComposition.parseJsonBytes(
  utf8.encode(
    jsonEncode({
      'v': '5.7.4',
      'fr': 30,
      'ip': 0,
      'op': _frameCount,
      'w': 100,
      'h': 100,
      'fonts': {
        'list': [
          {
            'fName': 'Font',
            'fFamily': 'Ahem',
            'fStyle': 'Regular',
            'ascent': 75,
          },
        ],
      },
      'assets': [
        {'id': 'image', 'w': 60, 'h': 60, 'u': '', 'p': 'image.png'},
        {'id': 'composition', 'layers': preComposition},
      ],
      'layers': layers,
    }),
  ),
);

/// Draws [drawable] again only when it asks for it, like when it is played.
Future<({int repaints, List<Uint8List> screens})> _play(
  LottieDrawable drawable,
  List<int> frames,
) async {
  var repaints = 0;
  var screens = [await _render(drawable)];
  for (var frame in frames) {
    var changed = drawable.setProgress(frame / _frameCount);
    if (changed) repaints++;
    screens.add(changed ? await _render(drawable) : screens.last);
  }
  return (repaints: repaints, screens: screens.sublist(1));
}

Future<int> _countRepaints(LottieDrawable drawable) async =>
    (await _play(drawable..setProgress(0), _frames)).repaints;

/// Each frame must be the one of a delegate with a fixed value.
Future<void> _expectFollowed(_Case testCase, LottieDrawable drawable) async {
  var (:repaints, :screens) = await _play(drawable..setProgress(0.05), _frames);
  expect(repaints, _frames.length);

  var inPreComposition =
      drawable.composition.layers.first.name == _preComposition['nm'];
  for (var (i, frame) in _frames.indexed) {
    var expected = LottieDrawable(
      drawable.composition,
      delegates: testCase.value(
        frame / drawable.composition.durationFrames,
        inPreComposition: inPreComposition,
      ),
      enableMergePaths: drawable.enableMergePaths,
    )..setProgress(frame / _frameCount);
    expect(
      listEquals(screens[i], await _render(expected)),
      isTrue,
      reason: 'frame $frame',
    );
    // Another shape can cover the change when they are merged.
    if (i > 0 && !drawable.enableMergePaths) {
      expect(
        listEquals(screens[i], screens[i - 1]),
        isFalse,
        reason: 'frame $frame',
      );
    }
  }
  expect(listEquals(screens.first, screens.last), isFalse);
}

final _boundaryKey = GlobalKey();
final _otherBoundaryKey = GlobalKey();

Widget _widget(
  LottieComposition composition,
  double progress,
  LottieDelegates? delegates, {
  RenderCache? cache,
  bool enableMergePaths = false,
  Key? key,
}) => Center(
  child: RepaintBoundary(
    key: key ?? _boundaryKey,
    child: RawLottie(
      composition: composition,
      progress: progress,
      delegates: delegates,
      options: LottieOptions(enableMergePaths: enableMergePaths),
      renderCache: cache,
      width: 100,
      height: 100,
    ),
  ),
);

Future<int> _countPaints(Future<void> Function() body) async {
  var paints = 0;
  debugOnProfilePaint = (renderObject) {
    if (renderObject is RenderLottie) paints++;
  };
  await body();
  debugOnProfilePaint = null;
  return paints;
}

Future<Color> _shownColor(WidgetTester tester, [GlobalKey? key]) async =>
    _colorIn(await _screen(tester, key));

Future<Uint8List> _screen(WidgetTester tester, [GlobalKey? key]) async {
  var boundary = tester.renderObject<RenderRepaintBoundary>(
    find.byKey(key ?? _boundaryKey),
  );
  return (await tester.runAsync(
    () async => _pixels(await boundary.toImage()),
  ))!;
}

/// The color in the middle of the rectangle of [_shapeLayer].
Color _colorIn(Uint8List pixels) {
  var [red, green, blue, alpha] = pixels
      .sublist((40 * 100 + 40) * 4)
      .sublist(0, 4);
  return Color.fromARGB(alpha, red, green, blue);
}

Picture _draw(LottieDrawable drawable) {
  var recorder = PictureRecorder();
  drawable.draw(Canvas(recorder), const Rect.fromLTWH(0, 0, 100, 100));
  return recorder.endRecording();
}

Future<Uint8List> _render(LottieDrawable drawable) async {
  var picture = _draw(drawable);
  var image = await picture.toImage(100, 100);
  picture.dispose();
  return _pixels(image);
}

Future<Uint8List> _pixels(Image image) async {
  var pixels = (await image.toByteData())!;
  image.dispose();
  return pixels.buffer.asUint8List();
}
