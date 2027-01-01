import 'dart:convert';
import 'dart:typed_data';
import 'dart:ui';

import 'package:archive/archive.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lottie/lottie.dart';
import 'package:lottie/src/parser/moshi/json_reader.dart';

typedef _Json = Map<String, Object?>;

/// The files that LottieFiles saves after changing the colors: lottie-web had
/// processed them, and some of their gradients end with nulls.
void main() {
  const green = [0, 1, 0, 1];
  const blue = [0, 0, 1, 1];

  var animations = <String, _Json>{
    'a path': _animation(
      layers: [
        _shapeLayer([_path(_static(_circle(30))), _fill(green)]),
      ],
    ),
    'an animated path': _animation(
      layers: [
        _shapeLayer([
          _path({
            'a': 1,
            'k': [
              _keyframe(0, _circle(10)),
              _keyframe(10, _circle(40)),
              _keyframe(20, _circle(20)),
            ],
          }),
          _fill(green),
        ]),
      ],
    ),
    'an animated path with end values': _animation(
      layers: [
        _shapeLayer([
          _path({
            'a': 1,
            'k': [
              _keyframe(0, _circle(10), end: _circle(40)),
              _keyframe(10, _circle(40), end: _circle(20)),
              {'t': 20},
            ],
          }),
          _fill(green),
        ]),
      ],
    ),
    'an open path': _animation(
      layers: [
        _shapeLayer([
          _path(_static({..._circle(30), 'c': false})),
          {
            'ty': 'st',
            'c': _static(green),
            'o': _static(100),
            'w': _static(5),
            'lc': 1,
            'lj': 1,
          },
        ]),
      ],
    ),
    'a mask': _animation(
      layers: [
        _shapeLayer([_square(80), _fill(green)], mask: _static(_circle(30))),
      ],
    ),
    'an animated mask': _animation(
      layers: [
        _shapeLayer(
          [_square(80), _fill(green)],
          mask: {
            'a': 1,
            'k': [_keyframe(0, _circle(10)), _keyframe(20, _circle(40))],
          },
        ),
      ],
    ),
    'a pre-composition used twice': _animation(
      layers: [
        _precompLayer(1, [-15, 0]),
        _precompLayer(2, [15, 0]),
      ],
      assets: [
        {
          'id': 'precomp',
          'layers': [
            _shapeLayer([_path(_static(_circle(20))), _fill(green)]),
          ],
        },
      ],
    ),
    'a glyph': _animation(
      layers: [_textLayer],
      extra: {
        'fonts': {
          'list': [
            {
              'fName': 'Test',
              'fFamily': 'Test',
              'fStyle': 'Regular',
              'ascent': 75,
            },
          ],
        },
        'chars': [
          {
            'ch': 'a',
            'size': 100,
            'style': 'Regular',
            'w': 100,
            'fFamily': 'Test',
            'data': {
              'shapes': [
                {
                  'ty': 'gr',
                  'it': [
                    _path(_static(_circle(30, center: const Offset(50, -50)))),
                  ],
                },
              ],
            },
          },
        ],
      },
    ),
    'a path and a color from a slot': _animation(
      layers: [
        _shapeLayer([_path(_static(_circle(30))), _fill(blue, slot: 'color')]),
      ],
      extra: {
        'slots': {
          'color': {'p': _static(green)},
        },
      },
    ),
    // lottie-web leaves the slots as they are.
    'a path from a slot': _animation(
      layers: [
        _shapeLayer([
          _path({..._static(_circle(10)), 'sid': 'path'}),
          _fill(green),
        ]),
      ],
      extra: {
        'slots': {
          'path': {'p': _static(_circle(30))},
        },
      },
    ),
  };

  for (var MapEntry(key: name, value: original) in animations.entries) {
    var processed = _processed(original);

    test('$name of a processed file, flagged at the end', () async {
      await _expectSameFrames(
        _parse({...processed, '__complete': true}),
        _parse(original),
      );
    });

    test('$name of a processed file, flagged at the start', () async {
      await _expectSameFrames(
        _parse({'__complete': true, ...processed}),
        _parse(original),
      );
    });
  }

  for (var flag in [false, null]) {
    test('__complete: $flag is not a processed file', () async {
      var original = animations['a path']!;
      await _expectSameFrames(
        _parse({...original, '__complete': flag}),
        _parse(original),
      );
    });
  }

  for (var name in ['animation.json', 'animations/a.json', 'a/a.json']) {
    test('a processed file in an archive, as $name', () async {
      var original = animations['a path']!;
      var json = jsonEncode({..._processed(original), '__complete': true});
      var archive = Archive()..addFile(ArchiveFile.string(name, json));

      await _expectSameFrames(
        await LottieComposition.fromBytes(ZipEncoder().encodeBytes(archive)),
        _parse(original),
      );
    });
  }

  group('a gradient', () {
    const colors = [0, 1, 0, 0, 1, 0, 0, 1];
    const opacities = [0, 0.9, 0.3, 0.6];
    const nulls = [null, null, null];

    for (var type in ['gf', 'gs']) {
      for (var animated in [false, true]) {
        var kind =
            '${animated ? 'an animated' : 'a static'} '
            '${type == 'gf' ? 'fill' : 'stroke'}';

        test('with nulls after its opacities, $kind', () async {
          LottieComposition build(List<num?> stops) => _parse(
            _gradient(
              [...colors, ...stops],
              type: type,
              next: animated ? [0, 0, 0, 1, 1, 0, 0, 1, ...stops] : null,
            ),
          );

          await _expectSameFrames(
            build([...opacities, ...nulls]),
            build(opacities),
          );
        });
      }
    }

    test('with nulls after its colors', () async {
      await _expectSameFrames(
        _parse(_gradient([...colors, ...nulls])),
        _parse(_gradient(colors)),
      );
    });

    test('with a position without its opacity', () async {
      await _expectSameFrames(
        _parse(_gradient([...colors, ...opacities, 1, null])),
        _parse(_gradient([...colors, ...opacities])),
      );
    });

    test('with nulls after its only color', () async {
      LottieComposition build(List<num?> end) => _parse(
        _gradient(
          [1, 1, 0, 0, ...end],
          next: [1, 0, 0, 1, ...end],
          colorCount: 1,
        ),
      );
      await _expectSameFrames(build([null, null]), build([]));
    });

    for (var (name, colorCount, stops, index)
        in <(String, int?, List<num?>, int)>[
          ('in its colors', 2, [0, 1, 0, null, 1, 0, 0, 1], 3),
          (
            'in its colors, of an unknown number',
            null,
            [0, 1, 0, null, 1, 0, 0, 1],
            3,
          ),
          (
            'instead of its last color',
            2,
            [0, 1, 0, 0, null, null, null, null],
            4,
          ),
          ('between its opacities', 2, [...colors, 0, null, 1, 0.5], 9),
        ]) {
      test('with nulls $name fails to load', () {
        expect(
          () => _parse(_gradient(stops, colorCount: colorCount)),
          throwsA(
            isA<JsonDataException>().having(
              (e) => '$e',
              'message',
              allOf(
                contains('Expected a double but was Token.nullToken'),
                contains('.g.k.k[$index]'),
              ),
            ),
          ),
        );
      });
    }
  });
}

/// A 100x100 composition of 20 frames.
_Json _animation({
  required List<_Json> layers,
  List<_Json> assets = const [],
  _Json extra = const {},
}) => {
  'v': '5.7.1',
  'fr': 10,
  'ip': 0,
  'op': 20,
  'w': 100,
  'h': 100,
  'assets': assets,
  'layers': layers,
  ...extra,
};

_Json _static(Object value) => {'a': 0, 'k': value};

_Json _keyframe(int frame, _Json start, {_Json? end}) => {
  't': frame,
  's': [start],
  if (end != null) 'e': [end],
  'i': {'x': 1, 'y': 1},
  'o': {'x': 0, 'y': 0},
};

_Json _path(_Json value) => {'ty': 'sh', 'ks': value};

_Json _circle(double radius, {Offset center = const Offset(50, 50)}) {
  var t = radius * 0.55;
  return {
    'c': true,
    'v': [
      [center.dx, center.dy - radius],
      [center.dx + radius, center.dy],
      [center.dx, center.dy + radius],
      [center.dx - radius, center.dy],
    ],
    'i': [
      [-t, 0],
      [0, -t],
      [t, 0],
      [0, t],
    ],
    'o': [
      [t, 0],
      [0, t],
      [-t, 0],
      [0, -t],
    ],
  };
}

_Json _square(double size) => {
  'ty': 'rc',
  'p': _static([50, 50]),
  's': _static([size, size]),
  'r': _static(0),
};

_Json _fill(List<num> color, {String? slot}) => {
  'ty': 'fl',
  'c': {..._static(color), 'sid': ?slot},
  'o': _static(100),
};

_Json _shapeLayer(List<_Json> shapes, {_Json? mask}) => {
  'ty': 4,
  'ind': 1,
  'ip': 0,
  'op': 20,
  'st': 0,
  'ks': <String, Object?>{},
  if (mask != null) 'hasMask': true,
  if (mask != null)
    'masksProperties': [
      {'inv': false, 'mode': 'a', 'pt': mask, 'o': _static(100)},
    ],
  'shapes': shapes,
};

_Json _precompLayer(int index, List<num> position) => {
  'ty': 0,
  'ind': index,
  'refId': 'precomp',
  'w': 100,
  'h': 100,
  'ip': 0,
  'op': 20,
  'st': 0,
  'ks': {'p': _static(position)},
};

const _Json _textLayer = {
  'ty': 5,
  'ind': 1,
  'ip': 0,
  'op': 20,
  'st': 0,
  'ks': {
    'p': {
      'a': 0,
      'k': [0, 100],
    },
  },
  't': {
    'd': {
      'k': [
        {
          't': 0,
          's': {
            's': 100,
            'f': 'Test',
            't': 'a',
            'j': 0,
            'tr': 0,
            'lh': 100,
            'ls': 0,
            'fc': [0, 1, 0],
          },
        },
      ],
    },
    'a': <Object?>[],
  },
};

_Json _gradient(
  List<num?> stops, {
  String type = 'gf',
  List<num?>? next,
  int? colorCount = 2,
}) => _animation(
  layers: [
    _shapeLayer([
      _square(60),
      {
        'ty': type,
        't': 1,
        'o': _static(100),
        'w': _static(10),
        'lc': 1,
        'lj': 1,
        's': _static([20, 50]),
        'e': _static([80, 50]),
        'g': {
          'p': ?colorCount,
          'k': next == null
              ? _static(stops)
              : {
                  'a': 1,
                  'k': [
                    {'t': 0, 's': stops},
                    {'t': 20, 's': next},
                  ],
                },
        },
      },
    ]),
  ],
);

/// What lottie-web changes in the [animation], but its `__complete` flag.
_Json _processed(_Json animation) {
  void process(Object? value) {
    if (value case {
      'v': List<Object?> vertices,
      'i': List<Object?> inTangents,
      'o': List<Object?> outTangents,
    }) {
      for (var (i, vertex) in vertices.cast<List<Object?>>().indexed) {
        for (var tangents in [inTangents, outTangents]) {
          var tangent = tangents[i]! as List<Object?>;
          for (var axis in [0, 1]) {
            tangent[axis] = (tangent[axis]! as num) + (vertex[axis]! as num);
          }
        }
      }
    } else if (value is List) {
      value.forEach(process);
    } else if (value is Map) {
      value.values.forEach(process);
    }
  }

  var processed = jsonDecode(jsonEncode(animation)) as _Json;
  for (var MapEntry(:key, :value) in processed.entries) {
    if (key != 'slots') process(value);
  }
  // Each layer gets the layers of its pre-composition.
  var assets = (processed['assets']! as List<Object?>).cast<_Json>();
  for (var layer in (processed['layers']! as List<Object?>).cast<_Json>()) {
    for (var asset in assets) {
      if (asset['id'] == layer['refId']) layer['layers'] = asset['layers'];
    }
    layer['completed'] = true;
  }
  return processed;
}

LottieComposition _parse(_Json animation) =>
    LottieComposition.parseJsonBytes(utf8.encode(jsonEncode(animation)));

Future<void> _expectSameFrames(
  LottieComposition actual,
  LottieComposition expected,
) async {
  for (var progress in [0.0, 0.3, 0.8]) {
    var actualPixels = await _render(actual, progress);
    var expectedPixels = await _render(expected, progress);
    expect(expectedPixels.any((channel) => channel != 0), isTrue);

    var different = 0;
    for (var i = 0; i < expectedPixels.length; i++) {
      if ((actualPixels[i] - expectedPixels[i]).abs() > 1) different++;
    }
    expect(different, 0, reason: 'channels at $progress');
  }
}

Future<Uint8List> _render(
  LottieComposition composition,
  double progress,
) async {
  var recorder = PictureRecorder();
  LottieDrawable(composition)
    ..setProgress(progress)
    ..draw(Canvas(recorder), const Rect.fromLTWH(0, 0, 100, 100));
  var picture = recorder.endRecording();
  var image = await picture.toImage(100, 100);
  var bytes = (await image.toByteData())!;
  image.dispose();
  picture.dispose();
  return bytes.buffer.asUint8List();
}
