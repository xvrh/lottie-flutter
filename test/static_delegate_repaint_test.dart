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
import 'package:lottie/src/lottie_property.dart';
import 'package:lottie/src/model/animatable/animatable_transform.dart';
import 'package:lottie/src/model/key_path_element.dart';
import 'package:lottie/src/model/layer/null_layer.dart';
import 'package:lottie/src/value/lottie_frame_info.dart';
import 'package:lottie/src/value/lottie_value_callback.dart';

typedef _Json = Map<String, Object>;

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
        }
      });
    }
  });

  for (var (name, position) in [
    ('missing', null),
    // At the origin, it would be the same as a missing one.
    ('fixed', _fixed([10, 10])),
  ]) {
    group('A layer oriented along its $name position', () {
      LottieComposition composition() =>
          _composition([_orientedLayer(position)]);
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
    });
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

Widget _widget(
  LottieComposition composition,
  double progress,
  LottieDelegates? delegates, {
  RenderCache? cache,
}) => Center(
  child: RepaintBoundary(
    key: _boundaryKey,
    child: RawLottie(
      composition: composition,
      progress: progress,
      delegates: delegates,
      renderCache: cache,
      width: 100,
      height: 100,
    ),
  ),
);

Future<Color> _shownColor(WidgetTester tester) async {
  var boundary = tester.renderObject<RenderRepaintBoundary>(
    find.byKey(_boundaryKey),
  );
  var pixels = await tester.runAsync(
    () async => _pixels(await boundary.toImage()),
  );
  return _colorIn(pixels!);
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
