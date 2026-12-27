import 'dart:convert';
import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter_test/flutter_test.dart';
import 'package:lottie/lottie.dart';
import 'package:material_ui/material_ui.dart';

const _fontSize = 20.0;
const _style = TextStyle(
  fontFamily: 'Roboto',
  fontFamilyFallback: ['Noto Emoji'],
);

/// The width of the characters exported as glyphs: '?' is not one of them.
final _glyphWidths = {
  ' ': 5.0,
  for (var i = 0; i < 26; i++) String.fromCharCode(97 + i): 8.0 + i % 5,
  for (var i = 0; i < 10; i++) '$i': 10.0,
};

void main() {
  for (var glyphs in [true, false]) {
    group(glyphs ? 'glyphs' : 'font', () {
      /// Checks that [text] wraps like [lines], broken by hand, in a box as wide
      /// as [box], by default barely larger than the widest line.
      void testWrap(
        String description,
        String text,
        List<String> lines, {
        int tracking = 0,
        String? box,
      }) {
        test(description, () async {
          double widthOf(String line) => line.characters.fold(
            0,
            (width, c) => width + _width(c, tracking, glyphs: glyphs),
          );
          var boxWidth = box == null
              ? lines.map(widthOf).reduce(math.max) + 1
              : widthOf(box);

          Future<Uint8List> render(String text, int justification) => _render(
            text,
            glyphs: glyphs,
            boxWidth: boxWidth,
            tracking: tracking,
            justification: justification,
          );

          for (var justification in [0, 1, 2]) {
            var expected = await render(lines.join('\r'), justification);
            expect(expected.any((byte) => byte != 0), isTrue);
            expect(
              await render(text, justification),
              expected,
              reason: 'justification $justification',
            );
          }
        });
      }

      testWrap('Words', 'why does this text word wrap as it is in here', [
        'why does this',
        'text word wrap',
        'as it is in here',
      ]);
      testWrap(
        'A space past the box at the end of several lines',
        'aaaa bbbb cccc dddd',
        ['aaaa', 'bbbb', 'cccc', 'dddd'],
      );
      testWrap(
        'Several spaces between the words',
        'aaaa   bbbb    cccc  dddd',
        ['aaaa', 'bbbb', 'cccc', 'dddd'],
      );
      testWrap('Several spaces inside a line', 'aa   bb cc   dd', [
        'aa   bb',
        'cc   dd',
      ]);
      testWrap('Leading spaces', '  aaaa bbbb cccc', [
        '  aaaa',
        'bbbb',
        'cccc',
      ]);
      testWrap('Trailing spaces', 'aaaa bbbb cc  ', ['aaaa', 'bbbb', 'cc  ']);
      testWrap('A word wider than the box', '0123456789', [
        '0123',
        '4567',
        '89',
      ]);
      testWrap(
        'A word wider than the box after other words',
        'ab 0123456789 cd',
        ['ab', '0123', '4567', '89', 'cd'],
      );
      testWrap('A line as wide as the box', '01 23 45', [
        '01',
        '23',
        '45',
      ], box: '01 23');
      testWrap(
        'Several paragraphs',
        'aaaa bbbb\rcccc dddd\neeee ffff\r\ngggg hhhh\u0003iiii',
        [
          'aaaa',
          'bbbb',
          'cccc',
          'dddd',
          'eeee',
          'ffff',
          'gggg',
          'hhhh',
          'iiii',
        ],
      );
      testWrap('Positive tracking', 'aaaa bbbb cccc dddd', [
        'aaaa',
        'bbbb',
        'cccc',
        'dddd',
      ], tracking: 50);
      testWrap('Negative tracking', 'aaaa bbbb cccc dddd', [
        'aaaa',
        'bbbb',
        'cccc',
        'dddd',
      ], tracking: -20);

      if (glyphs) {
        testWrap('Characters without a glyph', 'aa? bb ?cc d?d ee', [
          'aa? bb',
          '?cc d?d',
          'ee',
        ]);
      } else {
        testWrap(
          'Emojis and combined characters',
          'e\u0301e\u0301 👨‍👩‍👧 👮🏿🔥 ab 🔥 e\u0301b',
          ['e\u0301e\u0301 👨‍👩‍👧', '👮🏿🔥 ab 🔥', 'e\u0301b'],
        );
      }

      test('An empty text or only spaces', () async {
        for (var text in ['', '      ', '\r']) {
          var pixels = await _render(text, glyphs: glyphs, boxWidth: 20);
          expect(pixels.every((byte) => byte == 0), isTrue);
        }
      });
    });
  }
}

double _width(String character, int tracking, {required bool glyphs}) {
  if (glyphs) {
    var width = _glyphWidths[character];
    return width == null ? 0 : width + tracking / 10;
  }
  var painter = TextPainter(
    text: TextSpan(
      text: character,
      style: _style.copyWith(fontSize: _fontSize),
    ),
    textDirection: TextDirection.ltr,
  )..layout();
  var width = painter.width + tracking / 10 * _fontSize / 100;
  painter.dispose();
  return width;
}

Future<Uint8List> _render(
  String text, {
  required bool glyphs,
  required double boxWidth,
  int tracking = 0,
  int justification = 0,
}) async {
  var composition = await LottieComposition.fromBytes(
    utf8.encode(
      jsonEncode({
        'v': '5.7.4',
        'fr': 30,
        'ip': 0,
        'op': 30,
        'w': 260,
        'h': 260,
        'fonts': {
          'list': [
            {'fName': 'F', 'fFamily': 'F', 'fStyle': 'Regular', 'ascent': 75},
          ],
        },
        'layers': [
          {
            'ty': 5,
            'ind': 1,
            'ip': 0,
            'op': 30,
            'st': 0,
            'ks': <String, Object>{},
            't': {
              'd': {
                'k': [
                  {
                    't': 0,
                    's': {
                      't': text,
                      'f': 'F',
                      's': _fontSize,
                      'j': justification,
                      'tr': tracking,
                      'lh': 24,
                      'fc': [0, 0, 0],
                      'sz': [boxWidth, 240],
                      'ps': [10, 0],
                    },
                  },
                ],
              },
              'a': <Object>[],
            },
          },
        ],
        if (glyphs)
          'chars': [
            for (var MapEntry(key: character, value: width)
                in _glyphWidths.entries)
              {
                'ch': character,
                'size': _fontSize,
                'style': 'Regular',
                'fFamily': 'F',
                'w': width * 100 / _fontSize,
                'data': {
                  'shapes': [if (character != ' ') _bar(character, width)],
                },
              },
          ],
      }),
    ),
  );

  var recorder = ui.PictureRecorder();
  LottieDrawable(composition)
    ..delegates = LottieDelegates(textStyle: (_) => _style)
    ..setProgress(0)
    ..draw(ui.Canvas(recorder), const Rect.fromLTWH(0, 0, 260, 260));
  var picture = recorder.endRecording();
  var image = await picture.toImage(260, 260);
  var data = await image.toByteData();
  image.dispose();
  picture.dispose();
  return data!.buffer.asUint8List();
}

/// A bar whose height tells the characters apart.
Map<String, Object> _bar(String character, double width) {
  var height = 10.0 + 2 * _glyphWidths.keys.toList().indexOf(character);
  return {
    'ty': 'gr',
    'it': [
      {
        'ty': 'rc',
        's': {
          'k': [width * 100 / _fontSize - 10, height],
        },
        'p': {
          'k': [width * 100 / _fontSize / 2, -height / 2],
        },
        'r': {'k': 0},
      },
    ],
  };
}
