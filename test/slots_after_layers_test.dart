import 'dart:collection';
import 'dart:convert';
import 'dart:ui';

import 'package:archive/archive.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lottie/lottie.dart';

typedef _Json = Map<String, Object?>;

const _slot = {'sid': 'x'};
const _red = [1, 0, 0, 1];
const _blue = [0, 0, 1, 1];

/// The properties that can only have the id of a slot (`sid`), without a value
/// (`k`) of their own, when the slots come after the layers.
void main() {
  for (var MapEntry(key: name, value: (value, animation)) in {
    'the color of a fill': (
      _static(_blue),
      (Object p) => _shapes([_rectangle(), _fill(color: p)]),
    ),
    'the animated color of a fill': (
      _animated(_blue, _red),
      (Object p) => _shapes([_rectangle(), _fill(color: p)]),
    ),
    'the opacity of a fill': (
      _static(40),
      (Object p) => _shapes([_rectangle(), _fill(opacity: p)]),
    ),
    'the width of a stroke': (
      _static(12),
      (Object p) => _shapes([_rectangle(), _stroke(width: p)]),
    ),
    'the dashes of a stroke': (
      _static(12),
      (Object p) => _shapes([
        _rectangle(),
        {
          ..._stroke(),
          'd': [
            {'n': 'd', 'v': p},
            {'n': 'g', 'v': _static(5)},
          ],
        },
      ]),
    ),
    'the colors of a gradient': (
      _static([0, 0, 0, 1, 1, 0, 1, 0]),
      (Object p) => _shapes([
        _rectangle(),
        {
          'ty': 'gf',
          'o': _static(100),
          'r': 1,
          'g': {'p': 2, 'k': p},
          's': _static([20, 50]),
          'e': _static([80, 50]),
          't': 1,
        },
      ]),
    ),
    'the position of a rectangle': (
      _static([35, 40]),
      (Object p) => _shapes([_rectangle(position: p), _fill()]),
    ),
    'the x of a rectangle': (
      _static(35),
      (Object p) => _shapes([
        _rectangle(position: {'s': true, 'x': p, 'y': _static(50)}),
        _fill(),
      ]),
    ),
    'the size of a rectangle': (
      _static([30, 70]),
      (Object p) => _shapes([_rectangle(size: p), _fill()]),
    ),
    'the position of an ellipse': (
      _static([35, 40]),
      (Object p) => _shapes([
        {
          'ty': 'el',
          'p': p,
          's': _static([40, 40]),
        },
        _fill(),
      ]),
    ),
    'the position of a star': (
      _static([35, 40]),
      (Object p) => _shapes([_star(position: p), _fill()]),
    ),
    'the points of a star': (
      _static(7),
      (Object p) => _shapes([_star(points: p), _fill()]),
    ),
    'a path': (
      _static(_square(20, 70)),
      (Object p) => _shapes([
        {'ty': 'sh', 'ks': p},
        _fill(),
      ]),
    ),
    'the end of a trim path': (
      _static(60),
      (Object p) => _shapes([
        _rectangle(),
        {'ty': 'tm', 's': _static(0), 'e': p, 'o': _static(0), 'm': 1},
        _stroke(),
      ]),
    ),
    'a mask': (
      _static(_square(30, 60)),
      (Object p) => _shapes(
        [_rectangle(), _fill()],
        layer: {
          'hasMask': true,
          'masksProperties': [
            {'inv': false, 'mode': 'a', 'pt': p, 'o': _static(100)},
          ],
        },
      ),
    ),
    'the radius of a blur': (
      _static(20),
      (Object p) => _shapes(
        [_rectangle(), _fill()],
        layer: {
          'ef': [
            {
              'ty': 29,
              'nm': 'Blur',
              'ef': [
                {'ty': 0, 'nm': 'Blurriness', 'v': p},
              ],
            },
          ],
        },
      ),
    ),
    'a text': (
      {
        'k': [_text(_blue)],
      },
      (Object p) => _texts(document: p),
    ),
    'the color of a text animator': (
      _static(_blue),
      (Object p) => _texts(
        animators: [
          {
            's': {'s': _static(0), 'e': _static(1), 'r': 2},
            'a': {'fc': p},
          },
        ],
      ),
    ),
    'the time remapping of a pre-composition': (
      _static(1),
      (Object p) => {
        ..._animation([
          {..._layer(0), 'refId': 'c', 'w': 100, 'h': 100, 'tm': p},
        ]),
        'assets': [
          {
            'id': 'c',
            'layers': [
              {
                ..._layer(4),
                'op': 20,
                'shapes': [_rectangle(), _fill()],
              },
              {
                ..._layer(4),
                'ip': 20,
                'shapes': [_rectangle(), _fill(color: _static(_blue))],
              },
            ],
          },
        ],
      },
    ),
    'the position of a layer': (
      _static([10, 15, 0]),
      (Object p) => _shapes([_rectangle(), _fill()], transform: {'p': p}),
    ),
    'the rotation of a group': (
      _static(20),
      (Object p) => _shapes([
        {
          'ty': 'gr',
          'it': [
            _rectangle(),
            _fill(),
            {'ty': 'tr', 'r': p},
          ],
        },
      ]),
    ),
  }.entries) {
    test('$name takes the value of its slot', () async {
      var slots = {
        'x': {'p': value},
      };
      for (var progress in [0.0, 0.5]) {
        var expected = await _render(_load(animation(value)), progress);

        expect(expected.any((byte) => byte != 0), isTrue);
        expect(
          await _render(_load({'slots': slots, ...animation(_slot)}), progress),
          expected,
          reason: 'slots first',
        );
        expect(
          await _render(_load({...animation(_slot), 'slots': slots}), progress),
          expected,
          reason: 'slots last',
        );
      }
    });
  }

  group('Slots after the layers', () {
    var animation = _shapes([_rectangle(), _fill(color: _slot)]);
    var slots = {
      'x': {'p': _static(_blue)},
    };
    var bytes = utf8.encode(jsonEncode({...animation, 'slots': slots}));
    Uint8List archive() => ZipEncoder().encodeBytes(
      Archive()..addFile(ArchiveFile.bytes('a/animation.json', bytes)),
    );

    for (var MapEntry(key: name, value: load) in {
      'a byte order mark': () =>
          LottieComposition.fromBytes([0xEF, 0xBB, 0xBF, ...bytes]),
      'an archive': () => LottieComposition.fromBytes(archive()),
      'a gzip': () => LottieComposition.fromBytes(
        GZipEncoder().encodeBytes(bytes),
        decoder: LottieComposition.decodeGZip,
      ),
      'another isolate': () => compute(LottieComposition.parseJsonBytes, bytes),
    }.entries) {
      test('load with $name', () async {
        expect(
          await _render(await load()),
          await _render(_load({'slots': slots, ...animation})),
        );
      });
    }

    test('load before "__complete"', () async {
      var path = {
        ..._square(20, 70),
        'i': [
          [20, 20],
          [60, 10],
          [70, 70],
          [20, 70],
        ],
      };
      var animation = _shapes([
        {'ty': 'sh', 'ks': _static(path)},
        _fill(color: _slot),
      ]);
      var expected = await _render(
        _load({'__complete': true, 'slots': slots, ...animation}),
      );

      expect(
        await _render(
          _load({...animation, 'slots': slots, '__complete': true}),
        ),
        expected,
      );
      expect(
        await _render(_load({'slots': slots, ...animation})),
        isNot(expected),
      );
    });
  });

  group('The error of an invalid animation', () {
    const color = r'$.layers[0].shapes[1].c';
    String noValue(String path) =>
        'Expected a property with a value (k) at path $path';
    var valid = {
      'x': {'p': _static(_blue)},
    };

    for (var MapEntry(key: name, value: (fill, slots, message)) in {
      'without the slot': (
        _fill(color: _slot),
        {
          'y': {'p': _static(_blue)},
        },
        noValue(color),
      ),
      'with empty slots': (
        _fill(color: _slot),
        <String, Object>{},
        noValue(color),
      ),
      'with a null slot': (_fill(color: _slot), {'x': null}, noValue(color)),
      'with a slot without property': (
        _fill(color: _slot),
        {'x': <String, Object>{}},
        noValue(color),
      ),
      'with a slot without value': (
        _fill(color: _slot),
        {
          'x': {
            'p': {'a': 0},
          },
        },
        noValue(color),
      ),
      'with a slot that has the id of a slot': (
        _fill(color: _slot),
        {
          'x': {'p': _slot},
        },
        noValue(color),
      ),
      'with an invalid slot': (
        _fill(color: _slot),
        {
          'x': {'p': _static('abc')},
        },
        r'Expected a double but was abc at path $.k',
      ),
      'without the slot of another property': (
        _fill(color: _slot, opacity: {'sid': 'y'}),
        valid,
        noValue(r'$.layers[0].shapes[1].o'),
      ),
      'with an invalid value after the slot': (
        _fill(color: _slot, opacity: _static('abc')),
        valid,
        'Exception: Unknown value for token of type Token.string',
      ),
    }.entries) {
      test('$name does not depend on the order', () {
        var animation = _shapes([_rectangle(), fill]);

        expect(_error({'slots': slots, ...animation}), message);
        expect(_error({...animation, 'slots': slots}), message);
      });
    }

    for (var (name, slots) in [
      ('no', ''),
      ('null', ',"slots":null'),
      ('not an object as', ',"slots":5'),
      ('unreadable', ',"slots":{"x":{"p":{"k":[0,0,1,1]}'),
    ]) {
      test('with $name slots is the one of the property', () {
        var json = jsonEncode(_shapes([_rectangle(), _fill(color: _slot)]));
        var bytes = utf8.encode('${json.substring(0, json.length - 1)}$slots}');

        expect(
          () => LottieComposition.parseJsonBytes(bytes),
          throwsA(
            isA<Exception>().having((e) => '$e', 'message', noValue(color)),
          ),
        );
      });
    }
  });

  group('An invalid animation is read', () {
    /// The number of times each byte of an animation with [color] is read until
    /// it fails: its frame rate, after its layers, is invalid.
    double reads(Object color, {bool hasSlots = true}) {
      var json = _shapes([
        _rectangle(),
        _fill(color: color),
        for (var i = 0; i < 200; i++) _rectangle(),
      ])..remove('fr');
      var bytes = _CountingBytes(
        utf8.encode(
          jsonEncode({
            ...json,
            'fr': <Object>[],
            if (hasSlots)
              'slots': {
                'x': {'p': _static(_blue)},
              },
          }),
        ),
      );
      expect(
        () => LottieComposition.parseJsonBytes(bytes),
        throwsA(isA<Exception>()),
      );
      return bytes.reads / bytes.length;
    }

    test('once when its properties have a value', () {
      var once = reads(_static(_red));

      expect(once, inInclusiveRange(1, 3));
      expect(
        reads({..._static(_red), ..._slot}),
        moreOrLessEquals(once, epsilon: 0.05),
      );
    });

    test('once to look for its slots when it has none', () {
      var once = reads(_static(_red));

      expect(reads(_slot, hasSlots: false), lessThan(once * 1.1));
    });
  });
}

LottieComposition _load(_Json json) =>
    LottieComposition.parseJsonBytes(utf8.encode(jsonEncode(json)));

String _error(_Json json) {
  try {
    _load(json);
  } catch (e) {
    return '$e';
  }
  fail('The animation loads');
}

Future<Uint8List> _render(
  LottieComposition composition, [
  double progress = 0,
]) async {
  var drawable = LottieDrawable(composition)..setProgress(progress);
  var recorder = PictureRecorder();
  drawable.draw(Canvas(recorder), const Rect.fromLTWH(0, 0, 100, 100));
  var image = await recorder.endRecording().toImage(100, 100);
  var pixels = (await image.toByteData())!.buffer.asUint8List();
  image.dispose();
  return pixels;
}

_Json _static(Object value) => {'a': 0, 'k': value};

_Json _animated(Object start, Object end) => {
  'a': 1,
  'k': [
    {
      't': 0,
      's': start,
      'o': {
        'x': [0],
        'y': [0],
      },
      'i': {
        'x': [1],
        'y': [1],
      },
    },
    {'t': 60, 's': end},
  ],
};

_Json _rectangle({Object? position, Object? size}) => {
  'ty': 'rc',
  'p': position ?? _static([50, 50]),
  's': size ?? _static([60, 40]),
  'r': _static(0),
};

_Json _star({Object? position, Object? points}) => {
  'ty': 'sr',
  'sy': 1,
  'p': position ?? _static([50, 50]),
  'pt': points ?? _static(5),
  'r': _static(0),
  'ir': _static(15),
  'is': _static(0),
  'or': _static(30),
  'os': _static(0),
};

_Json _square(num start, num end) => {
  'c': true,
  'v': [
    [start, start],
    [end, start],
    [end, end],
    [start, end],
  ],
  'i': List.filled(4, [0, 0]),
  'o': List.filled(4, [0, 0]),
};

_Json _fill({Object? color, Object? opacity}) => {
  'ty': 'fl',
  'c': color ?? _static(_red),
  'o': opacity ?? _static(100),
};

_Json _stroke({Object? width}) => {
  'ty': 'st',
  'c': _static(_red),
  'o': _static(100),
  'w': width ?? _static(4),
  'lc': 1,
  'lj': 1,
};

_Json _layer(int type, {_Json transform = const {}}) => {
  'ty': type,
  'ind': 1,
  'ip': 0,
  'op': 60,
  'st': 0,
  'ks': transform,
};

_Json _shapes(
  List<_Json> shapes, {
  _Json transform = const {},
  _Json layer = const {},
}) => _animation([
  {..._layer(4, transform: transform), ...layer, 'shapes': shapes},
]);

_Json _text(List<num> color) => {
  't': 0,
  's': {
    's': 30,
    'f': 'Ahem',
    't': 'AB',
    'j': 0,
    'tr': 0,
    'lh': 30,
    'ls': 0,
    'fc': color,
  },
};

_Json _texts({Object? document, List<_Json> animators = const []}) => {
  ..._animation([
    {
      ..._layer(
        5,
        transform: {
          'p': _static([10, 60]),
        },
      ),
      't': {
        'd':
            document ??
            {
              'k': [_text(_red)],
            },
        'p': <String, Object>{},
        'm': {
          'g': 1,
          'a': _static([0, 0]),
        },
        'a': animators,
      },
    },
  ]),
  'fonts': {
    'list': [
      {'fName': 'Ahem', 'fFamily': 'Ahem', 'fStyle': 'Regular', 'ascent': 75},
    ],
  },
};

_Json _animation(List<_Json> layers) => {
  'v': '5.12.0',
  'fr': 30,
  'ip': 0,
  'op': 60,
  'w': 100,
  'h': 100,
  'layers': layers,
};

class _CountingBytes extends ListBase<int> {
  _CountingBytes(this._bytes);

  final Uint8List _bytes;
  int reads = 0;

  @override
  int get length => _bytes.length;

  @override
  set length(int value) => throw UnsupportedError('');

  @override
  int operator [](int index) {
    reads++;
    return _bytes[index];
  }

  @override
  void operator []=(int index, int value) => throw UnsupportedError('');
}
