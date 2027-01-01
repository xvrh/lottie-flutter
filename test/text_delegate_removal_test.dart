import 'dart:convert';
import 'dart:ui' hide TextStyle;

import 'package:flutter/foundation.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/widgets.dart' hide Image;
import 'package:flutter_test/flutter_test.dart';
import 'package:lottie/lottie.dart';
import 'package:lottie/src/value/lottie_frame_info.dart';

typedef _Json = Map<String, Object>;

const _path = ['Text'];
const _red = Color(0xffff0000);
const _yellow = Color(0xffffff00);

final _properties = [
  _Property<Color>(
    'color',
    ValueDelegate.color,
    _red,
    _yellow,
    (progress) => Color.lerp(_red, _yellow, progress)!,
  ),
  _Property<Color>(
    'strokeColor',
    ValueDelegate.strokeColor,
    _red,
    _yellow,
    (progress) => Color.lerp(_red, _yellow, progress)!,
  ),
  _Property<double>(
    'strokeWidth',
    ValueDelegate.strokeWidth,
    5,
    3,
    (progress) => 3 + 3 * progress,
  ),
  _Property<double>(
    'textTracking',
    ValueDelegate.textTracking,
    20,
    10,
    (progress) => 10 + 10 * progress,
  ),
  _Property<double>(
    'textSize',
    ValueDelegate.textSize,
    35,
    30,
    (progress) => 30 + 10 * progress,
  ),
];

final _documents = <(String, _Json)>[
  ('a fixed document', _textData()),
  (
    'an animated document',
    _textData(
      documents: [
        {'t': 0, 's': _document()},
        {
          't': 24,
          's': _document(size: 28, color: [1, 0, 1], strokeWidth: 4),
        },
      ],
    ),
  ),
  (
    'a range animator',
    _textData(
      animator: {
        'fc': _fixed([1, 0.5, 0, 1]),
        'sc': _fixed([0, 1, 1, 1]),
        'sw': _fixed(4),
        't': _fixed(8),
      },
    ),
  ),
  (
    'an animated range animator',
    _textData(
      animator: {
        'fc': _animated([1, 0.5, 0, 1], [0, 0, 0, 1]),
        'sc': _animated([0, 1, 1, 1], [1, 0, 0, 1]),
        'sw': _animated([1], [6]),
        't': _animated([1], [12]),
      },
    ),
  ),
];

final _renderers =
    <(String, bool, LottieDelegates Function(List<ValueDelegate>))>[
      ('fonts', false, (values) => LottieDelegates(values: values)),
      ('glyphs', true, (values) => LottieDelegates(values: values)),
      (
        'textDirection',
        false,
        (values) =>
            LottieDelegates(values: values, textDirection: TextDirection.ltr),
      ),
      (
        'textStyleForRange',
        false,
        (values) =>
            LottieDelegates(values: values, textStyleForRange: _styleForRange),
      ),
    ];

void main() {
  for (var (renderer, glyphs, delegates) in _renderers) {
    for (var (document, text) in _documents) {
      var composition = _composition(text, glyphs: glyphs);

      LottieDrawable create(double progress, List<ValueDelegate> values) =>
          LottieDrawable(composition, delegates: delegates(values))
            ..setProgress(progress);

      for (var property in _properties) {
        var name = '${property.name}, $renderer, $document';

        test('A removed delegate gives back the text of the file: '
            '$name', () async {
          var drawable = create(0.25, []);
          var original = await _render(drawable);
          drawable.delegates = delegates([property.value()]);
          expect(listEquals(await _render(drawable), original), isFalse);
          drawable.delegates = delegates([]);
          expect(listEquals(await _render(drawable), original), isTrue);
        });

        test('A delegate removed while the animation plays gives back the text '
            'of the file: $name', () async {
          for (var delegate in [property.value(), property.callback()]) {
            var drawable = create(0.1, [delegate]);
            await _render(drawable);
            drawable
              ..setProgress(0.3)
              ..delegates = delegates([]);
            for (var progress in [0.5, 0.7]) {
              drawable.setProgress(progress);
              expect(
                listEquals(
                  await _render(drawable),
                  await _render(create(progress, [])),
                ),
                isTrue,
                reason: 'at $progress',
              );
            }
          }
        });

        test('A removed delegate leaves the other ones: $name', () async {
          List<ValueDelegate> others() => [
            for (var other in _properties)
              if (other != property) other.value(),
          ];
          var drawable = create(0.25, [property.value(), ...others()]);
          await _render(drawable);
          drawable.delegates = delegates(others());
          expect(
            listEquals(
              await _render(drawable),
              await _render(create(0.25, others())),
            ),
            isTrue,
          );
        });

        test('A delegate is replaced, and added again after it is removed: '
            '$name', () async {
          var drawable = create(0.25, [property.value()]);
          await _render(drawable);
          for (var delegate in [
            property.otherValue,
            property.callback,
            property.value,
          ]) {
            drawable.delegates = delegates([delegate()]);
            var replaced = await _render(drawable);
            drawable.delegates = delegates([]);
            await _render(drawable);
            drawable.delegates = delegates([delegate()]);
            var addedAgain = await _render(drawable);

            var expected = await _render(create(0.25, [delegate()]));
            expect(listEquals(replaced, expected), isTrue);
            expect(listEquals(addedAgain, expected), isTrue);
          }
        });

        test('A delegate without a value or a callback keeps the text of the '
            'file: $name', () async {
          expect(
            listEquals(
              await _render(create(0.25, [property.empty()])),
              await _render(create(0.25, [])),
            ),
            isTrue,
          );
        });
      }
    }
  }

  for (var (renderer, glyphs, delegates) in _renderers) {
    for (var (name, delegate) in [
      ('strokeWidth', ValueDelegate.strokeWidth(_path, relative: 5)),
      ('textTracking', ValueDelegate.textTracking(_path, relative: 5)),
      ('textSize', ValueDelegate.textSize(_path, relative: 5)),
    ]) {
      test('A relative delegate changes the text until it is removed: '
          '$name, $renderer', () async {
        var drawable = LottieDrawable(
          _composition(_documents.last.$2, glyphs: glyphs),
          delegates: delegates([]),
        )..setProgress(0.25);
        var original = await _render(drawable);
        drawable.delegates = delegates([delegate]);
        expect(listEquals(await _render(drawable), original), isFalse);
        drawable.delegates = delegates([]);
        expect(listEquals(await _render(drawable), original), isTrue);
      });
    }
  }

  for (var (name, cache) in const [
    ('without a cache', null),
    ('with RenderCache.drawingCommands', RenderCache.drawingCommands),
    ('with RenderCache.raster', RenderCache.raster),
  ]) {
    for (var property in _properties) {
      testWidgets('A Lottie widget gives back the text of the file: '
          '${property.name}, $name', (tester) async {
        var composition = _composition(_documents.last.$2);
        Future<Uint8List> show(double progress, [ValueDelegate? delegate]) =>
            _show(tester, composition, progress, cache, delegate);

        var still = await show(0.25);
        var moved = await show(0.7);
        await tester.pumpWidget(const SizedBox());

        expect(listEquals(await show(0.25, property.value()), still), isFalse);
        expect(listEquals(await show(0.25), still), isTrue);
        expect(listEquals(await show(0.7), moved), isTrue);
        await tester.pumpWidget(const SizedBox());
      });
    }
  }
}

class _Property<T extends Object> {
  const _Property(
    this.name,
    this._create,
    this._value,
    this._otherValue,
    this._valueAt,
  );

  final String name;
  final ValueDelegate<T> Function(
    List<String> keyPath, {
    T? value,
    T Function(LottieFrameInfo<T>)? callback,
  })
  _create;
  final T _value, _otherValue;
  final T Function(double progress) _valueAt;

  // A delegate only works in one drawable: each call creates another one.
  ValueDelegate value() => _create(_path, value: _value);
  ValueDelegate otherValue() => _create(_path, value: _otherValue);
  ValueDelegate callback() =>
      _create(_path, callback: (info) => _valueAt(info.overallProgress));
  ValueDelegate empty() => _create(_path);
}

TextStyle? _styleForRange(String text, int start, int end) =>
    start == 0 ? const TextStyle(decoration: TextDecoration.underline) : null;

Future<Uint8List> _render(LottieDrawable drawable) async {
  var recorder = PictureRecorder();
  drawable.draw(Canvas(recorder), const Rect.fromLTWH(0, 0, 100, 100));
  return _bytes(await recorder.endRecording().toImage(100, 100));
}

Future<Uint8List> _bytes(Image image) async =>
    (await image.toByteData())!.buffer.asUint8List();

Future<Uint8List> _show(
  WidgetTester tester,
  LottieComposition composition,
  double progress,
  RenderCache? cache,
  ValueDelegate? delegate,
) async {
  await tester.pumpWidget(
    Center(
      child: RepaintBoundary(
        child: Lottie(
          composition: composition,
          controller: AlwaysStoppedAnimation(progress),
          renderCache: cache,
          delegates: LottieDelegates(values: [?delegate]),
        ),
      ),
    ),
  );
  var boundary = tester.renderObject<RenderRepaintBoundary>(
    find.ancestor(
      of: find.byType(Lottie),
      matching: find.byType(RepaintBoundary),
    ),
  );
  return (await tester.runAsync(() async => _bytes(await boundary.toImage())))!;
}

_Json _fixed(Object value) => {'a': 0, 'k': value};

_Json _animated(List<num> from, List<num> to) => {
  'a': 1,
  'k': [
    {
      't': 0,
      's': from,
      'e': to,
      'i': {'x': 0.7, 'y': 0.7},
      'o': {'x': 0.3, 'y': 0.3},
    },
    {'t': 60},
  ],
};

_Json _document({
  double size = 20,
  List<num> color = const [0, 0, 1],
  double strokeWidth = 2,
}) => {
  's': size,
  'f': 'Ahem',
  't': 'AB',
  'j': 0,
  'tr': 50,
  'lh': 24,
  'ls': 0,
  'fc': color,
  'sc': [0, 0.6, 0],
  'sw': strokeWidth,
  'of': true,
};

/// The [animator] applies to the first character.
_Json _textData({List<_Json>? documents, _Json? animator}) => {
  'd': {
    'k':
        documents ??
        [
          {'t': 0, 's': _document()},
        ],
  },
  'p': const <String, Object>{},
  'm': {
    'g': 1,
    'a': _fixed([0, 0]),
  },
  'a': [
    if (animator != null)
      {
        's': {'t': 0, 's': _fixed(0), 'e': _fixed(1), 'r': 2},
        'a': animator,
      },
  ],
};

LottieComposition _composition(_Json text, {bool glyphs = false}) =>
    LottieComposition.parseJsonBytes(
      utf8.encode(
        jsonEncode({
          'v': '5.5.7',
          'fr': 30,
          'ip': 0,
          'op': 60,
          'w': 100,
          'h': 100,
          'assets': const <Object>[],
          'fonts': {
            'list': [
              {
                'fName': 'Ahem',
                'fFamily': 'Ahem',
                'fStyle': 'Regular',
                'ascent': 75,
              },
            ],
          },
          if (glyphs) 'chars': [_glyph('A', 80), _glyph('B', 60)],
          'layers': [
            {
              'ty': 5,
              'nm': 'Text',
              'ind': 1,
              'ip': 0,
              'op': 60,
              'st': 0,
              'ks': {
                'p': _fixed([10, 60]),
              },
              't': text,
            },
          ],
        }),
      ),
    );

/// A rectangle as the outline of [character].
_Json _glyph(String character, double width) => {
  'ch': character,
  'size': 20,
  'style': 'Regular',
  'w': width,
  'fFamily': 'Ahem',
  'data': {
    'shapes': [
      {
        'ty': 'gr',
        'nm': character,
        'it': [
          {
            'ty': 'sh',
            'nm': character,
            'ks': _fixed({
              'c': true,
              'v': [
                [5, -70],
                [width - 5, -70],
                [width - 5, 0],
                [5, 0],
              ],
              'i': List.filled(4, [0, 0]),
              'o': List.filled(4, [0, 0]),
            }),
          },
        ],
      },
    ],
  },
};
