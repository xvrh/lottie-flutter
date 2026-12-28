import 'dart:convert';
import 'dart:typed_data';
import 'dart:ui';

import 'package:flutter_test/flutter_test.dart';
import 'package:lottie/lottie.dart';

const _apart = {
  'o': {
    'x': [0.8, 0],
    'y': [0, 0],
  },
  'i': {
    'x': [1, 0.2],
    'y': [1, 1],
  },
};

const _together = {
  'o': {
    'x': [0.8, 0.8],
    'y': [0, 0],
  },
  'i': {
    'x': [1, 1],
    'y': [1, 1],
  },
};

const _overshootHorizontally = {
  'o': {
    'x': [0.3, 0.8],
    'y': [0, 0],
  },
  'i': {
    'x': [0.4, 1],
    'y': [2.2, 1],
  },
};

const _overshootVertically = {
  'o': {
    'x': [0.8, 0.3],
    'y': [0, 0],
  },
  'i': {
    'x': [1, 0.4],
    'y': [1, 2.2],
  },
};

const _undershootVertically = {
  'o': {
    'x': [0.8, 0.6],
    'y': [0, -1.2],
  },
  'i': {
    'x': [1, 0.7],
    'y': [1, 1],
  },
};

const _hold = {'h': 1};

const _offset = Offset(20, 10);
const _frames = [0, 2, 5, 8, 10, 15, 20, 25, 30, 35, 39];
const _canvasSize = 200;

typedef _Delegate = ValueDelegate<Offset> Function({Offset? relative});

ValueDelegate<Offset> _rectangle({Offset? relative}) =>
    ValueDelegate.rectangleSize(['Layer', 'Shape'], relative: relative);

ValueDelegate<Offset> _ellipse({Offset? relative}) =>
    ValueDelegate.ellipseSize(['Layer', 'Shape'], relative: relative);

void main() {
  for (var (name, type, delegate) in <(String, String, _Delegate)>[
    ('rectangle', 'rc', _rectangle),
    ('ellipse', 'el', _ellipse),
  ]) {
    group('A relative size of the $name adds its offset to the animation', () {
      void testSize(String description, Map<String, Object> size) {
        test(description, () async {
          var original = LottieDrawable(_composition(type, size));
          var relative = LottieDrawable(
            _composition(type, size),
            delegates: LottieDelegates(values: [delegate(relative: _offset)]),
          );
          for (var frame in _frames) {
            var expected = _sizeOf(await _draw(original, frame));
            var actual = _sizeOf(await _draw(relative, frame));
            expect(
              actual.width,
              closeTo(expected.width + _offset.dx, 0.5),
              reason: 'width on the frame $frame',
            );
            expect(
              actual.height,
              closeTo(expected.height + _offset.dy, 0.5),
              reason: 'height on the frame $frame',
            );
          }
        });
      }

      testSize('when its dimensions ease apart', _animated(_apart));
      testSize('when its dimensions ease together', _animated(_together));
      testSize('when its width overshoots', _animated(_overshootHorizontally));
      testSize('when its height overshoots', _animated(_overshootVertically));
      testSize('when its height undershoots', _animated(_undershootVertically));
      testSize(
        'around a hold keyframe',
        _keyframes([
          (0, [40, 40], _apart),
          (10, [90, 60], _hold),
          (20, [50, 90], _apart),
          (30, [80, 40], _apart),
        ]),
      );
      for (var loop in ['cycle', 'pingpong', 'offset', 'continue']) {
        testSize(
          "for loopOut('$loop')",
          _keyframes([
            (0, [30, 30], _apart),
            (10, [36, 41], _apart),
          ], expression: "loopOut('$loop')"),
        );
        testSize(
          "for loopIn('$loop')",
          _keyframes([
            (20, [100, 100], _apart),
            (30, [104, 105], _apart),
          ], expression: "loopIn('$loop')"),
        );
      }
    });

    group('The $name whose dimensions ease apart is drawn as without a '
        'delegate', () {
      Future<void> expectOriginal(
        void Function(LottieDrawable drawable, int frame) prepare,
      ) async {
        var size = _animated(_apart);
        var original = LottieDrawable(_composition(type, size));
        var drawable = LottieDrawable(_composition(type, size));
        for (var frame in _frames) {
          prepare(drawable, frame);
          expect(
            await _draw(drawable, frame),
            await _draw(original, frame),
            reason: 'frame $frame',
          );
        }
      }

      test('with a relative size of zero', () async {
        await expectOriginal((drawable, frame) {
          drawable.delegates = LottieDelegates(
            values: [delegate(relative: Offset.zero)],
          );
        });
      });

      test('with a delegate that gives no value', () async {
        await expectOriginal((drawable, frame) {
          drawable.delegates = LottieDelegates(values: [delegate()]);
        });
      });

      test('once its delegate is removed', () async {
        await expectOriginal((drawable, frame) {
          drawable.delegates = LottieDelegates(
            values: [delegate(relative: _offset)],
          );
          drawable.setProgress(frame / 40);
          drawable.draw(Canvas(PictureRecorder()), _canvasRect);
          drawable.delegates = null;
        });
      });
    });
  }
}

const _canvasRect = Rect.fromLTWH(0, 0, _canvasSize * 1.0, _canvasSize * 1.0);

Map<String, Object> _animated(Map<String, Object> ease) => _keyframes([
  (0, [40, 40], ease),
  (10, [90, 90], ease),
]);

Map<String, Object> _keyframes(
  List<(int, List<int>, Map<String, Object>)> keyframes, {
  String? expression,
}) => {
  'a': 1,
  'k': [
    for (var (frame, value, ease) in keyframes)
      {'t': frame, 's': value, ...ease},
  ],
  if (expression != null) 'x': 'var \$bm_rt;\n\$bm_rt = $expression;',
};

LottieComposition _composition(String type, Map<String, Object> size) {
  Map<String, Object> value(Object k) => {'a': 0, 'k': k};
  return LottieComposition.parseJsonBytes(
    utf8.encode(
      jsonEncode({
        'v': '5.7.4',
        'fr': 10,
        'ip': 0,
        'op': 40,
        'w': _canvasSize,
        'h': _canvasSize,
        'layers': [
          {
            'ty': 4,
            'nm': 'Layer',
            'ip': 0,
            'op': 41,
            'st': 0,
            'ks': <String, Object>{},
            'shapes': [
              {
                'ty': type,
                'nm': 'Shape',
                'p': value([_canvasSize / 2, _canvasSize / 2]),
                's': size,
                if (type == 'rc') 'r': value(0),
              },
              {
                'ty': 'fl',
                'nm': 'Fill',
                'c': value([1, 0, 0, 1]),
                'o': value(100),
              },
            ],
          },
        ],
      }),
    ),
  );
}

Future<Uint8List> _draw(LottieDrawable drawable, int frame) async {
  drawable.setProgress(frame / 40);
  var recorder = PictureRecorder();
  drawable.draw(Canvas(recorder), _canvasRect);
  var picture = recorder.endRecording();
  var image = await picture.toImage(_canvasSize, _canvasSize);
  picture.dispose();
  var bytes = (await image.toByteData())!.buffer.asUint8List();
  image.dispose();
  return bytes;
}

/// The size of the shape, from the coverage of its middle row and column.
Size _sizeOf(Uint8List pixels) {
  var width = 0.0;
  var height = 0.0;
  const middle = _canvasSize ~/ 2;
  for (var i = 0; i < _canvasSize; i++) {
    width += pixels[(middle * _canvasSize + i) * 4 + 3] / 255;
    height += pixels[(i * _canvasSize + middle) * 4 + 3] / 255;
  }
  return Size(width, height);
}
