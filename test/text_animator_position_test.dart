import 'dart:convert';
import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/rendering.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lottie/lottie.dart';

const _side = 200.0;
const _position = Offset(80, 40);

/// The characters exported as glyphs, and their width: '?' is not one of them.
const _glyphWidths = {
  ' ': 5.0,
  'a': 10.0,
  'b': 11.0,
  'c': 12.0,
  'd': 13.0,
  'e': 14.0,
  'f': 15.0,
};

typedef _Json = Map<String, Object?>;

_Json _fixed(Object value) => {'a': 0, 'k': value};

/// From [from] to [to] over the whole animation, at a constant speed.
_Json _animated(Object from, Object to, {List<num>? tangent}) => {
  'a': 1,
  'k': [
    {
      't': 0,
      's': from,
      'o': {'x': 0, 'y': 0},
      'i': {'x': 1, 'y': 1},
      if (tangent != null) ...{'to': tangent, 'ti': tangent},
    },
    {'t': 100, 's': to},
  ],
};

final _fixedPosition = _fixed([_position.dx, _position.dy, 0]);

void main() {
  for (var glyphs in [true, false]) {
    group(glyphs ? 'glyphs' : 'font', () {
      /// Checks that the animator moves each of the characters that are drawn by
      /// its part of [factors] of the position.
      void testFactors(
        String description,
        _Json selector,
        List<double> factors, {
        String text = 'abcd',
        double progress = 0.5,
        _Json? position,
        Offset expected = _position,
        double? boxWidth,
        LottieDelegates? delegates,
      }) {
        for (var (justification, alignment) in [
          (0, 'left'),
          (1, 'right'),
          (2, 'center'),
        ]) {
          test('$description, $alignment', () {
            List<Offset> positions(_Json? style) => _characterPositions(
              _composition([
                _text(
                  text,
                  justification: justification,
                  boxWidth: boxWidth,
                  selector: selector,
                  style: style,
                ),
              ], glyphs: glyphs),
              progress,
              delegates: delegates,
            );

            var still = positions(null);
            var moved = positions({'p': position ?? _fixedPosition});
            expect(still, hasLength(factors.length));
            expect(moved, hasLength(factors.length));
            for (var (i, factor) in factors.indexed) {
              expect(
                moved[i] - still[i],
                // The last frame is 99.99, not 100.
                within(distance: 0.05, from: expected * factor),
                reason: 'character $i',
              );
            }
          });
        }
      }

      group('percentages', () {
        testFactors('No range', {'r': 1}, [1, 1, 1, 1]);
        testFactors('Start', {'r': 1, 's': _fixed(50)}, [0, 0, 1, 1]);
        testFactors(
          'Start inside a character',
          {'r': 1, 's': _fixed(30)},
          [0, 0.8, 1, 1],
        );
        testFactors(
          'Start with decimals',
          {'r': 1, 's': _fixed(12.5)},
          [0.5, 1, 1, 1],
        );
        testFactors('End', {'r': 1, 'e': _fixed(30)}, [1, 0.2, 0, 0]);
        testFactors(
          'Start and end',
          {'r': 1, 's': _fixed(10), 'e': _fixed(60)},
          [0.6, 1, 0.4, 0],
        );
        testFactors(
          'Reversed',
          {'r': 1, 's': _fixed(60), 'e': _fixed(10)},
          [0.6, 1, 0.4, 0],
        );
        testFactors(
          'Offset',
          {'r': 1, 's': _fixed(0), 'e': _fixed(50), 'o': _fixed(10)},
          [0.6, 1, 0.4, 0],
        );
        testFactors(
          'Negative offset and no end',
          {'r': 1, 's': _fixed(0), 'o': _fixed(-62.5)},
          [1, 0.5, 0, 0],
        );
        testFactors('Offset alone', {'r': 1, 'o': _fixed(30)}, [0, 0.8, 1, 1]);
        testFactors(
          'Inside one character',
          {'r': 1, 's': _fixed(30), 'e': _fixed(40)},
          [0, 0.4, 0, 0],
        );
        testFactors(
          'Empty',
          {'r': 1, 's': _fixed(30), 'e': _fixed(30)},
          [0, 0, 0, 0],
        );
      });

      group('indexes', () {
        testFactors('Start', {'r': 2, 's': _fixed(1.5)}, [0, 0.5, 1, 1]);
        testFactors(
          'Start and end',
          {'r': 2, 's': _fixed(1), 'e': _fixed(3)},
          [0, 1, 1, 0],
        );
        testFactors(
          'Reversed with an offset',
          {'r': 2, 's': _fixed(2), 'e': _fixed(0), 'o': _fixed(0.25)},
          [0.75, 1, 0.25, 0],
        );
        testFactors('Offset alone', {'r': 2, 'o': _fixed(-1)}, [1, 1, 1, 0]);
      });

      group('animated', () {
        for (var (progress, factors) in [
          (0.0, [1.0, 1.0, 1.0, 1.0]),
          (0.1, [0.6, 1.0, 1.0, 1.0]),
          (0.3, [0.0, 0.8, 1.0, 1.0]),
          (0.305, [0.0, 0.78, 1.0, 1.0]),
          (0.9, [0.0, 0.0, 0.0, 0.4]),
          (1.0, [0.0, 0.0, 0.0, 0.0]),
        ]) {
          testFactors(
            'Start at $progress',
            {
              'r': 1,
              's': _animated([0], [100]),
            },
            factors,
            progress: progress,
          );
        }
        testFactors(
          'Position',
          {'r': 1, 's': _fixed(50)},
          [0, 0, 1, 1],
          progress: 0.25,
          position: _animated([0, 0, 0], [80, 40, 0]),
          expected: const Offset(20, 10),
        );
        testFactors(
          'Position along a curve',
          {'r': 1, 's': _fixed(50)},
          [0, 0, 1, 1],
          position: _animated([0, 0, 0], [80, 0, 0], tangent: [0, 40, 0]),
          expected: const Offset(40, 30),
        );
      });

      group('characters', () {
        testFactors(
          'Based on all of them',
          {'r': 1, 'b': 1, 's': _fixed(50)},
          [0, 0, 1, 1],
          text: 'a bc',
        );
        testFactors(
          'Based on the ones that are not spaces',
          {'r': 1, 'b': 2, 's': _fixed(50)},
          [0, 0.5, 0.5, 1],
          text: 'a bc',
        );
        testFactors(
          'Indexes of the ones that are not spaces',
          {'r': 2, 'b': 2, 's': _fixed(1), 'e': _fixed(2)},
          [0, 1, 1, 0],
          text: 'a bc',
        );
        for (var (name, lineBreak) in [
          (r'\r', '\r'),
          (r'\n', '\n'),
          (r'\r\n', '\r\n'),
          (r'\u0003', '\u0003'),
        ]) {
          testFactors(
            'On two lines broken by $name',
            {'r': 1, 's': _fixed(40)},
            [0, 0.4, 1, 1],
            text: 'ab${lineBreak}cd',
          );
        }
        testFactors(
          'After an empty line',
          {'r': 1, 's': _fixed(50)},
          [0, 0, 1, 1],
          text: 'ab\r\rcd',
        );
        for (var b in [1, 2]) {
          testFactors(
            'On two lines wrapped in a box (b: $b)',
            {'r': 1, 'b': b, 's': _fixed(40)},
            [0, 0.4, 1, 1],
            text: 'ab cd',
            boxWidth: 32,
          );
        }
        if (glyphs) {
          testFactors(
            'Without a glyph',
            {'r': 1, 's': _fixed(50)},
            [0, 1, 1],
            text: 'a?bc',
          );
        } else {
          testFactors(
            'Combined characters',
            {'r': 1, 's': _fixed(50)},
            [0, 1],
            text: 'e\u0301👮🏿',
          );
          testFactors(
            'Given by a delegate',
            {'r': 1, 's': _fixed(50)},
            [0, 0, 0, 1, 1, 1],
            delegates: LottieDelegates(text: (_) => 'abcdef'),
          );
        }
      });

      group('settings', () {
        void testSettings(
          String description,
          _Json settings,
          List<double> factors, {
          double progress = 0.5,
        }) => testFactors(
          description,
          {'r': 1, 's': _fixed(30), 'e': _fixed(72), ...settings},
          factors,
          text: 'abcdefab',
          progress: progress,
        );

        testSettings('None', {}, [0, 0, 0.6, 1, 1, 0.76, 0, 0]);
        testSettings(
          'Defaults',
          {
            'b': 1,
            'rn': 0,
            'sm': _fixed(100),
            'a': _fixed(100),
            'xe': _fixed(0),
            'ne': _fixed(0),
          },
          [0, 0, 0.6, 1, 1, 0.76, 0, 0],
        );

        for (var (smoothness, factors) in [
          (0, [0.0, 0.0, 1.0, 1.0, 1.0, 1.0, 0.0, 0.0]),
          (50, [0.0, 0.0, 0.7, 1.0, 1.0, 1.0, 0.0, 0.0]),
          // Out of the range of After Effects.
          (-50, [0.0, 0.0, 1.0, 1.0, 1.0, 1.0, 0.0, 0.0]),
          (150, [0.0, 0.0, 0.6, 1.0, 1.0, 0.76, 0.0, 0.0]),
        ]) {
          testSettings('Smoothness of $smoothness', {
            'sm': _fixed(smoothness),
          }, factors);
        }
        testSettings(
          'Smoothness of 0 below the half of a character',
          {'s': _fixed(32.5), 'sm': _fixed(0)},
          [0, 0, 0, 1, 1, 1, 0, 0],
        );
        testSettings(
          'Animated smoothness',
          {
            'sm': _animated([0], [100]),
          },
          [0, 0, 0.8333, 1, 1, 1, 0, 0],
          progress: 0.3,
        );

        for (var amount in [50, 0, -100]) {
          testSettings(
            'Amount of $amount',
            {'a': _fixed(amount)},
            [
              for (var factor in [0, 0, 0.6, 1, 1, 0.76, 0, 0])
                factor * amount / 100,
            ],
          );
        }
        testSettings(
          'Animated amount',
          {
            'a': _animated([-100], [100]),
          },
          [0, 0, -0.24, -0.4, -0.4, -0.304, 0, 0],
          progress: 0.3,
        );

        // Measured in lottie-web 5.13.0.
        for (var (low, high, third, sixth) in [
          (50, 0, 0.3894, 0.6008),
          (-50, 0, 0.7594, 0.8638),
          (100, 0, 0.1713, 0.3214),
          (-100, 0, 0.9189, 0.9676),
          (0, 50, 0.8165, 0.9303),
          (0, -50, 0.3912, 0.5381),
          (0, 100, 0.9341, 0.9784),
          (0, -100, 0.1824, 0.3162),
          (33, -33, 0.3529, 0.5257),
          (100, 100, 0.8886, 0.9731),
          // Out of the range of After Effects.
          (150, 0, 0.1713, 0.3214),
          (0, -150, 0.1824, 0.3162),
        ]) {
          testSettings(
            'Ease low of $low and high of $high',
            {'ne': _fixed(low), 'xe': _fixed(high)},
            [0, 0, third, 1, 1, sixth, 0, 0],
          );
        }
        // Where the curves are steep, also measured in lottie-web 5.13.0.
        for (var (low, high, start, factor) in [
          (100, 100, 49, 0.6986),
          (100, -100, 1, 0.4829),
          (-100, 100, 99, 0.5171),
          (-100, 0, 98, 0.2315),
        ]) {
          testFactors(
            'Ease low of $low and high of $high, from $start%',
            {'r': 1, 's': _fixed(start), 'ne': _fixed(low), 'xe': _fixed(high)},
            [factor],
            text: 'a',
          );
        }
        testSettings(
          'Animated ease',
          {
            'ne': _animated([-100], [100]),
          },
          [0, 0, 0.7275, 1, 1, 0.843, 0, 0],
          progress: 0.3,
        );

        testSettings(
          'The ease, then the smoothness, then the amount',
          {
            'ne': _fixed(40),
            'xe': _fixed(30),
            'sm': _fixed(60),
            'a': _fixed(70),
          },
          [0, 0, 0.4626, 0.7, 0.7, 0.7, 0, 0],
        );

        test('Repaints when only one of them is animated', () {
          bool repaints(_Json settings) => _drawable(
            _composition([
              _text(
                'ab',
                selector: {'r': 1, 's': _fixed(30), ...settings},
                style: {'p': _fixedPosition},
              ),
            ], glyphs: glyphs),
            0.25,
          ).setProgress(0.5);

          for (var name in ['sm', 'a', 'xe', 'ne']) {
            expect(repaints({name: _fixed(50)}), isFalse, reason: name);
            expect(
              repaints({
                name: _animated([0], [100]),
              }),
              isTrue,
              reason: name,
            );
          }
        });

        test('Are ignored when they cannot be read', () {
          List<Offset> positions(_Json settings, _Json style) =>
              _characterPositions(
                _composition([
                  _text(
                    'abcd',
                    selector: {'r': 1, 's': _fixed(30), ...settings},
                    style: style,
                  ),
                ], glyphs: glyphs),
                0.5,
              );

          for (var style in [
            {'p': _fixedPosition},
            {'o': _fixed(0)},
          ]) {
            var expected = positions({}, style);
            for (var name in ['sm', 'a', 'xe', 'ne', 'rn']) {
              for (var value in [
                null,
                true,
                'x',
                '1',
                1.5,
                <Object>[],
                <String, Object>{},
                {'k': null},
                {'k': true},
                {'k': 'x'},
                {'k': <Object>[]},
                {'k': <String, Object>{}},
                {
                  'k': [null],
                },
                {
                  'a': 1,
                  'k': [
                    {'t': 0},
                    {'t': 100},
                  ],
                },
                {
                  'a': 1,
                  'k': [
                    {
                      't': 0,
                      's': ['x'],
                    },
                    {'t': 100},
                  ],
                },
              ]) {
                expect(
                  positions({name: value}, style),
                  expected,
                  reason: '$name: $value',
                );
              }
            }
            expect(positions({'b': 5}, style), expected);
          }
        });
      });

      group('words and lines', () {
        const text = 'ab cd ef\rab cd\rfe';
        for (var (description, selector, words, lines) in [
          (
            'Start and end',
            {'r': 1, 's': _fixed(20), 'e': _fixed(55)},
            [0.0, 0.8, 1.0, 0.3, 0.0, 0.0],
            [0.4, 0.65, 0.0],
          ),
          (
            'Indexes',
            {'r': 2, 's': _fixed(0.5), 'e': _fixed(1.75)},
            [0.5, 0.75, 0.0, 0.0, 0.0, 0.0],
            [0.5, 0.75, 0.0],
          ),
          (
            'Offset',
            {'r': 1, 's': _fixed(0), 'e': _fixed(30), 'o': _fixed(25)},
            [0.0, 0.5, 1.0, 0.3, 0.0, 0.0],
            [0.25, 0.65, 0.0],
          ),
          (
            'Percentages without an end',
            {'r': 1, 's': _fixed(40)},
            [0.0, 0.0, 0.6, 1.0, 1.0, 1.0],
            [0.0, 0.8, 1.0],
          ),
          (
            'Indexes without an end',
            {'r': 2, 's': _fixed(1.5)},
            [0.0, 0.5, 1.0, 1.0, 1.0, 1.0],
            [0.0, 0.5, 1.0],
          ),
        ]) {
          testFactors(
            '$description, words',
            {...selector, 'b': 3},
            [
              // A space is a part of the word before it.
              for (var (i, length) in [3, 3, 2, 3, 2, 2].indexed)
                ...List.filled(length, words[i]),
            ],
            text: text,
          );
          testFactors(
            '$description, lines',
            {...selector, 'b': 4},
            [
              for (var (i, length) in [8, 5, 2].indexed)
                ...List.filled(length, lines[i]),
            ],
            text: text,
          );
        }

        _Json until(num end, int basis) => {
          'r': 1,
          'b': basis,
          's': _fixed(0),
          'e': _fixed(end),
        };
        testFactors('Each space ends a word', until(40, 3), [
          1,
          1,
          1,
          0.2,
          0,
          0,
          0,
        ], text: 'ab  cd ');
        for (var (name, basis) in [('words', 3), ('lines', 4)]) {
          testFactors('After an empty line, $name', until(70, basis), [
            1,
            1,
            0.1,
            0.1,
          ], text: 'ab\r\rcd');
          testFactors('Before empty lines, $name', until(50, basis), [
            1,
            1,
            0.5,
            0.5,
          ], text: 'ab\rcd\r\r');
          testFactors('Without text, $name', until(50, basis), [], text: '');
        }
        testFactors(
          'Wrapped in a box, words',
          until(50, 3),
          [1, 1, 1, 0.5, 0.5, 0, 0],
          text: 'ab cd ab',
          boxWidth: 55,
        );
        testFactors(
          'Wrapped in a box, lines',
          until(75, 4),
          [1, 1, 1, 1, 1, 0.5, 0.5],
          text: 'ab cd ab',
          boxWidth: 55,
        );
        if (!glyphs) {
          testFactors('Combined characters', until(50, 3), [
            1,
            1,
            1,
            0.5,
            0.5,
            0.5,
            0,
            0,
          ], text: 'a😀 e\u0301b 👮🏿c');
          testFactors('Words given by a delegate', until(50, 3), [
            1,
            1,
            0.5,
            0.5,
            0,
            0,
          ], delegates: LottieDelegates(text: (_) => 'a b cd'));
        }
      });

      group('A random order', () {
        List<double> factors(
          _Json selector, {
          String text = 'abcdef',
          LottieDelegates? delegates,
        }) {
          List<Offset> positions(_Json? style) => _characterPositions(
            _composition([
              _text(text, selector: {'r': 1, ...selector}, style: style),
            ], glyphs: glyphs),
            0.5,
            delegates: delegates,
          );
          var still = positions(null);
          return [
            for (var (i, moved) in positions({'p': _fixedPosition}).indexed)
              ((moved - still[i]).dx / _position.dx * 1000).round() / 1000,
          ];
        }

        test('moves as many characters as in order', () {
          var range = {'s': _fixed(0), 'e': _fixed(30)};
          var inOrder = factors(range);
          var random = factors({...range, 'rn': 1});
          expect(inOrder, [1, 0.8, 0, 0, 0, 0]);
          expect(random, unorderedEquals(inOrder));
          expect(random, isNot(inOrder));
        });

        test('is always the same', () {
          var selector = {'s': _fixed(0), 'e': _fixed(30), 'rn': 1};
          var first = factors(selector);
          for (var i = 0; i < 10; i++) {
            expect(factors(selector), first);
          }
        });

        test('keeps the characters of a word or a line together', () {
          for (var (basis, text) in [
            (3, 'ab cd ef ba'),
            (4, 'ab\rcd\ref\rba'),
          ]) {
            var random = factors({
              'b': basis,
              'rn': 1,
              's': _fixed(0),
              'e': _fixed(40),
            }, text: text);
            var length = basis == 3 ? 3 : 2;
            var groups = [
              for (var i = 0; i < random.length; i += length)
                random.sublist(i, math.min(i + length, random.length)),
            ];
            expect(groups, hasLength(4));
            for (var group in groups) {
              expect(group.toSet(), hasLength(1));
            }
            var order = [for (var group in groups) group.first];
            expect(order, unorderedEquals([1, 0.6, 0, 0]));
            expect(order, isNot([1, 0.6, 0, 0]));
          }
        });

        test('does not count the spaces', () {
          var random = factors({
            'b': 2,
            'rn': 1,
            's': _fixed(0),
            'e': _fixed(50),
          }, text: 'a bcd ');
          // The last space has no character after it.
          expect(random.last, 0);
          expect([
            random[0],
            ...random.sublist(2, 5),
          ], unorderedEquals([1, 1, 0, 0]));
          expect(random[1], random[2]);
        });

        if (!glyphs) {
          test('follows the text of a delegate', () {
            var drawable = _drawable(
              _composition([
                _text(
                  'abcd',
                  selector: {'r': 1, 'rn': 1, 's': _fixed(50)},
                  style: {'p': _fixedPosition, 'o': _fixed(0)},
                ),
              ], glyphs: glyphs),
              0.5,
            );
            for (var text in ['ab', 'abcdef', '', 'abcd']) {
              drawable.delegates = LottieDelegates(text: (_) => text);
              var canvas = _CharacterCanvas();
              drawable.draw(canvas, const Rect.fromLTWH(0, 0, _side, _side));
              expect(canvas.positions, hasLength(text.length ~/ 2));
            }
          });
        }
      });

      group('The opacity of a moved text', () {
        void expectVisible(String text, _Json selector, List<int> expected) {
          List<Offset> positions(_Json? style) => _characterPositions(
            _composition([
              _text(text, selector: selector, style: style),
            ], glyphs: glyphs),
            0.5,
          );
          var moved = positions({'p': _fixedPosition});
          expect(positions({'p': _fixedPosition, 'o': _fixed(0)}), [
            for (var i in expected) moved[i],
          ]);
        }

        for (var (name, end) in [
          ('with an end', {'e': _fixed(100)}),
          ('without an end', <String, Object?>{}),
        ]) {
          test('applies to whole words, $name', () {
            expectVisible(
              'ab cd ef ba',
              {'r': 1, 'b': 3, 's': _fixed(30), ...end},
              [0, 1, 2, 3, 4, 5],
            );
          });

          test('applies to whole lines, $name', () {
            expectVisible(
              'a\rbcdef\rab',
              {'r': 1, 'b': 4, 's': _fixed(50), ...end},
              [0, 1, 2, 3, 4, 5],
            );
          });

          test('follows the random order, $name', () {
            for (var (basis, text) in [
              (1, 'abcdef'),
              (3, 'ab cd ef ba dc fe'),
            ]) {
              var selector = {
                'r': 1,
                'b': basis,
                'rn': 1,
                's': _fixed(50),
                ...end,
              };
              List<Offset> positions(_Json? style) => _characterPositions(
                _composition([
                  _text(text, selector: selector, style: style),
                ], glyphs: glyphs),
                0.5,
              );
              var still = positions(null);
              var moved = positions({'p': _fixedPosition});
              // The range covers whole characters: a character is either moved
              // and hidden, or still and visible.
              var arrived = [
                for (var (i, position) in moved.indexed)
                  if (position == still[i]) i,
              ];
              expect(arrived.length, inExclusiveRange(0, text.length));
              expect(
                arrived,
                isNot([for (var i = 0; i < arrived.length; i++) i]),
              );
              expectVisible(text, selector, arrived);
            }
          });
        }
      });

      test('The settings need a position', () {
        List<Offset> visible(_Json selector) => _characterPositions(
          _composition([
            _text(
              'ab cd\ref ba',
              selector: {'r': 1, ...selector},
              style: {'o': _fixed(0)},
            ),
          ], glyphs: glyphs),
          0.5,
        );

        for (var range in [
          {'s': _fixed(40)},
          {'s': _fixed(20), 'e': _fixed(70)},
        ]) {
          var expected = visible(range);
          expect(expected, isNotEmpty);
          for (var settings in [
            {'b': 3},
            {'b': 4},
            {'rn': 1},
            {'sm': _fixed(0)},
            {'a': _fixed(-50)},
            {'xe': _fixed(100), 'ne': _fixed(100)},
          ]) {
            expect(
              visible({...range, ...settings}),
              expected,
              reason: '$settings',
            );
          }
        }
      });

      group('A start without an end', () {
        List<Offset> visible(
          _Json selector, {
          String text = 'abcd',
          LottieDelegates? delegates,
        }) => _characterPositions(
          _composition([
            _text(text, selector: selector, style: {'o': _fixed(0)}),
          ], glyphs: glyphs),
          0.5,
          delegates: delegates,
        );

        for (var (name, selector, count) in [
          ('percentages', {'r': 1, 's': _fixed(50)}, 2),
          ('indexes', {'r': 2, 's': _fixed(1)}, 1),
          ('from the first character', {'r': 1, 's': _fixed(0)}, 0),
          ('after the last character', {'r': 1, 's': _fixed(100)}, 4),
        ]) {
          test('goes to the last character, $name', () {
            var all = visible({'r': 1, 's': _fixed(0), 'e': _fixed(0)});
            expect(all, hasLength(4));
            expect(visible(selector), all.sublist(0, count));
          });
        }

        test('follows its offset', () {
          var all = visible({'r': 1, 's': _fixed(0), 'e': _fixed(0)});
          expect(
            visible({'r': 1, 's': _fixed(0), 'o': _fixed(-50)}),
            all.sublist(2),
          );
        });

        for (var (name, text, selector, count) in [
          ('on two lines', 'ab\rcd', {'r': 1, 's': _fixed(50)}, 2),
          ('on two lines, by index', 'ab\rcd', {'r': 2, 's': _fixed(3)}, 3),
          ('without the spaces', 'a bc', {'r': 2, 'b': 2, 's': _fixed(2)}, 3),
        ]) {
          test('counts the characters like for a position, $name', () {
            var all = visible({'r': 1, 's': _fixed(100)}, text: text);
            expect(all, hasLength(4));
            expect(visible(selector, text: text), all.sublist(0, count));
          });
        }

        if (!glyphs) {
          test('goes to the last character of a delegate', () {
            var delegates = LottieDelegates(text: (_) => 'abcdefab');
            for (var (start, count) in [(0, 0), (50, 4), (100, 8)]) {
              var selector = {'r': 1, 's': _fixed(start)};
              expect(visible(selector, delegates: delegates), hasLength(count));
            }
          });
        }

        test('An offset alone still applies to the whole text', () {
          expect(visible({'r': 1, 'o': _fixed(50)}), isEmpty);
        });
      });

      group('A range with an end and no position', () {
        int visibleCount(
          _Json selector,
          double progress, {
          String text = 'abcdefabcdef',
        }) => _characterPositions(
          _composition([
            _text(text, selector: selector, style: {'o': _fixed(0)}),
          ], glyphs: glyphs),
          progress,
        ).length;

        test('keeps its timing', () {
          // Rounds the bounds of the keyframes, then the interpolated value.
          var animated = _animated([0.6], [66.6]);
          var counts = <int>{};
          for (var i = 1; i < 200; i += 2) {
            var progress = i / 200;
            var value = (1 + 66 * progress).round();
            var before = [
              for (var c = 0; c < 12; c++)
                if (c / 12 * 100 < value) c,
            ].length;
            counts.add(before);
            expect(
              visibleCount({'r': 1, 's': animated, 'e': _fixed(100)}, progress),
              before,
              reason: 'start at $progress',
            );
            expect(
              visibleCount({'r': 1, 's': _fixed(0), 'e': animated}, progress),
              12 - before,
              reason: 'end at $progress',
            );
            expect(
              visibleCount({
                'r': 1,
                's': _fixed(0),
                'e': _fixed(100),
                'o': animated,
              }, progress),
              before,
              reason: 'offset at $progress',
            );
          }
          expect(counts.length, greaterThan(5));
        });

        for (var (type, from, to, count) in [
          ('cycle', 0, 6, 9),
          ('offset', 0, 6, 3),
          ('offset', -5, 0, 10),
        ]) {
          test("keeps its loopOut('$type') from $from to $to", () {
            var end = {
              'a': 1,
              'k': [
                {
                  't': 0,
                  's': [from],
                  'o': {'x': 0, 'y': 0},
                  'i': {'x': 1, 'y': 1},
                },
                {
                  't': 20,
                  's': [to],
                },
              ],
              'x': "var \$bm_rt;\n\$bm_rt = loopOut('$type');",
            };
            var selector = {'r': 2, 's': _fixed(0), 'e': end};
            // Exactly on the frame 30, as the last frame is 99.99.
            expect(visibleCount(selector, 30 / 99.99), count);
          });
        }

        test('keeps counting the characters on two lines like before', () {
          var selector = {'r': 1, 's': _fixed(50), 'e': _fixed(100)};
          // The line break is counted, and each line of glyphs starts from 0.
          expect(visibleCount(selector, 0.5, text: 'ab\rcd'), glyphs ? 4 : 3);
        });

        test('can have a keyframe without a value', () {
          var start = {
            'a': 1,
            'k': [
              {
                't': 0,
                's': [0],
                'e': [50],
                'o': {'x': 0.5, 'y': 0.5},
                'i': {'x': 0.5, 'y': 0.5},
              },
              {'t': 60},
              {
                't': 100,
                's': [100],
              },
            ],
          };
          var selector = {'r': 1, 's': start, 'e': _fixed(100)};
          expect(visibleCount(selector, 0.5, text: 'abcd'), 2);
        });
      });

      test('A range without a last value stays at its first one', () {
        var value = {
          'a': 1,
          'k': [
            {
              't': 0,
              's': [50],
            },
            {'t': 100},
          ],
        };
        List<Offset> positions(_Json selector, _Json style) =>
            _characterPositions(
              _composition([
                _text('abcd', selector: {'r': 1, ...selector}, style: style),
              ], glyphs: glyphs),
              0.5,
            );

        var still = positions({}, {});
        expect(positions({'s': value}, {'p': _fixedPosition}), [
          ...still.sublist(0, 2),
          for (var position in still.sublist(2)) position + _position,
        ]);
        expect(positions({'e': value}, {'p': _fixedPosition}), [
          for (var position in still.sublist(0, 2)) position + _position,
          ...still.sublist(2),
        ]);
      });

      test('The opacity of a moved text applies to whole characters', () {
        int visibleCount(_Json selector) => _characterPositions(
          _composition([
            _text(
              'abcd',
              selector: {'r': 2, 's': _fixed(0), 'e': _fixed(4), ...selector},
              style: {'p': _fixedPosition, 'o': _fixed(0)},
            ),
          ], glyphs: glyphs),
          0.5,
        ).length;

        expect(visibleCount({'s': _fixed(1.4)}), 1);
        expect(visibleCount({'s': _fixed(1.6)}), 2);
        expect(visibleCount({'e': _fixed(2.4)}), 2);
        expect(visibleCount({'e': _fixed(2.6)}), 1);
        expect(visibleCount({'o': _fixed(0.4)}), 0);
        expect(visibleCount({'o': _fixed(0.6)}), 1);
      });

      if (!glyphs) {
        test('The characters are counted again when the text changes', () {
          LottieDelegates delegates(String text) =>
              LottieDelegates(text: (_) => text);
          var drawable = _drawable(
            _composition([
              _text(
                'abcd',
                selector: {'r': 1, 's': _fixed(50)},
                style: {'p': _fixedPosition, 'o': _fixed(0)},
              ),
            ], glyphs: glyphs),
            0.5,
          );
          for (var (text, count) in [
            ('ab', 1),
            ('abcdef', 3),
            ('', 0),
            ('abcd', 2),
          ]) {
            drawable.delegates = delegates(text);
            var canvas = _CharacterCanvas();
            drawable.draw(canvas, const Rect.fromLTWH(0, 0, _side, _side));
            expect(canvas.positions, hasLength(count), reason: '"$text"');
          }
        });
      }

      test('A null position or basis is ignored', () {
        List<Offset> positions(_Json selector, _Json? style) =>
            _characterPositions(
              _composition([
                _text('ab cd', selector: selector, style: style),
              ], glyphs: glyphs),
              0.5,
            );

        var selector = {'r': 1, 's': _fixed(40)};
        var still = positions(selector, null);
        expect(positions(selector, {'p': null}), still);
        expect(
          positions({...selector, 'b': null}, {'p': _fixedPosition}),
          positions(selector, {'p': _fixedPosition}),
        );
      });

      for (var strokeOverFill in [true, false]) {
        test('The stroke and the fill move, stroke over fill: '
            '$strokeOverFill', () {
          List<Offset> positions(_Json? style) => _characterPositions(
            _composition([
              _text(
                'ab',
                strokeOverFill: strokeOverFill,
                selector: {'r': 1},
                style: style,
              ),
            ], glyphs: glyphs),
            0.5,
          );

          var still = positions(null);
          expect(still, hasLength(4));
          expect(positions({'p': _fixedPosition}), [
            for (var position in still) position + _position,
          ]);
        });
      }

      test('Repaints when only the position is animated', () {
        bool repaints(_Json position) => _drawable(
          _composition([
            _text('ab', selector: {'r': 1}, style: {'p': position}),
          ], glyphs: glyphs),
          0.25,
        ).setProgress(0.5);

        expect(repaints(_fixedPosition), isFalse);
        expect(repaints(_animated([0, 0, 0], [80, 40, 0])), isTrue);
      });

      for (var (name, layers, assets) in _offscreenLayers) {
        test('The moved characters are not cut off $name', () async {
          Future<Uint8List> render(List<_Json> layers, double side) => _render(
            _composition(layers, glyphs: glyphs, assets: assets),
            side,
          );

          for (var side in [100.0, 200.0, 500.0]) {
            var expected = await render([_movedText], side);
            expect(
              expected,
              isNot(await render([_text('ab')], side)),
              reason: 'the text is moved',
            );
            _expectSamePixels(await render(layers, side), expected);
          }
        });
      }
    });
  }

  for (var (name, delegates) in [
    ('textDirection', const LottieDelegates(textDirection: TextDirection.ltr)),
    (
      'textStyleForRange',
      LottieDelegates(textStyleForRange: (text, start, end) => null),
    ),
  ]) {
    group('A paragraph laid out with $name', () {
      Future<Uint8List> render(_Json selector, _Json style) => _render(
        _composition([
          _text('ab\rcd', selector: selector, style: style),
        ], glyphs: true),
        _side,
        delegates: delegates,
      );

      test('stays at its final position', () async {
        var selector = {
          'r': 1,
          's': _animated([0], [100]),
        };
        var still = await render(selector, {});
        expect(still.any((channel) => channel != 0), isTrue);
        expect(await render(selector, {'p': _fixedPosition}), still);
      });

      test('hides whole words and lines', () async {
        for (var basis in [3, 4]) {
          expect(
            await render(
              {'r': 1, 'b': basis, 's': _fixed(10)},
              {'p': _fixedPosition, 'o': _fixed(0)},
            ),
            await render({'r': 1, 's': _fixed(50)}, {'o': _fixed(0)}),
          );
        }
      });

      test('goes to the last character without an end', () async {
        var style = {'o': _fixed(0)};
        var withEnd = await render({
          'r': 1,
          's': _fixed(40),
          'e': _fixed(100),
        }, style);
        expect(withEnd.any((channel) => channel != 0), isTrue);
        // The line break is not counted.
        for (var start in [40, 50]) {
          expect(await render({'r': 1, 's': _fixed(start)}, style), withEnd);
        }
      });
    });
  }

  for (var renderCache in [RenderCache.raster, RenderCache.drawingCommands]) {
    testWidgets('The characters move with $renderCache', (tester) async {
      tester.view
        ..physicalSize = const Size.square(_side)
        ..devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      var composition = _composition([
        _text(
          'ab',
          selector: {
            'r': 1,
            's': _animated([0], [100]),
          },
          style: {'p': _fixedPosition},
        ),
      ], glyphs: true);

      Future<Uint8List> render(double progress, RenderCache? cache) async {
        await tester.pumpWidget(
          RepaintBoundary(
            child: Lottie(
              composition: composition,
              controller: AlwaysStoppedAnimation(progress),
              frameRate: FrameRate.max,
              renderCache: cache,
              fit: BoxFit.contain,
            ),
          ),
        );
        var boundary = tester.renderObject<RenderRepaintBoundary>(
          find.byType(RepaintBoundary).first,
        );
        return (await tester.runAsync(() async {
          var image = await boundary.toImage();
          var pixels = (await image.toByteData())!;
          image.dispose();
          return pixels.buffer.asUint8List();
        }))!;
      }

      var progresses = [0.0, 0.3, 0.8, 1.0];
      var expected = [for (var p in progresses) await render(p, null)];
      expect(expected[1], isNot(expected[0]));
      for (var _ in ['filled', 'read']) {
        for (var (i, p) in progresses.indexed) {
          _expectSamePixels(await render(p, renderCache), expected[i]);
        }
      }
    });
  }
}

/// A text near the top left corner whose characters are all moved.
final _movedText = _text(
  'ab',
  selector: {'r': 1, 's': _fixed(0)},
  style: {'p': _fixedPosition},
);

const _center = <String, Object>{
  'p': {
    'k': [_side / 2, _side / 2],
  },
  'a': {
    'k': [_side / 2, _side / 2],
  },
};

const _solid = <String, Object>{
  'ty': 1,
  'sw': _side,
  'sh': _side,
  'sc': '#000000',
  'ks': _center,
};

/// Each of them draws the text through an offscreen buffer as large as its
/// bounds, and must look like the text alone.
final _offscreenLayers = <(String, List<_Json>, List<_Json>)>[
  (
    'with a blend mode',
    [
      {..._movedText, 'bm': 1},
    ],
    [],
  ),
  (
    'with a mask',
    [
      {
        ..._movedText,
        'masksProperties': [
          {
            'mode': 'a',
            'inv': false,
            'pt': {
              'k': {
                'i': List.filled(4, [0, 0]),
                'o': List.filled(4, [0, 0]),
                'v': [
                  [-_side, -_side],
                  [_side, -_side],
                  [_side, _side],
                  [-_side, _side],
                ],
                'c': true,
              },
            },
            'o': {'k': 100},
          },
        ],
      },
    ],
    [],
  ),
  (
    'with a matte',
    [
      {..._solid, 'td': 1},
      {..._movedText, 'tt': 1},
    ],
    [],
  ),
  (
    'with an effect',
    [
      {
        ..._movedText,
        'ef': [
          {
            'ty': 29,
            'nm': 'Gaussian Blur',
            'mn': 'ADBE Gaussian Blur 2',
            'en': 1,
            'ef': [
              {'ty': 0, 'nm': 'Blurriness', 'v': _fixed(0)},
            ],
          },
        ],
      },
    ],
    [],
  ),
  (
    'in a pre-composition with a blend mode',
    [
      {
        'ty': 0,
        'refId': 'text',
        'w': _side,
        'h': _side,
        'ks': _center,
        'bm': 1,
      },
    ],
    [
      {
        'id': 'text',
        'layers': [
          {'ind': 1, 'ip': 0, 'op': 100, ..._movedText},
        ],
      },
    ],
  ),
];

/// A black text whose first baseline starts at (20, 40), with an animator if it
/// has a [style].
_Json _text(
  String text, {
  int justification = 0,
  double? boxWidth,
  bool? strokeOverFill,
  _Json? selector,
  _Json? style,
}) => {
  'ty': 5,
  'ks': {
    'p': {
      'k': [20, 40],
    },
  },
  't': {
    'd': {
      'k': [
        {
          't': 0,
          's': {
            't': text,
            'f': 'F',
            's': 20,
            'j': justification,
            'tr': 0,
            'lh': 24,
            'ls': 0,
            'fc': [0, 0, 0],
            if (strokeOverFill != null) ...{
              'sc': [1, 0, 0],
              'sw': 2,
              'of': strokeOverFill,
            },
            if (boxWidth != null) ...{
              'sz': [boxWidth, 100],
              'ps': [0, 0],
            },
          },
        },
      ],
    },
    'a': [
      if (style != null) {'s': selector, 'a': style},
    ],
  },
};

LottieComposition _composition(
  List<_Json> layers, {
  required bool glyphs,
  List<_Json> assets = const [],
}) => LottieComposition.parseJsonBytes(
  utf8.encode(
    jsonEncode({
      'v': '5.7.4',
      'fr': 100,
      'ip': 0,
      'op': 100,
      'w': _side,
      'h': _side,
      'fonts': {
        'list': [
          {
            'fName': 'F',
            'fFamily': 'Roboto',
            'fStyle': 'Regular',
            'ascent': 75,
          },
        ],
      },
      'assets': assets,
      'layers': [
        for (var (i, layer) in layers.indexed)
          {'ind': i + 1, 'ip': 0, 'op': 100, ...layer},
      ],
      if (glyphs)
        'chars': [
          for (var MapEntry(key: character, value: width)
              in _glyphWidths.entries)
            {
              'ch': character,
              'size': 20,
              'style': 'Regular',
              'fFamily': 'Roboto',
              'w': width * 5,
              'data': {
                'shapes': [
                  {
                    'ty': 'gr',
                    'it': [
                      {
                        'ty': 'rc',
                        's': {
                          'k': [width * 4, 60],
                        },
                        'p': {
                          'k': [width * 2, -30],
                        },
                        'r': {'k': 0},
                      },
                    ],
                  },
                ],
              },
            },
        ],
    }),
  ),
);

LottieDrawable _drawable(
  LottieComposition composition,
  double progress, {
  LottieDelegates? delegates,
}) => LottieDrawable(composition, frameRate: FrameRate.max)
  ..delegates = delegates
  ..setProgress(progress);

List<Offset> _characterPositions(
  LottieComposition composition,
  double progress, {
  LottieDelegates? delegates,
}) {
  var canvas = _CharacterCanvas();
  _drawable(
    composition,
    progress,
    delegates: delegates,
  ).draw(canvas, const Rect.fromLTWH(0, 0, _side, _side));
  return canvas.positions;
}

/// Collects where the characters are drawn: each of them is a path (a glyph) or
/// a paragraph (a font).
class _CharacterCanvas extends TestRecordingCanvas {
  final positions = <Offset>[];
  final _saved = <Matrix4>[];
  var _transform = Matrix4.identity();

  @override
  void save() {
    super.save();
    _saved.add(_transform.clone());
  }

  @override
  void restore() {
    super.restore();
    _transform = _saved.removeLast();
  }

  @override
  void translate(double dx, double dy) {
    _transform.translateByDouble(dx, dy, 0, 1);
  }

  @override
  void transform(Float64List matrix4) {
    _transform.multiply(Matrix4.fromFloat64List(matrix4));
  }

  @override
  void drawPath(Path path, Paint paint) {
    _add(path.getBounds().bottomLeft);
  }

  @override
  void drawParagraph(ui.Paragraph paragraph, Offset offset) {
    _add(offset);
  }

  void _add(Offset position) {
    positions.add(MatrixUtils.transformPoint(_transform, position));
  }
}

Future<Uint8List> _render(
  LottieComposition composition,
  double side, {
  LottieDelegates? delegates,
}) async {
  var recorder = ui.PictureRecorder();
  _drawable(composition, 0.5, delegates: delegates).draw(
    Canvas(recorder),
    Rect.fromLTWH(0, 0, side, side),
    fit: BoxFit.contain,
  );
  var picture = recorder.endRecording();
  var image = await picture.toImage(side.toInt(), side.toInt());
  var pixels = (await image.toByteData())!;
  image.dispose();
  picture.dispose();
  return pixels.buffer.asUint8List();
}

void _expectSamePixels(Uint8List actual, Uint8List expected) {
  expect(expected.any((channel) => channel != 0), isTrue);
  expect(actual, hasLength(expected.length));
  for (var i = 0; i < expected.length; i++) {
    // The offscreen buffers can round a channel differently.
    if ((actual[i] - expected[i]).abs() > 2) {
      fail('Channel $i is ${actual[i]} instead of ${expected[i]}');
    }
  }
}
