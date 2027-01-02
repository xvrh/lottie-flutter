import 'dart:convert';
import 'dart:math';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/rendering.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lottie/lottie.dart';

const _background = 0xCCCCCC;
const _red = 0xFF0000;
const _blue = 0x0000FF;
const _halfBlue = 0x6666E6;
const _darkGreen = 0x008000;

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('A Fill effect recolors', () {
    for (var (name, layer, expected) in [
      ('a single fill', _shape, {50: _blue, 20: _background}),
      (
        'a fill with a stroke',
        _shapeWith([
          _rect(paints: ['fl', 'st']),
        ]),
        {50: _blue, 29: _blue},
      ),
      ('a text with a stroke', _text, {50: _blue, 20: _blue}),
      ('an image', _image, {40: _blue, 60: _halfBlue, 20: _background}),
      ('a solid', _solid, {50: _blue, 20: _background}),
      ('a pre-composition', _precomp, {50: _blue, 20: _background}),
      (
        'a pre-composition without a size',
        ({List<_Json> ef = const []}) => _precomp(ef: ef, size: 0),
        {50: _blue, 20: _background},
      ),
    ]) {
      test(name, () async {
        var pixels = await _render([
          layer(ef: [_fill()]),
        ]);
        for (var MapEntry(key: x, value: color) in expected.entries) {
          _expectColor(pixels, x, color);
        }
      });
    }

    test('without the alpha of its color', () async {
      var pixels = await _render([
        _shape(
          ef: [
            _fill(color: [0.906, 0.263, 0.278, 0]),
          ],
        ),
      ]);
      _expectColor(pixels, 50, 0xE74347);
    });

    test('when it is disabled', () async {
      var pixels = await _render([
        _shape(ef: [_fill()..['en'] = 0]),
      ]);
      _expectColor(pixels, 50, _blue);
    });

    test('when its parameters have no name', () async {
      var fill = _fill();
      for (var parameter in fill['ef']! as List<_Json>) {
        parameter.remove('nm');
      }
      var pixels = await _render([
        _shape(ef: [fill]),
      ]);
      _expectColor(pixels, 50, _blue);
    });

    test('when its name is translated', () async {
      var pixels = await _render([
        _shape(ef: [_fill()..['nm'] = '塗り']),
      ]);
      _expectColor(pixels, 50, _blue);
    });

    test('when its parameters come before its type', () async {
      var fill = _fill();
      var pixels = await _render([
        _shape(
          ef: [
            {
              for (var key in ['ef', 'nm', 'ty']) key: fill[key],
            },
          ],
        ),
      ]);
      _expectColor(pixels, 50, _blue);
    });
  });

  group('The opacity of a Fill effect', () {
    for (var (opacity, expected) in [
      (0.5, _halfBlue),
      (1.5, _blue),
      (0, _background),
      (-1, _background),
    ]) {
      test('is $opacity', () async {
        for (var shapes in [_oneFill, _twoFills]) {
          var pixels = await _render([
            _shape(
              shapes: shapes,
              ef: [_fill(opacity: opacity)],
            ),
          ]);
          _expectColor(pixels, 50, expected);
        }
      });
    }

    test('multiplies with the other ones, under the last color', () async {
      var pixels = await _render([
        _shape(
          ef: [
            _fill(color: [0, 1, 0, 1], opacity: 0.5),
            _fill(),
          ],
        ),
      ]);
      _expectColor(pixels, 50, _halfBlue);
    });

    test('is clamped before it multiplies', () async {
      var pixels = await _render([
        _shape(ef: [_fill(opacity: 1.5), _fill(opacity: 0.5)]),
      ]);
      _expectColor(pixels, 50, _halfBlue);
    });
  });

  test('An animated Fill effect looks like an animated fill', () async {
    var color = _keyframes([0, 0, 1, 1], [0, 1, 0, 1]);
    var effect = LottieDrawable(
      await _load([
        _shape(
          ef: [
            _fill(color: color, opacity: _keyframes([1], [0])),
          ],
        ),
      ]),
    );
    var fill = LottieDrawable(
      await _load([
        _shape(
          shapes: [
            _rect(color: color, opacity: _keyframes([100], [0])),
          ],
        ),
      ]),
    );
    for (var progress in [0.0, 0.5, 0.9, 1.0, 0.5]) {
      var actual = await _pixels(effect..setProgress(progress));
      var expected = await _pixels(fill..setProgress(progress));
      _expectSame(actual, expected);
    }
  });

  for (var (name, shapes, blueShapes) in [
    ('one fill', _oneFill, [_rect(color: _blueColor)]),
    (
      'two fills',
      _twoFills,
      [
        _rect(width: 30, color: _blueColor),
        _rect(left: 40, width: 30, color: _blueColor),
      ],
    ),
  ]) {
    group('With $name,', () {
      test('a Fill looks the same before and after a blur', () async {
        var before = await _render([
          _shape(shapes: shapes, ef: [_fill(), _blur(20)]),
        ]);
        var after = await _render([
          _shape(shapes: shapes, ef: [_blur(20), _fill()]),
        ]);
        _expectSame(before, after);
        for (var x in [50, 25]) {
          expect(_blueness(before, x), greaterThan(20));
        }
      });

      test('a Fill recolors a shadow only after it', () async {
        for (var (effects, shadow) in [
          ([_fill(), _shadow()], _darkGreen),
          ([_shadow(), _fill()], _blue),
          (
            [
              _fill(color: [0, 1, 1, 1]),
              _shadow(),
              _fill(),
            ],
            _blue,
          ),
        ]) {
          var pixels = await _render([_shape(shapes: shapes, ef: effects)]);
          _expectColor(pixels, 40, _blue);
          _expectColor(pixels, 80, shadow);
        }
      });

      test('a shadow fades with the Fill before it', () async {
        var pixels = await _render([
          _shape(shapes: shapes, ef: [_fill(opacity: 0.5), _shadow()]),
        ]);
        _expectColor(pixels, 40, _halfBlue);
        _expectColor(pixels, 80, 0x66A666);
      });

      for (var (order, effects, reference) in [
        (
          'Fill, blur, shadow',
          [_fill(), _blur(10), _shadow()],
          [_blur(10), _shadow()],
        ),
        (
          'blur, shadow, Fill',
          [_blur(10), _shadow(), _fill()],
          [_blur(10), _shadow(color: _blueColor)],
        ),
        (
          'Fill, shadow, blur',
          [_fill(), _shadow(), _blur(10)],
          [_shadow(), _blur(10)],
        ),
        (
          'shadow, blur, Fill',
          [_shadow(), _blur(10), _fill()],
          [_shadow(color: _blueColor), _blur(10)],
        ),
      ]) {
        test('the effects are $order', () async {
          var actual = await _render([_shape(shapes: shapes, ef: effects)]);
          var expected = await _render([
            _shape(shapes: blueShapes, ef: reference),
          ]);
          _expectSame(actual, expected);
        });
      }
    });
  }

  group('A translucent Fill effect is applied once', () {
    for (var (name, masks, visible, hidden) in [
      ('an added mask', [_mask('a')], 40, 60),
      ('an inverted added mask', [_mask('a', inverted: true)], 60, 40),
      ('a subtracted mask', [_mask('s')], 60, 40),
      ('an inverted subtracted mask', [_mask('s', inverted: true)], 40, 60),
      ('an intersected mask', [_fullMask, _mask('i')], 40, 60),
      (
        'an inverted intersected mask',
        [_fullMask, _mask('i', inverted: true)],
        60,
        40,
      ),
    ]) {
      test('with $name', () async {
        var drawable = LottieDrawable(
          await _load([
            _shape(
              ef: [_fill(opacity: 0.5)],
              extra: {'masksProperties': masks},
            ),
          ]),
        );
        var first = await _pixels(drawable);
        _expectColor(first, visible, _halfBlue);
        _expectColor(first, hidden, _background);
        expect(
          (await _pixels(drawable)).buffer.asUint8List(),
          first.buffer.asUint8List(),
        );
      });
    }

    for (var (name, type, visible, hidden) in [
      ('a matte', 1, 40, 60),
      ('an inverted matte', 2, 60, 40),
    ]) {
      test('with $name', () async {
        var pixels = await _render([
          _shape(shapes: [_rect(width: 20)], extra: {'td': 1}),
          _shape(ef: [_fill(opacity: 0.5)], extra: {'tt': type}),
        ]);
        _expectColor(pixels, visible, _halfBlue);
        _expectColor(pixels, hidden, _background);
      });
    }

    for (var (name, type, outside) in [
      ('a matte', 1, _background),
      ('an inverted matte', 2, _red),
    ]) {
      test('in $name', () async {
        var pixels = await _render([
          _shape(
            shapes: [_rect(width: 20)],
            ef: [_fill(opacity: 0.5)],
            extra: {'td': 1},
          ),
          _shape(extra: {'tt': type}),
        ]);
        _expectColor(pixels, 40, 0xE66666);
        _expectColor(pixels, 60, outside);
      });
    }
  });

  test('A Fill effect applies before the blend mode', () async {
    var pixels = await _render([
      _shape(
        ef: [_fill(color: _cyanColor)],
        extra: {'bm': 1},
      ),
      _yellowBackground,
    ]);
    _expectColor(pixels, 50, 0x00FF00);
  });

  group('The opacity of the layer applies after a Fill effect', () {
    for (var (name, masks) in [
      ('without a mask', null),
      ('with an added mask', [_fullMask]),
      (
        'with an inverted mask',
        [_mask('a', inverted: true, left: 0, width: 9)],
      ),
    ]) {
      test(name, () async {
        var pixels = await _render([
          _shape(
            shapes: _twoFills,
            ef: [_fill()],
            opacity: 50,
            extra: {'masksProperties': ?masks},
          ),
        ]);
        _expectColor(pixels, 35, _halfBlue);
        _expectColor(pixels, 50, _halfBlue);
      });
    }

    test('but not the one of the layers of a pre-composition', () async {
      var pixels = await _render(
        [
          _precomp(ef: [_fill()]),
        ],
        precomp: [
          _shape(shapes: [_rect(width: 30)], opacity: 50),
          _shape(shapes: [_rect(left: 40, width: 30)], opacity: 50),
        ],
      );
      _expectColor(pixels, 35, _halfBlue);
      _expectColor(pixels, 50, 0x3232F2);
    });
  });

  group('A Fill effect keeps the halo of a blur in a pre-composition', () {
    for (var (name, effects, hasMatte) in [
      ('alone', [_fill()], false),
      ('with a shadow', [_fill(), _shadow(direction: 270)], false),
      ('with a shadow and a matte', [_fill(), _shadow(direction: 270)], true),
    ]) {
      test(name, () async {
        var pixels = await _render(
          [
            if (hasMatte)
              _shape(
                shapes: [_rect(left: 0, top: 0, width: 100, height: 100)],
                extra: {'td': 1},
              ),
            _precomp(ef: effects, extra: {if (hasMatte) 'tt': 1}),
          ],
          precomp: [
            _shape(ef: [_blur(40)]),
          ],
        );
        expect(_blueness(pixels, 75), greaterThan(20));
      });
    }
  });

  group('With a shadow, a Fill effect keeps its place', () {
    for (var (name, above, extra) in [
      (
        'under a mask',
        <_Json>[],
        {
          'masksProperties': [_fullMask],
        },
      ),
      (
        'under a matte',
        [
          _shape(
            shapes: [_rect(left: 0, top: 0, width: 100, height: 100)],
            extra: {'td': 1},
          ),
        ],
        {'tt': 1},
      ),
    ]) {
      test(name, () async {
        for (var (effects, shadow) in [
          ([_fill(), _shadow()], _darkGreen),
          ([_shadow(), _fill()], _blue),
        ]) {
          var pixels = await _render([
            ...above,
            _shape(ef: effects, extra: extra),
          ]);
          _expectColor(pixels, 40, _blue);
          _expectColor(pixels, 80, shadow);
        }
      });
    }

    test('with a blend mode', () async {
      var fill = _fill(color: _cyanColor);
      for (var (effects, shadow) in [
        ([fill, _shadow()], _darkGreen),
        ([_shadow(), fill], 0x00FF00),
      ]) {
        var pixels = await _render([
          _shape(ef: effects, extra: {'bm': 1}),
          _yellowBackground,
        ]);
        _expectColor(pixels, 40, 0x00FF00);
        _expectColor(pixels, 80, shadow);
      }
    });
  });

  group('The offscreen buffers of a layer with a Fill effect:', () {
    Future<int> buffers(List<_Json> layers) async {
      var canvas = _BufferCountingCanvas();
      LottieDrawable(await _load(layers))
          .draw(canvas, const Rect.fromLTWH(0, 0, 100, 100));
      return canvas.buffers;
    }

    for (var (name, layer, alone, blurred) in [
      ('a single fill', _shape, 0, 0),
      ('a solid', _solid, 0, 1),
      ('an image', _image, 0, 1),
      ('two fills', _shapeWith(_twoFills), 1, 1),
      (
        'a stroke',
        _shapeWith([
          _rect(paints: ['st']),
        ]),
        1,
        1,
      ),
      (
        'a gradient',
        _shapeWith([
          _rect(paints: ['gf']),
        ]),
        1,
        1,
      ),
      ('a text', _text, 1, 1),
      ('a pre-composition', _precomp, 1, 1),
    ]) {
      test(name, () async {
        var ef = [_fill()];
        var mask = {
          'masksProperties': [_mask('a')],
        };
        for (var (layers, expected) in [
          ([layer(ef: ef)], alone),
          ([layer(ef: ef, opacity: 50)], alone),
          ([layer(ef: ef, extra: mask)], 2),
          (
            [
              _shape(extra: {'td': 1}),
              layer(ef: ef, extra: {'tt': 1}),
            ],
            2,
          ),
          (
            [
              layer(ef: ef, extra: {'bm': 1}),
            ],
            1,
          ),
          (
            [
              layer(ef: [_fill(), _blur(20)]),
            ],
            blurred,
          ),
        ]) {
          expect(await buffers(layers), expected);
        }

        for (var opacity in [100, 50]) {
          Future<int> withEffects(List<_Json> effects) =>
              buffers([layer(ef: effects, opacity: opacity)]);

          var shadow = await withEffects([_shadow()]);
          for (var (effects, added) in [
            ([_fill(), _shadow()], 1),
            ([_shadow(), _fill()], 1),
            ([_fill(), _shadow(), _fill()], 2),
          ]) {
            expect(
              await withEffects(effects),
              lessThanOrEqualTo(shadow + added),
            );
          }
        }
      });
    }
  });

  group('A Fill effect that can not be read is ignored:', () {
    for (var (name, effect) in [
      (
        'missing parameters',
        _fill()..update('ef', (ef) => (ef! as List).sublist(0, 6)),
      ),
      ('no parameters', _fill()..remove('ef')),
      ('null parameters', _fill()..['ef'] = null),
      ('parameters that are not a list', _fill()..['ef'] = {'v': 1}),
      ('parameters that are not objects', _fill()..['ef'] = List.filled(7, 1)),
      ('a parameter without a value', _fillOf(#missing, _value(1))),
      ('a null color', _fillOf(null, _value(1))),
      ('a null color value', _fillOf(_value(null), _value(1))),
      ('a color expression', _fillOf('wiggle()', _value(1))),
      ('a color of two numbers', _fill(color: [0, 1])),
      ('a color of one number', _fill(color: 0)),
      ('a color that is a string', _fill(color: '#0000ff')),
      ('a null opacity', _fillOf(_value(_blueColor), null)),
      ('a null opacity value', _fill(opacity: null)),
      ('an opacity expression', _fillOf(_value(_blueColor), 'wiggle()')),
      ('an opacity that is a boolean', _fill(opacity: true)),
      (
        'color keyframes without a value',
        _fill(
          color: [
            {'t': 0},
            {'t': 60},
          ],
        ),
      ),
      (
        'opacity keyframes without a value',
        _fill(
          opacity: [
            {'t': 0},
            {
              't': 30,
              's': [1],
            },
            {'t': 60},
          ],
        ),
      ),
    ]) {
      test(name, () async {
        for (var (effects, expected) in [
          ([effect], _red),
          ([effect, _fill()], _blue),
          ([_fill(), effect], _blue),
        ]) {
          var drawable = LottieDrawable(await _load([_shape(ef: effects)]));
          for (var progress in [0.0, 0.75]) {
            var pixels = await _pixels(drawable..setProgress(progress));
            _expectColor(pixels, 50, expected);
          }
        }
      });
    }
  });

  group('An animation loads when a Fill effect has invalid UTF-8', () {
    _Json color(String key) => {'k': _blueColor, key: _invalidText};

    for (var bytes in const [
      [0x93, 0x68, 0x82, 0xE8],
      [0xE5, 0xA1],
      [0xED, 0xA0, 0x80],
    ]) {
      for (var (name, parameters, expected) in [
        (
          'the names of its parameters',
          [
            for (var parameter in _fill()['ef']! as List<_Json>)
              {...parameter, 'nm': _invalidText},
          ],
          _blue,
        ),
        ('an expression', _fillOf(color('x'), _value(1))['ef'], _red),
        ('the id of a slot', _fillOf(color('sid'), _value(1))['ef'], _red),
      ]) {
        test('in $name: $bytes', () async {
          var pixels = await _pixels(
            LottieDrawable(
              await _load([
                _shape(ef: [_fill()..['ef'] = parameters, _shadow()]),
                _yellowBackground,
              ], invalidText: bytes),
            ),
          );
          _expectColor(pixels, 50, expected);
          _expectColor(pixels, 80, _darkGreen);
          _expectColor(pixels, 10, 0xFFFF00);
        });
      }
    }
  });

  group('The warning about the unsupported effects', () {
    Future<List<String>> found(List<_Json> effects) async {
      var composition = await _load([_shape(ef: effects)]);
      return [
        for (var warning in composition.warnings)
          if (warning.split('Found: ') case [_, var names]) names,
      ];
    }

    for (var nameFirst in [false, true]) {
      _Json ordered(_Json effect) =>
          nameFirst ? {'nm': effect['nm'], ...effect} : effect;

      var fill = ordered(_fill());
      var stroke = ordered(_strokeEffect('Stroke'));

      test('does not list a Fill (name first: $nameFirst)', () async {
        expect(await found([fill]), isEmpty);
        expect(await found([fill, stroke]), ['[Stroke]']);
      });

      test('lists the other names as without a Fill '
          '(name first: $nameFirst)', () async {
        var blur = ordered(_blur(20));
        expect(await found([blur, fill, stroke]), [
          if (nameFirst) '[Gaussian Blur, Stroke]' else '[Stroke]',
        ]);
      });

      test(
        'lists another effect named Fill (name first: $nameFirst)',
        () async {
          expect(await found([ordered(_strokeEffect('Fill')), fill]), [
            '[Fill]',
          ]);
        },
      );
    }
  });

  group('A delegate', () {
    const green = Color(0xFF00FF00);
    const greenFilter = ColorFilter.mode(green, BlendMode.srcIn);
    const fillPath = ['Shape', 'Group', 'Fill'];

    for (var (name, layer, delegate) in [
      (
        'of the color of a fill',
        _shape,
        ValueDelegate.color(fillPath, value: green),
      ),
      (
        'of the color filter of a fill',
        _shape,
        ValueDelegate.colorFilter(fillPath, value: greenFilter),
      ),
      (
        'of the color of a solid',
        _solid,
        ValueDelegate.color(const ['Solid'], value: green),
      ),
      (
        'of the color filter of a solid',
        _solid,
        ValueDelegate.colorFilter(const ['Solid'], value: greenFilter),
      ),
      (
        'of the color filter of an image',
        _image,
        ValueDelegate.colorFilter(const ['Image'], value: greenFilter),
      ),
    ]) {
      test('$name is under a Fill effect', () async {
        var drawable = LottieDrawable(
          await _load([
            layer(ef: [_fill()]),
          ]),
          delegates: LottieDelegates(values: [delegate]),
        );
        _expectColor(await _pixels(drawable), 40, _blue);
      });
    }

    test('of the opacity of a fill still applies', () async {
      var drawable = LottieDrawable(
        await _load([
          _shape(ef: [_fill()]),
        ]),
        delegates: LottieDelegates(
          values: [ValueDelegate.opacity(fillPath, value: 50)],
        ),
      );
      _expectColor(await _pixels(drawable), 50, _halfBlue);
    });

    test('of a blur added later does not apply a Fill twice', () async {
      var drawable = LottieDrawable(
        await _load([
          _solid(ef: [_fill(opacity: 0.5)]),
        ]),
      );
      _expectColor(await _pixels(drawable), 50, _halfBlue);
      drawable.delegates = LottieDelegates(
        values: [
          ValueDelegate.blurRadius(const ['Solid'], value: 5),
        ],
      );
      _expectColor(await _pixels(drawable), 50, _halfBlue);
    });

    for (var (name, effects) in [
      ('no shadow', [_fill()]),
      (
        'an incomplete shadow',
        [_shadow()..update('ef', (ef) => (ef! as List).sublist(0, 3)), _fill()],
      ),
    ]) {
      test('of a shadow comes after a Fill when the file has $name', () async {
        var drawable = LottieDrawable(await _load([_shape(ef: effects)]))
          ..delegates = LottieDelegates(
            values: [
              ValueDelegate.dropShadow(
                const ['Shape'],
                value: const DropShadow(
                  color: Color(0xFF008000),
                  direction: 90,
                  distance: 30,
                  radius: 0,
                ),
              ),
            ],
          );
        var pixels = await _pixels(drawable);
        _expectColor(pixels, 40, _blue);
        _expectColor(pixels, 80, _darkGreen);

        pixels = await _pixels(drawable..delegates = null);
        _expectColor(pixels, 40, _blue);
        _expectColor(pixels, 80, _background);
      });
    }
  });

  for (var (name, effect) in [
    ('color', _fill(color: _keyframes([0, 0, 1, 1], [0, 1, 0, 1]))),
    ('opacity', _fill(opacity: _keyframes([1], [0]))),
  ]) {
    testWidgets(
      'The $name of a Fill effect is animated with each RenderCache',
      (tester) async {
        tester.view.physicalSize = const Size(100, 100);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.reset);
        var composition = (await tester.runAsync(
          () => _load([
            _shape(ef: [effect]),
          ]),
        ))!;
        const frames = [0.0, 0.25, 0.5, 0.75];

        var drawable = LottieDrawable(composition)..setProgress(frames.first);
        for (var progress in frames.skip(1)) {
          expect(drawable.setProgress(progress), isTrue);
        }

        Future<List<ByteData>> play(RenderCache? renderCache) async {
          var results = <ByteData>[];
          for (var progress in [...frames, ...frames]) {
            await tester.pumpWidget(
              RepaintBoundary(
                key: const Key('capture'),
                child: ColoredBox(
                  color: const Color(0xFF000000 | _background),
                  child: RawLottie(
                    composition: composition,
                    progress: progress,
                    renderCache: renderCache,
                  ),
                ),
              ),
            );
            var boundary = tester.renderObject<RenderRepaintBoundary>(
              find.byKey(const Key('capture')),
            );
            results.add(
              (await tester.runAsync(() async {
                var image = await boundary.toImage();
                return (await image.toByteData())!;
              }))!,
            );
          }
          return results;
        }

        var expected = await play(null);
        for (var i = 1; i < frames.length; i++) {
          expect(
            _largestDifference(expected[i - 1], expected[i]),
            greaterThan(20),
          );
        }
        for (var renderCache in [
          RenderCache.raster,
          RenderCache.drawingCommands,
        ]) {
          var actual = await play(renderCache);
          for (var i = 0; i < expected.length; i++) {
            _expectSame(actual[i], expected[i]);
          }
        }
      },
    );
  }

  test('A constant Fill effect does not change between the frames', () async {
    var drawable = LottieDrawable(
      await _load([
        _shape(ef: [_fill()]),
      ]),
    )..setProgress(0);
    expect(drawable.setProgress(0.5), isFalse);
  });
}

class _BufferCountingCanvas extends TestRecordingCanvas {
  int get buffers =>
      invocations.where((i) => i.invocation.memberName == #saveLayer).length;

  @override
  Rect getLocalClipBounds() => const Rect.fromLTWH(0, 0, 100, 100);
}

Future<ByteData> _render(List<_Json> layers, {List<_Json>? precomp}) async =>
    _pixels(LottieDrawable(await _load(layers, precomp: precomp)));

Future<ByteData> _pixels(LottieDrawable drawable) async {
  var image = await _picture((canvas) {
    canvas.drawColor(const Color(0xFF000000 | _background), BlendMode.src);
    drawable.draw(canvas, const Rect.fromLTWH(0, 0, 100, 100));
  }).toImage(100, 100);
  return (await image.toByteData())!;
}

ui.Picture _picture(void Function(Canvas canvas) draw) {
  var recorder = ui.PictureRecorder();
  draw(Canvas(recorder));
  return recorder.endRecording();
}

/// The pixel at [x], half way down the animation.
List<int> _pixel(ByteData pixels, int x) => [
  for (var i = 0; i < 3; i++) pixels.getUint8((50 * 100 + x) * 4 + i),
];

int _blueness(ByteData pixels, int x) {
  var [red, _, blue] = _pixel(pixels, x);
  return blue - red;
}

void _expectColor(ByteData pixels, int x, int color) {
  expect(_pixel(pixels, x), [
    for (var shift in [16, 8, 0]) closeTo(color >> shift & 0xFF, 2),
  ], reason: 'at x = $x');
}

void _expectSame(ByteData actual, ByteData expected) {
  expect(_largestDifference(actual, expected), lessThanOrEqualTo(2));
}

int _largestDifference(ByteData a, ByteData b) {
  var largest = 0;
  for (var i = 0; i < a.lengthInBytes; i++) {
    largest = max(largest, (a.getUint8(i) - b.getUint8(i)).abs());
  }
  return largest;
}

typedef _Json = Map<String, Object?>;

/// A text that [_load] replaces with bytes that are not UTF-8.
const _invalidText = 'INVALID';

Future<LottieComposition> _load(
  List<_Json> layers, {
  List<_Json>? precomp,
  List<int> invalidText = const [],
}) async {
  var [start, ...rest] = jsonEncode({
    'v': '5.7.4',
    'fr': 60,
    'ip': 0,
    'op': 60,
    'w': 100,
    'h': 100,
    'fonts': {
      'list': [
        {'fName': 'Test', 'fFamily': 'Test', 'fStyle': 'Regular', 'ascent': 75},
      ],
    },
    'assets': [
      {
        'id': 'precomp',
        'layers': precomp ?? [_shape()],
      },
      {'id': 'image', 'w': 40, 'h': 40, 'u': '', 'p': 'image.png'},
    ],
    'layers': layers,
  }).split(_invalidText);
  var composition = await LottieComposition.fromBytes([
    ...utf8.encode(start),
    for (var part in rest) ...[...invalidText, ...utf8.encode(part)],
  ]);
  // Its right half is translucent.
  composition.images['image']!.loadedImage = await _picture(
    (canvas) => canvas
      ..drawRect(
        const Rect.fromLTWH(0, 0, 20, 40),
        Paint()..color = const Color(0xFFFF0000),
      )
      ..drawRect(
        const Rect.fromLTWH(20, 0, 20, 40),
        Paint()..color = const Color(0x80FF0000),
      ),
  ).toImage(40, 40);
  return composition;
}

const _redColor = [1, 0, 0, 1];
const _blueColor = [0, 0, 1, 1];
const _cyanColor = [0, 1, 1, 1];

_Json _value(Object? value) => {'k': value};

List<_Json> _keyframes(List<num> from, List<num> to) => [
  {
    't': 0,
    's': from,
    'o': {'x': 0, 'y': 0},
    'i': {'x': 1, 'y': 1},
  },
  {'t': 60, 's': to},
];

_Json _fill({Object? color = _blueColor, Object? opacity = 1}) =>
    _fillOf(_value(color), _value(opacity));

_Json _fillOf(Object? color, Object? opacity) => {
  'ty': 21,
  'nm': 'Fill',
  'en': 1,
  'ef': [
    for (var (type, name, value) in [
      (10, 'Fill Mask', _value(0)),
      (7, 'All Masks', _value(0)),
      (2, 'Color', color),
      (7, 'Invert', _value(0)),
      (0, 'Horizontal Feather', _value(0)),
      (0, 'Vertical Feather', _value(0)),
      (0, 'Opacity', opacity),
    ])
      <String, Object?>{
        'ty': type,
        'nm': name,
        if (value != #missing) 'v': value,
      },
  ],
};

_Json _blur(num blurriness) => {
  'ty': 29,
  'nm': 'Gaussian Blur',
  'ef': [
    {'ty': 0, 'nm': 'Blurriness', 'v': _value(blurriness)},
  ],
};

/// Shows on the right of the content, from 70 to 100.
_Json _shadow({List<num> color = const [0, 0.5, 0, 1], num direction = 90}) => {
  'ty': 25,
  'nm': 'Drop Shadow',
  'ef': [
    {'ty': 2, 'nm': 'Shadow Color', 'v': _value(color)},
    {'ty': 0, 'nm': 'Opacity', 'v': _value(255)},
    {'ty': 1, 'nm': 'Direction', 'v': _value(direction)},
    {'ty': 0, 'nm': 'Distance', 'v': _value(30)},
    {'ty': 0, 'nm': 'Softness', 'v': _value(0)},
  ],
};

_Json _strokeEffect(String name) => {'ty': 22, 'nm': name, 'ef': <_Json>[]};

final _Json _fullMask = _mask('a', left: 0, width: 100);

_Json _mask(
  String mode, {
  bool inverted = false,
  num left = 20,
  num width = 30,
}) {
  var flat = List.filled(4, [0, 0]);
  return {
    'mode': mode,
    'inv': inverted,
    'o': _value(100),
    'pt': _value({
      'c': true,
      'i': flat,
      'o': flat,
      'v': [
        [left, 0],
        [left + width, 0],
        [left + width, 100],
        [left, 100],
      ],
    }),
  };
}

_Json _layer(
  int type,
  String name, {
  required List<_Json> ef,
  num opacity = 100,
  List<num> position = const [0, 0],
  _Json extra = const {},
}) => {
  'ty': type,
  'nm': name,
  'ip': 0,
  'op': 60,
  'st': 0,
  'ks': {'o': _value(opacity), 'p': _value(position)},
  'ef': ef,
  ...extra,
};

final _oneFill = [_rect()];

/// The same area as [_oneFill], with an overlap.
final _twoFills = [_rect(width: 30), _rect(left: 40, width: 30)];

_Json _shape({
  List<_Json>? shapes,
  List<_Json> ef = const [],
  num opacity = 100,
  _Json extra = const {},
}) => _layer(
  4,
  'Shape',
  ef: ef,
  opacity: opacity,
  extra: {'shapes': shapes ?? _oneFill, ...extra},
);

_Json Function({List<_Json> ef, num opacity, _Json extra}) _shapeWith(
  List<_Json> shapes,
) =>
    ({ef = const [], opacity = 100, extra = const {}}) =>
        _shape(shapes: shapes, ef: ef, opacity: opacity, extra: extra);

_Json _rect({
  num left = 30,
  num top = 30,
  num width = 40,
  num height = 40,
  List<String> paints = const ['fl'],
  Object color = _redColor,
  Object opacity = 100,
}) => {
  'ty': 'gr',
  'nm': 'Group',
  'it': [
    {
      'ty': 'rc',
      'nm': 'Rect',
      'd': 1,
      'p': _value([left + width / 2, top + height / 2]),
      's': _value([width, height]),
      'r': _value(0),
    },
    for (var paint in paints)
      {
        'ty': paint,
        ...switch (paint) {
          'fl' => {'nm': 'Fill', 'c': _value(color)},
          'st' => {
            'nm': 'Stroke',
            'c': _value([0, 1, 0, 1]),
            'w': _value(10),
            'lc': 1,
            'lj': 1,
          },
          _ => {
            'nm': 'Gradient',
            't': 1,
            'g': {
              'p': 2,
              'k': _value([0, 1, 0, 0, 1, 0, 1, 0]),
            },
            's': _value([left, top]),
            'e': _value([left + width, top]),
          },
        },
        'o': _value(opacity),
      },
  ],
};

/// A square from 25 to 75, with a green stroke around it.
_Json _text({
  List<_Json> ef = const [],
  num opacity = 100,
  _Json extra = const {},
}) => _layer(
  5,
  'Text',
  ef: ef,
  opacity: opacity,
  position: [25, 75],
  extra: {
    't': {
      'd': _value([
        {
          't': 0,
          's': {
            's': 50,
            'f': 'Test',
            't': 'H',
            'j': 0,
            'tr': 0,
            'lh': 50,
            'ls': 0,
            'fc': [1, 0, 0],
            'sc': [0, 1, 0],
            'sw': 20,
          },
        },
      ]),
      'a': <_Json>[],
    },
    ...extra,
  },
);

_Json _solid({
  List<_Json> ef = const [],
  num opacity = 100,
  _Json extra = const {},
}) => _layer(
  1,
  'Solid',
  ef: ef,
  opacity: opacity,
  position: [30, 30],
  extra: {'sw': 40, 'sh': 40, 'sc': '#ff0000', ...extra},
);

final _Json _yellowBackground = _layer(
  1,
  'Background',
  ef: [],
  extra: {'sw': 100, 'sh': 100, 'sc': '#ffff00'},
);

_Json _image({
  List<_Json> ef = const [],
  num opacity = 100,
  _Json extra = const {},
}) => _layer(
  2,
  'Image',
  ef: ef,
  opacity: opacity,
  position: [30, 30],
  extra: {'refId': 'image', ...extra},
);

_Json _precomp({
  List<_Json> ef = const [],
  num opacity = 100,
  int size = 100,
  _Json extra = const {},
}) => _layer(
  0,
  'Precomp',
  ef: ef,
  opacity: opacity,
  extra: {'refId': 'precomp', 'w': size, 'h': size, ...extra},
);
