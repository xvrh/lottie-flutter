import 'dart:convert';
import 'dart:typed_data';
import 'dart:ui' hide TextStyle;

import 'package:flutter/painting.dart' show TextStyle;
import 'package:flutter_test/flutter_test.dart';
import 'package:lottie/lottie.dart';
import 'package:lottie/src/animation/content/stroke_content.dart';
import 'package:lottie/src/lottie_property.dart';
import 'package:lottie/src/model/content/shape_group.dart';
import 'package:lottie/src/model/content/shape_stroke.dart';
import 'package:lottie/src/model/key_path_element.dart';
import 'package:lottie/src/model/layer/base_layer.dart';
import 'package:lottie/src/model/layer/image_layer.dart';
import 'package:lottie/src/model/layer/null_layer.dart';
import 'package:lottie/src/model/layer/solid_layer.dart';
import 'package:lottie/src/value/lottie_frame_info.dart';
import 'package:lottie/src/value/lottie_value_callback.dart';

typedef _Json = Map<String, Object>;

const _paintPath = ['Layer', 'Group', 'Paint'];

final _cases = <_Case<Object>>[
  for (var (name, paint) in [
    ('fill', _fill),
    ('stroke', _stroke),
    ('gradient fill', _gradientFill),
    ('gradient stroke', _gradientStroke),
  ])
    _colorFilter(name, _shapeLayer([_group(paint)]), _paintPath),
  _colorFilter(
    'fill of a nested group',
    _shapeLayer([
      {
        'ty': 'gr',
        'nm': 'Outer',
        'it': [
          _group(_fill),
          {'ty': 'tr'},
        ],
      },
    ]),
    ['Layer', 'Outer', 'Group', 'Paint'],
  ),
  _colorFilter(
    'fill after a repeater',
    _shapeLayer([
      _group(_fill, before: [_repeater]),
    ]),
    _paintPath,
  ),
  _colorFilter('solid layer', _solid, ['Layer']),
  _colorFilter('image layer', _image, ['Layer']),
  for (var (name, paint, before) in [
    ('gradient fill', _gradientFill, <_Json>[]),
    ('gradient stroke', _gradientStroke, <_Json>[]),
    ('gradient fill after a repeater', _gradientFill, [_repeater]),
  ])
    _Case<List<Color>>(
      'gradient color of a $name',
      _shapeLayer([_group(paint, before: before)]),
      _paintPath,
      (progress) => [_colorAt(progress), _colorAt(progress)],
      ValueDelegate.gradientColor,
    ),
  _Case<Color>(
    'color of a solid layer',
    _solid,
    ['Layer'],
    _colorAt,
    ValueDelegate.color,
  ),
  _Case<Color>(
    'color of a text',
    _text,
    ['Layer'],
    _colorAt,
    ValueDelegate.color,
    isRestored: false,
  ),
  _Case<Color>(
    'stroke color of a text',
    _text,
    ['Layer'],
    _colorAt,
    ValueDelegate.strokeColor,
    isRestored: false,
  ),
  _Case<double>(
    'stroke width of a text',
    _text,
    ['Layer'],
    (progress) => 8 * progress,
    ValueDelegate.strokeWidth,
    isRestored: false,
  ),
  _Case<double>(
    'tracking of a text',
    _text,
    ['Layer'],
    (progress) => 10 * progress,
    ValueDelegate.textTracking,
  ),
  _Case<double>(
    'size of a text',
    _text,
    ['Layer'],
    (progress) => 30 * progress,
    ValueDelegate.textSize,
    isRestored: false,
  ),
  _Case<double>(
    'blur of a layer',
    _shapeLayer([_group(_fill)]),
    ['Layer'],
    (progress) => 20 * progress,
    ValueDelegate.blurRadius,
  ),
  _Case<DropShadow>(
    'drop shadow of a layer',
    _shapeLayer([_group(_fill)]),
    ['Layer'],
    (progress) => DropShadow(
      color: _colorAt(progress),
      direction: 90,
      distance: 30 * progress,
      radius: 5,
    ),
    ValueDelegate.dropShadow,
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

  for (var testCase in _cases) {
    group('A callback for the ${testCase.name}', () {
      test('receives the current progress from the first frame', () {
        var infos = <LottieFrameInfo>[];
        var drawable = _drawable(testCase.layer)..setProgress(0.5);
        drawable.delegates = testCase.callback(infos.add);

        var received = <Set<_Progresses>>[];
        for (var progress in [0.5, 0.75, 0.25, 0.5]) {
          drawable.setProgress(progress);
          infos.clear();
          _draw(drawable);

          expect(infos.map((info) => info.overallProgress).toSet(), {
            drawable.progress,
          });
          received.add(infos.map(_progresses).toSet());
        }
        expect(received.first, received.last);
      });

      test('is drawn with its value from the first frame', () async {
        var drawable = _drawable(testCase.layer)..setProgress(0.5);
        drawable.delegates = testCase.callback();

        var frames = <Uint8List>[];
        for (var progress in [0.5, 0.75, 0.25, 0.5]) {
          drawable.setProgress(progress);
          frames.add(await _render(drawable));

          var expected = _drawable(testCase.layer)..setProgress(progress);
          expected.delegates = testCase.noDelegate;
          expect(frames.last, isNot(await _render(expected)));
          expected.delegates = testCase.value(expected.progress);
          expect(frames.last, await _render(expected));
        }
        expect(frames.first, frames.last);
      });

      for (var (description, precomposition, expected) in [
        ('that starts earlier', {'st': -15}, 0.75),
        ('that starts later', {'st': 15}, 0.25),
        ('with a time remapping', {'tm': _remapToHalf}, 0.25),
      ]) {
        test('receives the progress of a pre-composition $description', () {
          var infos = <LottieFrameInfo>[];
          var drawable = _drawable(
            {..._precomposition, ...precomposition},
            assets: [
              {
                'id': 'composition',
                'layers': [testCase.layer],
              },
            ],
          )..setProgress(0.5);
          drawable.delegates = testCase.callback(infos.add, [
            'Pre-composition',
          ]);

          _draw(drawable);
          var onFirstFrame = infos.map(_progresses).toSet();
          drawable.setProgress(0.4);
          _draw(drawable);
          infos.clear();
          drawable.setProgress(0.5);
          _draw(drawable);

          expect(onFirstFrame, infos.map(_progresses).toSet());
          expect(infos.last.overallProgress, closeTo(expected, 0.001));
        });
      }

      test('receives the progress each time the delegate is added or replaced '
          'while paused', () async {
        var drawable = _drawable(testCase.layer)..setProgress(0.2);
        drawable
          ..delegates = testCase.noDelegate
          ..setProgress(0.5);
        var withoutDelegate = await _render(drawable);

        for (var i = 0; i < 3; i++) {
          for (var j = 0; j < 2; j++) {
            var infos = <LottieFrameInfo>[];
            drawable.delegates = testCase.callback(infos.add);
            _draw(drawable);
            expect(infos.map((info) => info.overallProgress).toSet(), {
              drawable.progress,
            });
          }

          drawable.delegates = testCase.noDelegate;
          if (testCase.isRestored) {
            expect(await _render(drawable), withoutDelegate);
          }
        }
      });

      if (testCase.isRestored) {
        test('draws the original value when the delegate gives none', () async {
          var drawable = _drawable(testCase.layer)..setProgress(0.5);
          drawable.delegates = testCase.noDelegate;
          var withoutDelegate = await _render(drawable);

          drawable.delegates = testCase.callback();
          expect(await _render(drawable), isNot(withoutDelegate));
          drawable.delegates = testCase.nothing;
          expect(await _render(drawable), withoutDelegate);
        });
      }

      testWidgets('receives the progress of a widget that does not play', (
        tester,
      ) async {
        var infos = <LottieFrameInfo>[];
        await tester.pumpWidget(
          RawLottie(
            composition: _composition(testCase.layer),
            progress: 0.5,
            delegates: testCase.callback(infos.add),
          ),
        );

        expect(
          infos.map((info) => info.overallProgress),
          everyElement(closeTo(0.5, 0.001)),
        );
        expect(infos, isNotEmpty);
      });
    });
  }

  test('The callback for the color filter of a stroke is called once per '
      'frame', () {
    var calls = 0;
    var drawable = _drawable(_shapeLayer([_group(_stroke)]))
      ..delegates = _cases
          .firstWhere((c) => c.name == 'color filter of the stroke')
          .callback((_) => calls++);

    _draw(drawable);

    expect(calls, 1);
  });

  group('Changing the callback does not pile up animations', () {
    var drawable = _drawable(_solid);
    var layerModel = drawable.composition.layers.first;

    void expectNoPileUp(
      _CountsAnimations layer,
      KeyPathElement element,
      void Function(KeyPathElement element, {required bool isSet}) change,
    ) {
      var before = layer.animations;
      for (var i = 0; i < 3; i++) {
        change(element, isSet: true);
        change(element, isSet: true);
        expect(layer.animations, before + 1);
        change(element, isSet: false);
        expect(layer.animations, before);
      }
    }

    void changeColorFilter(KeyPathElement element, {required bool isSet}) {
      element.addValueCallback<ColorFilter>(
        LottieProperty.colorFilter,
        isSet ? LottieValueCallback(_colorFilterAt(1)) : null,
      );
    }

    test('for a solid', () {
      var layer = _CountingSolidLayer(drawable, layerModel);
      expectNoPileUp(layer, layer, changeColorFilter);
      expectNoPileUp(layer, layer, (element, {required isSet}) {
        element.addValueCallback<Color>(
          LottieProperty.color,
          isSet ? LottieValueCallback(_colorAt(1)) : null,
        );
      });
    });

    test('for an image', () {
      var layer = _CountingImageLayer(drawable, layerModel);
      expectNoPileUp(layer, layer, changeColorFilter);
    });

    test('for a stroke', () {
      var shapes = _composition(_shapeLayer([_group(_stroke)])).layers.first;
      var stroke = (shapes.shapes.first as ShapeGroup).items
          .whereType<ShapeStroke>()
          .first;
      var layer = _CountingNullLayer(drawable, layerModel);
      expectNoPileUp(
        layer,
        StrokeContent(drawable, layer, stroke),
        changeColorFilter,
      );
    });
  });
}

/// A property for which a delegate creates an animation.
class _Case<T extends Object> {
  const _Case(
    this.name,
    this.layer,
    this._path,
    this._valueAt,
    this._delegate, {
    this.isRestored = true,
  });

  final String name;
  final _Json layer;
  final List<String> _path;
  final T Function(double progress) _valueAt;
  final ValueDelegate<T> Function(
    List<String> keyPath, {
    T? value,
    T Function(LottieFrameInfo<T>)? callback,
  })
  _delegate;

  /// Whether the original value is drawn once the delegate is removed.
  final bool isRestored;

  LottieDelegates callback([
    void Function(LottieFrameInfo info)? record,
    List<String> parents = const [],
  ]) => _delegates([
    _delegate(
      [...parents, ..._path],
      callback: (info) {
        record?.call(info);
        return _valueAt(info.overallProgress);
      },
    ),
  ]);

  LottieDelegates value(double progress) =>
      _delegates([_delegate(_path, value: _valueAt(progress))]);

  /// A delegate that gives no value.
  LottieDelegates get nothing => _delegates([_delegate(_path)]);

  LottieDelegates get noDelegate => _delegates([]);

  LottieDelegates _delegates(List<ValueDelegate> values) => LottieDelegates(
    values: values,
    image: (_, _) => _imageAsset,
    textStyle: (_) => const TextStyle(fontFamily: 'Ahem'),
  );
}

_Case<ColorFilter> _colorFilter(String name, _Json layer, List<String> path) =>
    _Case(
      'color filter of the $name',
      layer,
      path,
      _colorFilterAt,
      ValueDelegate.colorFilter,
    );

Color _colorAt(double progress) =>
    Color.fromARGB(255, (255 * progress).round(), 200, 0);

ColorFilter _colorFilterAt(double progress) =>
    ColorFilter.mode(_colorAt(progress), BlendMode.srcIn);

typedef _Progresses = (double, double, double);

_Progresses _progresses(LottieFrameInfo info) => (
  info.overallProgress,
  info.linearKeyframeProgress,
  info.interpolatedKeyframeProgress,
);

mixin _CountsAnimations on BaseLayer {
  int animations = 0;

  @override
  void addAnimation(newAnimation) {
    animations++;
    super.addAnimation(newAnimation);
  }

  @override
  void removeAnimation(animation) {
    if (animation != null) {
      animations--;
    }
    super.removeAnimation(animation);
  }
}

class _CountingSolidLayer = SolidLayer with _CountsAnimations;
class _CountingImageLayer = ImageLayer with _CountsAnimations;
class _CountingNullLayer = NullLayer with _CountsAnimations;

const _fill = <String, Object>{
  'ty': 'fl',
  'nm': 'Paint',
  'c': {
    'k': [0, 0, 1, 1],
  },
  'o': {'k': 100},
};

const _strokeStyle = <String, Object>{
  'w': {'k': 8},
  'lc': 1,
  'lj': 1,
};

const _stroke = <String, Object>{
  'ty': 'st',
  ..._strokeStyle,
  'o': {'k': 100},
  'nm': 'Paint',
  'c': {
    'k': [0, 0, 1, 1],
  },
};

const _gradient = <String, Object>{
  'nm': 'Paint',
  'o': {'k': 100},
  'g': {
    'p': 2,
    'k': {
      'k': [0, 0, 0, 1, 1, 1, 0, 0],
    },
  },
  's': {
    'k': [25, 25],
  },
  'e': {
    'k': [75, 75],
  },
  't': 1,
};

const _gradientFill = <String, Object>{'ty': 'gf', ..._gradient};

const _gradientStroke = <String, Object>{
  'ty': 'gs',
  ..._gradient,
  ..._strokeStyle,
};

const _repeater = <String, Object>{
  'ty': 'rp',
  'nm': 'Repeater',
  'c': {'k': 2},
  'o': {'k': 0},
  'tr': {
    'p': {
      'k': [10, 0],
    },
    'so': {'k': 100},
    'eo': {'k': 100},
  },
};

_Json _group(_Json paint, {List<_Json> before = const []}) => {
  'ty': 'gr',
  'nm': 'Group',
  'it': [
    {
      'ty': 'rc',
      'p': {
        'k': [50, 50],
      },
      's': {
        'k': [50, 50],
      },
      'r': {'k': 0},
    },
    ...before,
    paint,
    {'ty': 'tr'},
  ],
};

const _layer = <String, Object>{'nm': 'Layer', 'ind': 1, 'ip': -60, 'op': 120};

_Json _shapeLayer(List<_Json> shapes) => {
  ..._layer,
  'ty': 4,
  'ks': const <String, Object>{},
  'shapes': shapes,
};

const _solid = <String, Object>{
  ..._layer,
  'ty': 1,
  'ks': <String, Object>{},
  'sw': 60,
  'sh': 60,
  'sc': '#0000ff',
};

const _image = <String, Object>{
  ..._layer,
  'ty': 2,
  'ks': <String, Object>{},
  'refId': 'image',
};

const _text = <String, Object>{
  ..._layer,
  'ty': 5,
  'ks': {
    'p': {
      'k': [10, 60],
    },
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

const _precomposition = <String, Object>{
  'ty': 0,
  'nm': 'Pre-composition',
  'refId': 'composition',
  'ind': 1,
  'ip': 0,
  'op': 60,
  'w': 100,
  'h': 100,
  'ks': <String, Object>{},
};

/// Plays the first half of a pre-composition during the whole animation.
const _remapToHalf = <String, Object>{
  'a': 1,
  'k': [
    {
      't': 0,
      's': [0],
      'i': {
        'x': [1],
        'y': [1],
      },
      'o': {
        'x': [0],
        'y': [0],
      },
    },
    {
      't': 60,
      's': [0.5],
    },
  ],
};

LottieComposition _composition(_Json layer, {List<_Json> assets = const []}) =>
    LottieComposition.parseJsonBytes(
      utf8.encode(
        jsonEncode({
          'v': '5.7.4',
          'fr': 60,
          'ip': 0,
          'op': 60,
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
            ...assets,
          ],
          'layers': [layer],
        }),
      ),
    );

LottieDrawable _drawable(_Json layer, {List<_Json> assets = const []}) =>
    LottieDrawable(_composition(layer, assets: assets));

Picture _draw(LottieDrawable drawable) {
  var recorder = PictureRecorder();
  drawable.draw(Canvas(recorder), const Rect.fromLTWH(0, 0, 100, 100));
  return recorder.endRecording();
}

Future<Uint8List> _render(LottieDrawable drawable) async {
  var image = await _draw(drawable).toImage(100, 100);
  var bytes = await image.toByteData();
  return bytes!.buffer.asUint8List();
}
