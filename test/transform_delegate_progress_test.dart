import 'dart:convert';
import 'dart:typed_data';
import 'dart:ui';

import 'package:flutter_test/flutter_test.dart';
import 'package:lottie/lottie.dart';
import 'package:lottie/src/animation/content/content_group.dart';
import 'package:lottie/src/lottie_property.dart';
import 'package:lottie/src/model/animatable/animatable_transform.dart';
import 'package:lottie/src/model/key_path_element.dart';
import 'package:lottie/src/model/layer/null_layer.dart';
import 'package:lottie/src/value/lottie_frame_info.dart';
import 'package:lottie/src/value/lottie_value_callback.dart';
import 'package:vector_math/vector_math_64.dart';

const _rotation = _Property<double>(
  'rotation',
  {
    'r': {'k': 7},
  },
  _rotationAt,
  ValueDelegate.transformRotation,
);

final _properties = <_Property<Object>>[
  _Property<Offset>(
    'anchor point',
    {
      'a': {
        'k': [3, 4],
      },
    },
    (progress) => Offset(-40 * progress, 0),
    ValueDelegate.transformAnchorPoint,
  ),
  _Property<Offset>(
    'position',
    {
      'p': {
        'k': [3, 4],
      },
    },
    (progress) => Offset(40 * progress, 0),
    ValueDelegate.transformPosition,
  ),
  _Property<Offset>(
    'scale',
    {
      's': {
        'k': [90, 90],
      },
    },
    (progress) => Offset(1 + progress, 1),
    ValueDelegate.transformScale,
  ),
  _rotation,
  _Property<int>(
    'opacity',
    {
      'o': {'k': 90},
    },
    (progress) => (100 * progress).round(),
    ValueDelegate.transformOpacity,
  ),
  _Property<double>(
    'skew',
    {
      'sk': {'k': 7},
    },
    (progress) => 40 * progress,
    ValueDelegate.transformSkew,
  ),
  _Property<double>(
    'skew angle',
    {
      'sa': {'k': 7},
    },
    (progress) => 90 * progress,
    ValueDelegate.transformSkewAngle,
    // The angle has no effect without a skew.
    transform: {
      'sk': {'k': 30},
    },
  ),
];

double _rotationAt(double progress) => 40 * progress;

const _targets = {
  'layer': ['Layer'],
  'group': ['Layer', 'Group'],
  'nested group': ['Layer', 'Group', 'Nested'],
};

void main() {
  for (var MapEntry(key: target, value: path) in _targets.entries) {
    group('A $target without the property, for a callback of its', () {
      for (var property in _properties) {
        test('${property.name}: the progress is the one of a file that has '
            'the property', () {
          var infos = <LottieFrameInfo>[];
          var writtenInfos = <LottieFrameInfo>[];
          var drawable = _drawable(_shapeLayer({target: property.transform}));
          var written = _drawable(
            _shapeLayer({
              target: {...property.transform, ...property.json},
            }),
          );

          for (var progress in [0.5, 0.75, 0.25]) {
            drawable.setProgress(progress);
            written.setProgress(progress);
            drawable.delegates ??= property.callback(path, infos.add);
            written.delegates ??= property.callback(path, writtenInfos.add);
            _draw(drawable);
            _draw(written);

            var info = infos.last;
            expect(info.overallProgress, drawable.progress);
            expect(_progresses(info), _progresses(writtenInfos.last));
          }
        });

        test('${property.name}: it is drawn with the value of the callback '
            'at the current progress', () async {
          var json = _shapeLayer({target: property.transform});
          var drawable = _drawable(json);
          for (var progress in [0.5, 0.75, 0.25]) {
            drawable.setProgress(progress);
            drawable.delegates ??= property.callback(path);
            var pixels = await _render(drawable);

            var expected = _drawable(json)..setProgress(progress);
            var withoutDelegate = await _render(expected);
            expected.delegates = property.value(path, expected.progress);
            expect(pixels, await _render(expected));
            expect(pixels, isNot(withoutDelegate));
          }
        });
      }
    });

    for (var (description, precomposition) in [
      ('that starts later', {'st': 20}),
      ('that starts earlier', {'st': -20}),
      ('with a time remapping', {'tm': _remapToHalf}),
    ]) {
      test('A $target in a pre-composition $description receives the progress '
          'of a file that has the property', () {
        for (var property in _properties) {
          var results = [
            for (var json in [const <String, Object>{}, property.json])
              _progressesAt(
                // On the last one, the pre-composition that starts earlier is
                // beyond its end.
                [0.5, 0.2, 0.9],
                _drawable(
                  {
                    'ty': 0,
                    'nm': 'Pre-composition',
                    'refId': 'composition',
                    'ind': 1,
                    'ip': 0,
                    'op': 60,
                    'w': 100,
                    'h': 100,
                    'ks': const <String, Object>{},
                    ...precomposition,
                  },
                  assets: [
                    {
                      'id': 'composition',
                      'layers': [
                        _shapeLayer({
                          target: {...property.transform, ...json},
                        }),
                      ],
                    },
                  ],
                ),
                property,
                ['Pre-composition', ...path],
              ),
          ];

          expect(results.first, results.last, reason: property.name);
          expect(results.first.toSet(), hasLength(3), reason: property.name);
        }
      });
    }

    for (var property in _properties) {
      test('A $target follows the delegates of its ${property.name} added, '
          'replaced and removed while it is paused', () async {
        var drawable = _drawable(_shapeLayer({target: property.transform}))
          ..setProgress(0.5);
        var withoutDelegate = await _render(drawable);

        for (var i = 0; i < 3; i++) {
          for (var j = 0; j < 2; j++) {
            var infos = <LottieFrameInfo>[];
            drawable.delegates = property.callback(path, infos.add);
            _draw(drawable);
            expect(infos.last.overallProgress, drawable.progress);
          }

          drawable.delegates = null;
          expect(await _render(drawable), withoutDelegate);
        }
      });
    }

    testWidgets('A $target is right on the first frame of a widget that does '
        'not play', (tester) async {
      var infos = <LottieFrameInfo>[];
      await tester.pumpWidget(
        RawLottie(
          composition: _composition(_shapeLayer(const {})),
          progress: 0.5,
          delegates: _rotation.callback(path, infos.add),
        ),
      );

      expect(infos.last.overallProgress, closeTo(0.5, 0.001));
    });
  }

  for (var (property, transform) in [
    (_rotation, _opacities),
    (
      _Property<double>(
        'start opacity',
        const {},
        (progress) => 100 * progress,
        ValueDelegate.transformStartOpacity,
      ),
      {'eo': _opacities['eo']!},
    ),
    (
      _Property<double>(
        'end opacity',
        const {},
        (progress) => 100 * progress,
        ValueDelegate.transformEndOpacity,
      ),
      {'so': _opacities['so']!},
    ),
  ]) {
    test('A repeater without the property receives the progress for a '
        'callback of its ${property.name}', () async {
      var infos = <LottieFrameInfo>[];
      var drawable = _drawable(_repeaterLayer(transform));
      for (var progress in [0.5, 0.75, 0.25]) {
        drawable.setProgress(progress);
        drawable.delegates ??= property.callback([
          'Layer',
          'Repeater',
        ], infos.add);
        _draw(drawable);

        expect(infos.last.overallProgress, drawable.progress);
      }

      drawable.delegates = null;
      expect(
        await _render(drawable),
        await _render(_drawable(_repeaterLayer(_opacities))),
      );
    });
  }

  // No public delegate gives them.
  for (var (name, property) in [
    ('X', LottieProperty.transformRotationX),
    ('Y', LottieProperty.transformRotationY),
  ]) {
    test('The callback of a rotation around $name receives the progress', () {
      var layer = _TestLayer(_drawable(_shapeLayer(const {})));
      var contentGroup = _contentGroup(layer);
      for (var (element, matrix) in <(KeyPathElement, Matrix4 Function())>[
        (layer, layer.transform.getMatrix),
        (contentGroup, contentGroup.getTransformationMatrix),
      ]) {
        var infos = <LottieFrameInfo>[];
        for (var progress in [0.5, 0.75, 0.25]) {
          layer.moveTo(progress);
          if (infos.isEmpty) {
            element.addValueCallback(property, _valueCallback(infos.add));
          }
          matrix();

          expect(infos.last.overallProgress, progress);
        }

        element.addValueCallback<double>(property, null);
        expect(matrix(), Matrix4.identity());
      }
    });
  }

  // Not the skew angle: it is not read in a group that has no skew.
  for (var property in _properties.where((p) => p.transform.isEmpty)) {
    test('A group without a transform receives the progress for a callback of '
        'its ${property.name}', () {
      const layer = {
        'ty': 4,
        'nm': 'Layer',
        'ind': 1,
        'ip': 0,
        'op': 60,
        'ks': <String, Object>{},
        'shapes': [
          {'ty': 'gr', 'nm': 'Group', 'it': _square},
        ],
      };
      const progresses = [0.5, 0.75, 0.25];
      expect(
        _progressesAt(progresses, _drawable(layer), property, const [
          'Layer',
          'Group',
        ]),
        // A composition ends 0.01 frame before its `op`.
        [for (var progress in progresses) closeTo(progress, 0.001)],
      );
    });
  }

  test('Changing the callback of a group does not pile up animations', () {
    var layer = _TestLayer(_drawable(_shapeLayer(const {})));
    var contentGroup = _contentGroup(layer);
    var addedBefore = layer.addedAnimations;

    for (var i = 0; i < 3; i++) {
      contentGroup
        ..addValueCallback(
          LottieProperty.transformRotation,
          _valueCallback((_) {}),
        )
        ..addValueCallback<double>(LottieProperty.transformRotation, null);
    }

    expect(layer.addedAnimations - addedBefore, 1);
    contentGroup.getTransformationMatrix();
  });
}

typedef _Json = Map<String, Object>;

/// A transform property that the callback of a delegate changes with the
/// progress.
class _Property<T extends Object> {
  const _Property(
    this.name,
    this.json,
    this._valueAt,
    this._delegate, {
    this.transform = const {},
  });

  final String name;

  /// The property with a fixed value, in a file that has it.
  final _Json json;

  /// What the rest of the transform needs for the property to have an effect.
  final _Json transform;

  final T Function(double progress) _valueAt;
  final ValueDelegate<T> Function(
    List<String> keyPath, {
    T? value,
    T Function(LottieFrameInfo<T>)? callback,
  })
  _delegate;

  LottieDelegates callback(
    List<String> path, [
    void Function(LottieFrameInfo info)? record,
  ]) => LottieDelegates(
    values: [
      _delegate(
        path,
        callback: (info) {
          record?.call(info);
          return _valueAt(info.overallProgress);
        },
      ),
    ],
  );

  LottieDelegates value(List<String> path, double progress) =>
      LottieDelegates(values: [_delegate(path, value: _valueAt(progress))]);
}

class _TestLayer extends NullLayer {
  _TestLayer(LottieDrawable drawable)
    : super(drawable, drawable.compositionLayer.layerModel);

  int addedAnimations = 0;

  @override
  void addAnimation(newAnimation) {
    addedAnimations++;
    super.addAnimation(newAnimation);
  }

  void moveTo(double progress) => setProgress(progress);
}

ContentGroup _contentGroup(_TestLayer layer) => ContentGroup.copy(
  layer.lottieDrawable,
  layer,
  'Group',
  [],
  AnimatableTransform(),
  hidden: false,
);

LottieValueCallback<double> _valueCallback(
  void Function(LottieFrameInfo info) record,
) => LottieValueCallback(null)
  ..callback = (info) {
    record(info);
    return 0;
  };

(double, double, double) _progresses(LottieFrameInfo info) => (
  info.overallProgress,
  info.linearKeyframeProgress,
  info.interpolatedKeyframeProgress,
);

/// What the callback of [property] receives at each of [progresses].
///
/// The delegate is only added once the drawable is at the first one.
List<double> _progressesAt(
  List<double> progresses,
  LottieDrawable drawable,
  _Property property,
  List<String> path,
) {
  var infos = <LottieFrameInfo>[];
  return [
    for (var progress in progresses)
      () {
        drawable.setProgress(progress);
        drawable.delegates ??= property.callback(path, infos.add);
        _draw(drawable);
        return infos.last.overallProgress;
      }(),
  ];
}

const _opacities = <String, Object>{
  'so': {'k': 100},
  'eo': {'k': 100},
};

const _remapToHalf = {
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

const _square = [
  {
    'ty': 'rc',
    'p': {
      'k': [30, 30],
    },
    's': {
      'k': [20, 20],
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

/// A square in a group of a group, with the [transforms] of the [_targets].
///
/// The layer lasts longer than the composition.
_Json _shapeLayer(Map<String, _Json> transforms) => {
  'ty': 4,
  'nm': 'Layer',
  'ind': 1,
  'ip': 0,
  'op': 120,
  'ks': transforms['layer'] ?? const <String, Object>{},
  'shapes': [
    {
      'ty': 'gr',
      'nm': 'Group',
      'it': [
        {
          'ty': 'gr',
          'nm': 'Nested',
          'it': [
            ..._square,
            {'ty': 'tr', ...?transforms['nested group']},
          ],
        },
        {'ty': 'tr', ...?transforms['group']},
      ],
    },
  ],
};

_Json _repeaterLayer(_Json transform) => {
  'ty': 4,
  'nm': 'Layer',
  'ind': 1,
  'ip': 0,
  'op': 60,
  'ks': const <String, Object>{},
  'shapes': [
    ..._square,
    {
      'ty': 'rp',
      'nm': 'Repeater',
      'c': {'k': 3},
      'o': {'k': 0},
      'm': 1,
      'tr': {
        'ty': 'tr',
        'p': {
          'k': [25, 25],
        },
        ...transform,
      },
    },
  ],
};

LottieComposition _composition(_Json layer, {List<Object> assets = const []}) =>
    LottieComposition.parseJsonBytes(
      utf8.encode(
        jsonEncode({
          'v': '5.7.4',
          'fr': 60,
          'ip': 0,
          'op': 60,
          'w': 100,
          'h': 100,
          'assets': assets,
          'layers': [layer],
        }),
      ),
    );

LottieDrawable _drawable(_Json layer, {List<Object> assets = const []}) =>
    LottieDrawable(_composition(layer, assets: assets));

void _draw(LottieDrawable drawable) {
  var recorder = PictureRecorder();
  drawable.draw(Canvas(recorder), const Rect.fromLTWH(0, 0, 100, 100));
  recorder.endRecording().dispose();
}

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
