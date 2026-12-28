import 'dart:convert';
import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/rendering.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lottie/lottie.dart';
import 'package:lottie/src/frame_changes.dart';
import 'package:lottie/src/lottie.dart' show debugThrottleAnimationsInTests;

const _a = Rect.fromLTRB(10, 10, 60, 60);
const _b = Rect.fromLTRB(40, 40, 90, 90);
const _c = Rect.fromLTRB(30, 50, 50, 80);
const _inner = Rect.fromLTRB(25, 25, 45, 45);

const _merge = 1, _add = 2, _subtract = 3, _intersect = 4, _exclude = 5;
const _modes = {
  _merge: 'merge',
  _add: 'add',
  _subtract: 'subtract',
  _intersect: 'intersect',
  _exclude: 'exclude intersections',
};

const _red = Color(0xffff0000);
const _transparent = Color(0x00000000);

const _fill =
    '{"ty": "fl", "nm": "Fill", "c": {"a": 0, "k": [1, 0, 0, 1]}, '
    '"o": {"a": 0, "k": 100}, "r": 1}';
const _stroke =
    '{"ty": "st", "c": {"a": 0, "k": [1, 0, 0, 1]}, "o": {"a": 0, "k": 100}, '
    '"w": {"a": 0, "k": 10}, "lc": 1, "lj": 1, "ml": 4}';
const _animatedTrim =
    '{"ty": "tm", "nm": "Trim", "s": {"a": 0, "k": 0}, '
    '"e": {"a": 1, "k": [{"t": 0, "s": [0], "o": {"x": 0, "y": 0}, '
    '"i": {"x": 1, "y": 1}}, {"t": 20, "s": [100]}]}, '
    '"o": {"a": 0, "k": 0}, "m": 1}';
const _repeater =
    '{"ty": "rp", "nm": "Repeater", "c": {"a": 0, "k": 1}, '
    '"o": {"a": 0, "k": 0}, "m": 1, "tr": {"ty": "tr", '
    '"p": {"a": 0, "k": [0, 0]}, "a": {"a": 0, "k": [0, 0]}, '
    '"s": {"a": 0, "k": [100, 100]}, "r": {"a": 0, "k": 0}, '
    '"so": {"a": 0, "k": 100}, "eo": {"a": 0, "k": 100}}}';
const _gradientFill =
    '{"ty": "gf", "nm": "Fill", "o": {"a": 0, "k": 100}, "r": 1, "t": 1, '
    '"s": {"a": 0, "k": [0, 0]}, "e": {"a": 0, "k": [100, 0]}, '
    '"g": {"p": 2, "k": {"a": 0, "k": [0, 1, 0, 0, 1, 1, 0, 0]}}}';

typedef _Region = bool Function(Offset point);

void main() {
  group('the option is applied by', () {
    var shapes = [_rect(_a), _rect(_b), _mergePaths(_intersect), _fill];
    var bytes = _json(shapes);
    for (var (name, build) in <(String, Widget Function(LottieOptions))>[
      (
        'Lottie',
        (options) => Lottie(
          composition: _composition(shapes),
          options: options,
          animate: false,
        ),
      ),
      (
        'Lottie.memory',
        (options) => Lottie.memory(bytes, options: options, animate: false),
      ),
      (
        'LottieBuilder',
        (options) => LottieBuilder(
          lottie: MemoryLottie(bytes),
          options: options,
          animate: false,
        ),
      ),
      (
        'RawLottie',
        (options) =>
            RawLottie(composition: _composition(shapes), options: options),
      ),
    ]) {
      testWidgets(name, (tester) async {
        for (var (enabled, region) in <(bool, _Region)>[
          (false, (p) => _a.contains(p) || _b.contains(p)),
          (true, (p) => _a.contains(p) && _b.contains(p)),
        ]) {
          Lottie.cache.clear();
          await _pump(
            tester,
            KeyedSubtree(
              key: UniqueKey(),
              child: build(LottieOptions(enableMergePaths: enabled)),
            ),
          );
          _expectRegion(await _capture(tester), region, '$enabled');
        }
      });
    }

    testWidgets('RawLottie when it receives its composition', (tester) async {
      for (var composition in [null, _composition(shapes)]) {
        await _pump(
          tester,
          RawLottie(
            composition: composition,
            options: LottieOptions(enableMergePaths: true),
          ),
        );
      }
      _expectRegion(
        await _capture(tester),
        (p) => _a.contains(p) && _b.contains(p),
      );
    });

    test('LottieDrawable', () async {
      bool intersection(Offset p) => _a.contains(p) && _b.contains(p);
      _expectRegion(
        await _render(
          LottieDrawable(_composition(shapes), enableMergePaths: true),
        ),
        intersection,
      );
      _expectRegion(
        await _render(
          LottieDrawable(_composition(shapes))..enableMergePaths = true,
        ),
        intersection,
      );
    });
  });

  group('two shapes that overlap', () {
    for (var (mode, region) in <(int, _Region)>[
      (_merge, (p) => _a.contains(p) || _b.contains(p)),
      (_add, (p) => _a.contains(p) || _b.contains(p)),
      (_subtract, (p) => _a.contains(p) && !_b.contains(p)),
      (_intersect, (p) => _a.contains(p) && _b.contains(p)),
      (_exclude, (p) => _a.contains(p) != _b.contains(p)),
    ]) {
      test(_modes[mode]!, () async {
        await _expectMerged([
          _rect(_a),
          _rect(_b),
          _mergePaths(mode),
          _fill,
        ], region);
        await _expectMerged([
          _group([_rect(_a)]),
          _group([_rect(_b)]),
          _mergePaths(mode),
          _fill,
        ], region);
      });
    }
  });

  group('a shape is cut out of another one that surrounds it', () {
    bool ring(Offset p) => _a.contains(p) && !_inner.contains(p);
    for (var mode in [_subtract, _exclude]) {
      var merged = [_rect(_a), _rect(_inner), _mergePaths(mode)];
      test('${_modes[mode]}, with a fill', () async {
        await _expectMerged([...merged, _fill], ring);
      });

      test('${_modes[mode]}, with a gradient fill', () async {
        await _expectMerged([...merged, _gradientFill], ring);
      });

      test('${_modes[mode]}, with a fill outside of the group', () async {
        await _expectMerged([_group(merged), _fill], ring);
      });

      test('${_modes[mode]}, when they are in a group', () async {
        var shapes = _group([_rect(_a), _rect(_inner)]);
        for (var group in [
          shapes,
          _group([shapes]),
        ]) {
          await _expectMerged([group, _mergePaths(mode), _fill], ring);
        }
      });

      test('${_modes[mode]}, repeated', () async {
        await _expectMerged([...merged, _repeater, _fill], ring);
      });

      test('${_modes[mode]}, then merged again on its own', () async {
        for (var second in [_merge, _add]) {
          await _expectMerged([...merged, _mergePaths(second), _fill], ring);
        }
      });

      test('${_modes[mode]}, with a third shape', () async {
        const other = Rect.fromLTRB(70, 70, 90, 90);
        await _expectMerged([
          _rect(_a),
          _rect(_inner),
          _rect(other),
          _mergePaths(mode),
          _fill,
        ], (p) => ring(p) || mode == _exclude && other.contains(p));
      });

      test('${_modes[mode]}, then merged again', () async {
        for (var first in [
          merged,
          [_group(merged)],
        ]) {
          await _expectMerged([
            ...first,
            _rect(_b),
            _mergePaths(_subtract),
            _fill,
          ], (p) => ring(p) && !_b.contains(p));
        }
      });
    }
  });

  group('three shapes', () {
    for (var (mode, region) in <(int, _Region)>[
      (_subtract, (p) => _a.contains(p) && !_b.contains(p) && !_c.contains(p)),
      (_intersect, (p) => _a.contains(p) && _b.contains(p) && _c.contains(p)),
      (_exclude, (p) => _a.contains(p) ^ _b.contains(p) ^ _c.contains(p)),
    ]) {
      test(_modes[mode]!, () async {
        await _expectMerged([
          _rect(_a),
          _rect(_b),
          _rect(_c),
          _mergePaths(mode),
          _fill,
        ], region);
      });
    }
  });

  test('the opposite paths of a group do not cancel each other', () async {
    await _expectMerged([
      _rect(_a),
      _group([_rect(_b), _rect(_b, reversed: true)]),
      _mergePaths(_intersect),
      _fill,
    ], (p) => _a.contains(p) && _b.contains(p));
  });

  test('a contour that winds twice is not hollow when it is merged', () async {
    const corner = Rect.fromLTRB(10, 70, 30, 90);
    await _expectMerged([
      _spiral,
      _rect(corner),
      _mergePaths(_subtract),
      _fill,
    ], (p) => _isInSpiral(p) && !corner.contains(p));
  });

  group('the modifiers between the shapes and the merge paths apply:', () {
    for (var MapEntry(key: mode, value: name) in _modes.entries) {
      test('trim paths, $name', () async {
        for (var individually in [false, true]) {
          // The right and bottom sides of the rectangle.
          await _expectMerged(
            [
              _rect(_a),
              _trim(end: 50, individually: individually),
              _mergePaths(mode),
              _stroke,
            ],
            (p) =>
                const Rect.fromLTRB(55, 10, 65, 60).contains(p) ||
                const Rect.fromLTRB(10, 55, 65, 65).contains(p),
          );
        }
      });
    }

    test('individual trim paths, over the length of the shapes', () async {
      // The left and top sides of the first one, and the second one.
      await _expectMerged(
        [
          _rect(_a),
          _rect(_inner),
          _trim(start: 36, end: 100, individually: true),
          _mergePaths(_merge),
          _stroke,
        ],
        (p) =>
            const Rect.fromLTRB(5, 5, 15, 60).contains(p) ||
            const Rect.fromLTRB(5, 5, 60, 15).contains(p) ||
            _inner.inflate(5).contains(p) && !_inner.deflate(5).contains(p),
      );
    });

    test('the closest of two individual trim paths', () async {
      await _expectMerged(
        [
          _rect(_a),
          _trim(end: 50, individually: true),
          _trim(end: 100, individually: true),
          _mergePaths(_add),
          _stroke,
        ],
        (p) =>
            const Rect.fromLTRB(55, 10, 65, 60).contains(p) ||
            const Rect.fromLTRB(10, 55, 65, 65).contains(p),
      );
    });

    test('individual trim paths join the shapes in a single one', () async {
      for (var mode in [_subtract, _intersect, _exclude]) {
        for (var (hidden, region) in <(bool, _Region)>[
          (false, _a.contains),
          (
            true,
            mode == _intersect
                ? _inner.contains
                : (p) => _a.contains(p) && !_inner.contains(p),
          ),
        ]) {
          await _expectMerged([
            _rect(_a),
            _rect(_inner),
            _trim(end: 100, individually: true, hidden: hidden),
            _mergePaths(mode),
            _fill,
          ], region);
        }
      }
    });

    test('only to the shapes above them', () async {
      const square = Rect.fromLTRB(40, 40, 92, 92);
      const hole = Rect.fromLTRB(60, 60, 80, 80);
      await _expectMerged([
        _rect(square),
        _trim(end: 50),
        _rect(hole),
        _mergePaths(_subtract),
        _fill,
      ], (p) => square.contains(p) && p.dx + p.dy > 132 && !hole.contains(p));
    });

    test('rounded corners', () async {
      await _expectMerged([
        _rect(_a),
        '{"ty": "rd", "nm": "Round", "r": {"a": 0, "k": 20}}',
        _mergePaths(_add),
        _fill,
      ], RRect.fromRectAndRadius(_a, const Radius.circular(20)).contains);
    });
  });

  group('the trim paths below the merge paths apply to their result:', () {
    Future<List<int>> alphas(int mode, Rect shape, List<String> below) async {
      var pixels = await _render(
        LottieDrawable(
          _composition([_rect(_a), _rect(shape), _mergePaths(mode), ...below]),
          enableMergePaths: true,
        ),
      );
      return [
        for (var i = 3; i < pixels.lengthInBytes; i += 4) pixels.getUint8(i),
      ];
    }

    int sum(Iterable<int> values) => values.fold(0, (a, b) => a + b);

    for (var (mode, shape, outline) in [
      (_merge, _inner, _pathOf(_a)..addRect(_inner)),
      (_add, _b, Path.combine(PathOperation.union, _pathOf(_a), _pathOf(_b))),
      (_subtract, _inner, _pathOf(_a)..addRect(_inner)),
      (_exclude, _inner, _pathOf(_a)..addRect(_inner)),
    ]) {
      test(_modes[mode]!, () async {
        var whole = await alphas(mode, shape, [_stroke]);
        var length = outline.computeMetrics().fold(0.0, (t, m) => t + m.length);
        expect(sum(whole) / 255, closeTo(length * 10, length * 0.1));

        // The trims of a pair draw the opposite parts of the outline.
        for (var (trim, opposite, ratio) in [
          (_trim(end: 25), _trim(end: 75, offset: 90), 0.25),
          (
            _trim(start: 80, end: 30, offset: -180),
            _trim(start: 30, end: 80),
            0.5,
          ),
        ]) {
          var first = await alphas(mode, shape, [trim, _stroke]);
          var last = await alphas(mode, shape, [opposite, _stroke]);
          expect(sum(first) / sum(whole), closeTo(ratio, 0.05), reason: trim);
          expect(sum(last) / sum(whole), closeTo(1 - ratio, 0.05));
          var common = 0;
          for (var i = 0; i < whole.length; i++) {
            if (whole[i] == 0) expect([first[i], last[i]], [0, 0]);
            common += math.min(first[i], last[i]);
          }
          expect(common / sum(whole), lessThan(0.05), reason: trim);
        }
      });
    }

    test('over the length of all the shapes', () async {
      for (var mode in [_merge, _subtract]) {
        var drawn = await alphas(mode, _inner, [_trim(end: 50), _stroke]);
        for (var y = 20; y < 50; y++) {
          expect(sum(drawn.sublist(y * 100 + 20, y * 100 + 50)), 0);
        }
      }
    });

    test('from the closest one to the last one', () async {
      expect(
        await alphas(_add, _b, [
          _trim(end: 50),
          _trim(start: 50, end: 100),
          _stroke,
        ]),
        await alphas(_add, _b, [_trim(start: 25, end: 50), _stroke]),
      );
    });

    test('unless they are hidden', () async {
      expect(
        await alphas(_add, _b, [_trim(end: 50, hidden: true), _stroke]),
        await alphas(_add, _b, [_stroke]),
      );
    });

    test('without a dot when they are empty', () async {
      var roundStroke = _stroke.replaceFirst('"lc": 1', '"lc": 2');
      var drawn = await alphas(_add, _b, [
        _trim(start: 40, end: 40),
        roundStroke,
      ]);
      expect(sum(drawn), 0);
    });

    test('individually, over the length of all the contours', () async {
      for (var mode in [_merge, _subtract, _exclude]) {
        // The contour of the second shape is the end of the outline.
        var drawn = await alphas(mode, _inner, [
          _trim(start: 75, end: 100, individually: true),
          _stroke,
        ]);
        expect(sum(drawn) / 255, closeTo(700, 35), reason: _modes[mode]);
        for (var y = 0; y < 20; y++) {
          expect(sum(drawn.sublist(y * 100, (y + 1) * 100)), 0);
        }
      }
    });

    group('individually,', () {
      var merged = [_rect(_a), _rect(_b), _mergePaths(_merge)];
      for (var (name, shapes) in [
        ('outside of the group', [_group(merged)]),
        (
          'outside of nested groups',
          [
            _group([_group(merged)]),
          ],
        ),
        ('when it is repeated', [...merged, _repeater]),
        (
          'when it is repeated in a group',
          [
            _group([...merged, _repeater]),
          ],
        ),
      ]) {
        test(name, () async {
          await _expectMerged([
            ...shapes,
            _trim(start: 50, end: 100, individually: true),
            _stroke,
          ], (p) => _b.inflate(5).contains(p) && !_b.deflate(5).contains(p));
        });
      }
    });

    test('when they are animated', () {
      var individually = _animatedTrim.replaceFirst('"m": 1', '"m": 2');
      for (var shapes in [
        [_rect(_a), _rect(_b), _mergePaths(_add), _animatedTrim],
        [_rect(_a), _rect(_b), _mergePaths(_add), individually],
        [
          _group([_rect(_a), individually, _rect(_b), _mergePaths(_add)]),
        ],
      ]) {
        var drawable = LottieDrawable(
          _composition([...shapes, _stroke]),
          enableMergePaths: true,
        )..setProgress(0.2);
        expect(drawable.setProgress(0.6), isTrue, reason: '$shapes');
      }
    });
  });

  for (var MapEntry(key: mode, value: name) in _modes.entries) {
    test('a single shape is drawn as it is: $name', () async {
      await _expectMerged([_rect(_a), _mergePaths(mode), _fill], _a.contains);
      await _expectMerged([_spiral, _mergePaths(mode), _fill], _isInSpiral);
      await _expectMerged([
        _path(const [Offset(10, 50), Offset(90, 50)], closed: false),
        _mergePaths(mode),
        _stroke,
      ], const Rect.fromLTRB(10, 45, 90, 55).contains);
    });

    test('merge paths without a shape have no effect: $name', () async {
      await _expectMerged([_mergePaths(mode), _rect(_a), _fill], _a.contains);
    });

    test('hidden merge paths have no effect: $name', () async {
      await _expectMerged([
        _rect(_a),
        _rect(_b),
        _mergePaths(mode, hidden: true),
        _fill,
      ], (p) => _a.contains(p) || _b.contains(p));
    });

    test('hidden shapes are not merged: $name', () async {
      for (var hidden in [
        _rect(_b, hidden: true),
        _rect(_b, reversed: true, hidden: true),
        _group([_rect(_b)], hidden: true),
        _group([_rect(_b, hidden: true)]),
        _ellipse(_b, hidden: true),
        _polygon(_b.center, hidden: true),
      ]) {
        for (var shapes in [
          [_rect(_a), hidden],
          [hidden, _rect(_a)],
        ]) {
          await _expectMerged([
            ...shapes,
            _mergePaths(mode),
            _fill,
          ], _a.contains);
        }
      }
    });
  }

  group('changing the option', () {
    var composition = _composition([
      _group([_rect(_a), _rect(_b), _mergePaths(_subtract)], moves: true),
      _fill,
    ]);
    var delegates = LottieDelegates(
      values: [
        ValueDelegate.transformRotation([
          'Layer',
        ], callback: (info) => 40 * info.overallProgress),
        ValueDelegate.opacity(['**', 'Fill'], value: 60),
      ],
    );

    test('keeps the progress and the delegates of the drawable', () async {
      Future<Uint8List> fresh({required bool enabled}) => _bytes(
        LottieDrawable(
          composition,
          delegates: delegates,
          enableMergePaths: enabled,
        )..setProgress(0.6),
      );
      var off = await fresh(enabled: false);
      var on = await fresh(enabled: true);
      expect(on, isNot(off));

      var drawable = LottieDrawable(composition, delegates: delegates)
        ..setProgress(0.6);
      expect(await _bytes(drawable), off);
      for (var (enabled, expected) in [(true, on), (false, off), (true, on)]) {
        drawable.enableMergePaths = enabled;
        expect(await _bytes(drawable), expected, reason: '$enabled');
      }

      drawable.delegates = null;
      expect(
        await _bytes(drawable),
        await _bytes(
          LottieDrawable(composition, enableMergePaths: true)..setProgress(0.6),
        ),
      );
    });

    for (var (name, renderCache) in [
      ('without a cache', null),
      ('with RenderCache.drawingCommands', RenderCache.drawingCommands),
      ('with RenderCache.raster', RenderCache.raster),
    ]) {
      testWidgets('repaints the widget $name', (tester) async {
        var composition = _composition([
          _rect(_a),
          _rect(_b),
          _mergePaths(_intersect),
          _fill,
        ]);
        for (var enabled in [false, true, false, true]) {
          await _pump(
            tester,
            RawLottie(
              composition: composition,
              options: LottieOptions(enableMergePaths: enabled),
              renderCache: renderCache,
            ),
          );
          _expectRegion(
            await _capture(tester),
            enabled
                ? (p) => _a.contains(p) && _b.contains(p)
                : (p) => _a.contains(p) || _b.contains(p),
            '$enabled',
          );
        }
      });
    }
  });

  group('a composition that only changes with the option', () {
    var individualTrim = _animatedTrim.replaceFirst('"m": 1', '"m": 2');
    var shapes = [_rect(_a), individualTrim, _mergePaths(_add), _fill];

    for (var (name, renderCache) in [
      ('RenderCache.drawingCommands', RenderCache.drawingCommands),
      ('RenderCache.raster', RenderCache.raster),
    ]) {
      testWidgets('is drawn at each progress with $name', (tester) async {
        var composition = _composition(shapes);
        for (var (enabled, progress) in [
          (true, 0.0),
          (false, 0.0),
          (false, 0.95),
          (true, 0.95),
          (true, 0.0),
        ]) {
          await _pump(
            tester,
            RawLottie(
              composition: composition,
              progress: progress,
              options: LottieOptions(enableMergePaths: enabled),
              renderCache: renderCache,
            ),
          );
          expect(
            _pixel(await _capture(tester), 35, 35),
            enabled && progress == 0 ? _transparent : _red,
            reason: '$enabled $progress',
          );
        }
      });
    }

    test('has a record of its changes with the option', () {
      var composition = _composition([_rect(_a), _mergePaths(_add), _fill]);
      var drawable = LottieDrawable(composition, enableMergePaths: true);
      for (var frame = 0; frame <= 20; frame++) {
        drawable.setProgress(frame / 20);
      }
      var changes = FrameChanges.of(composition, enableMergePaths: true);
      expect(changes.nextChangeAfter(0), changes.lastFrame + 1);
      expect(FrameChanges.of(composition).nextChangeAfter(0), 1);
    });

    testWidgets('is played after it was played without the option', (
      tester,
    ) async {
      debugThrottleAnimationsInTests = true;
      addTearDown(() => debugThrottleAnimationsInTests = false);

      var composition = _composition(shapes);
      var drawable = LottieDrawable(composition);
      for (var frame = 0; frame <= 20; frame++) {
        drawable.setProgress(frame / 20);
      }

      await tester.pumpWidget(
        Lottie(
          composition: composition,
          options: LottieOptions(enableMergePaths: true),
        ),
      );
      await tester.pump();
      for (var i = 0; i < 10; i++) {
        await tester.pump(composition.duration ~/ 20);
      }
      expect(
        tester.widget<RawLottie>(find.byType(RawLottie)).progress,
        closeTo(0.5, 0.06),
      );
      await tester.pumpWidget(const SizedBox());
    });
  });

  test('the delegates apply to the merged shapes', () async {
    var moved = _b.shift(const Offset(-20, -20));
    for (var (shape, delegate) in [
      (
        _rect(_b),
        ValueDelegate.position([
          'Layer',
          'Outer',
          'Rectangle',
        ], relative: const Offset(-20, -20)),
      ),
      (
        _group([_rect(_b)]),
        ValueDelegate.transformPosition([
          'Layer',
          'Outer',
          'Group',
        ], value: const Offset(-20, -20)),
      ),
      (
        _group([_rect(_b)]),
        ValueDelegate.position([
          '**',
          'Rectangle',
        ], relative: const Offset(-20, -20)),
      ),
    ]) {
      _expectRegion(
        await _render(
          LottieDrawable(
            _composition([
              _group(name: 'Outer', [
                _rect(_a, name: 'First'),
                shape,
                _mergePaths(_subtract),
                _fill,
              ]),
            ]),
            enableMergePaths: true,
            delegates: LottieDelegates(values: [delegate]),
          ),
        ),
        (p) => _a.contains(p) && !moved.contains(p),
        '${delegate.property} ${delegate.keyPath}',
      );
    }
  });

  testWidgets('RawLottie does not warn when the option is enabled', (
    tester,
  ) async {
    var composition = _composition([_rect(_a), _mergePaths(_add), _fill]);
    await _pump(
      tester,
      RawLottie(
        composition: composition,
        options: LottieOptions(enableMergePaths: true),
      ),
    );
    expect(composition.warnings, isEmpty);
  });

  testWidgets('warns only when the merge paths are ignored', (tester) async {
    var bytes = _json([_rect(_a), _rect(_b), _mergePaths(_intersect), _fill]);
    for (var (enabled, expected) in [
      (true, isEmpty),
      (false, ['Animation contains merge paths but they are disabled.']),
    ]) {
      Lottie.cache.clear();
      var warnings = <String>[];
      await _pump(
        tester,
        Lottie.memory(
          bytes,
          key: UniqueKey(),
          options: LottieOptions(enableMergePaths: enabled),
          animate: false,
          onWarning: warnings.add,
        ),
      );
      expect(warnings, expected, reason: '$enabled');
    }
  });
}

String _rect(
  Rect rect, {
  String name = 'Rectangle',
  bool reversed = false,
  bool hidden = false,
}) {
  if (reversed) {
    return _path([
      rect.topLeft,
      rect.bottomLeft,
      rect.bottomRight,
      rect.topRight,
    ], hidden: hidden);
  }
  return '{"ty": "rc", "nm": "$name", "d": 1, '
      '"s": {"a": 0, "k": [${rect.width}, ${rect.height}]}, '
      '"p": {"a": 0, "k": [${rect.center.dx}, ${rect.center.dy}]}, '
      '"r": {"a": 0, "k": 0}, "hd": $hidden}';
}

String _ellipse(Rect rect, {bool hidden = false}) =>
    '{"ty": "el", "nm": "Ellipse", "d": 1, '
    '"s": {"a": 0, "k": [${rect.width}, ${rect.height}]}, '
    '"p": {"a": 0, "k": [${rect.center.dx}, ${rect.center.dy}]}, '
    '"hd": $hidden}';

String _polygon(Offset center, {bool hidden = false}) =>
    '{"ty": "sr", "nm": "Polygon", "sy": 2, "d": 1, '
    '"pt": {"a": 0, "k": 4}, "r": {"a": 0, "k": 0}, '
    '"p": {"a": 0, "k": [${center.dx}, ${center.dy}]}, '
    '"or": {"a": 0, "k": 25}, "os": {"a": 0, "k": 0}, "hd": $hidden}';

String _trim({
  int start = 0,
  required int end,
  int offset = 0,
  bool individually = false,
  bool hidden = false,
}) =>
    '{"ty": "tm", "nm": "Trim", "s": {"a": 0, "k": $start}, '
    '"e": {"a": 0, "k": $end}, "o": {"a": 0, "k": $offset}, '
    '"m": ${individually ? 2 : 1}, '
    '"hd": $hidden}';

Path _pathOf(Rect rect) => Path()..addRect(rect);

String _path(List<Offset> points, {bool closed = true, bool hidden = false}) {
  var tangents = [for (var _ in points) '[0, 0]'];
  var vertices = [for (var point in points) '[${point.dx}, ${point.dy}]'];
  return '{"ty": "sh", "nm": "Path", "ks": {"a": 0, "k": '
      '{"i": $tangents, "o": $tangents, "v": $vertices, "c": $closed}}, '
      '"hd": $hidden}';
}

/// A contour that winds twice around its center.
final _spiral = _path(const [
  Offset(10, 10),
  Offset(70, 10),
  Offset(70, 70),
  Offset(30, 70),
  Offset(30, 30),
  Offset(90, 30),
  Offset(90, 90),
  Offset(10, 90),
]);

bool _isInSpiral(Offset point) =>
    const Rect.fromLTRB(10, 10, 70, 70).contains(point) ||
    const Rect.fromLTRB(10, 30, 90, 90).contains(point);

String _mergePaths(int mode, {bool hidden = false}) =>
    '{"ty": "mm", "nm": "Merge", "mm": $mode, "hd": $hidden}';

String _group(
  List<String> items, {
  String name = 'Group',
  bool hidden = false,
  bool moves = false,
}) {
  var position = moves
      ? '{"a": 1, "k": [{"t": 0, "s": [0, 0], "o": {"x": 0, "y": 0}, '
            '"i": {"x": 1, "y": 1}}, {"t": 20, "s": [10, 0]}]}'
      : '{"a": 0, "k": [0, 0]}';
  var transform =
      '{"ty": "tr", "p": $position, "a": {"a": 0, "k": [0, 0]}, '
      '"s": {"a": 0, "k": [100, 100]}, "r": {"a": 0, "k": 0}, '
      '"o": {"a": 0, "k": 100}}';
  return '{"ty": "gr", "nm": "$name", "it": ${[...items, transform]}, '
      '"hd": $hidden}';
}

/// A layer of 100x100 with [shapes], over 20 frames.
Uint8List _json(List<String> shapes) => utf8.encode('''
{"v": "5.7.0", "fr": 10, "ip": 0, "op": 20, "w": 100, "h": 100, "layers": [
  {"ty": 4, "nm": "Layer", "ind": 1, "ip": 0, "op": 20, "st": 0, "sr": 1,
   "ks": {"o": {"a": 0, "k": 100}, "p": {"a": 0, "k": [0, 0, 0]},
          "a": {"a": 0, "k": [0, 0, 0]}, "s": {"a": 0, "k": [100, 100, 100]},
          "r": {"a": 0, "k": 0}},
   "shapes": $shapes}
]}''');

LottieComposition _composition(List<String> shapes) =>
    LottieComposition.parseJsonBytes(_json(shapes));

Future<void> _expectMerged(List<String> shapes, _Region region) async {
  _expectRegion(
    await _render(LottieDrawable(_composition(shapes), enableMergePaths: true)),
    region,
    '$shapes',
  );
}

/// Checks that only the points in [region] are drawn, away from the edges.
void _expectRegion(ByteData pixels, _Region region, [String? reason]) {
  for (var y = 2; y < 100; y += 5) {
    for (var x = 2; x < 100; x += 5) {
      var point = Offset(x + 0.5, y + 0.5);
      expect(
        _pixel(pixels, x, y),
        region(point) ? _red : _transparent,
        reason: '$point ${reason ?? ''}',
      );
    }
  }
}

Color _pixel(ByteData pixels, int x, int y) {
  var rgba = pixels.getUint32((y * 100 + x) * 4);
  return Color((rgba >> 8) | (rgba & 0xff) << 24);
}

Future<ByteData> _render(LottieDrawable drawable) async {
  var recorder = ui.PictureRecorder();
  drawable.draw(Canvas(recorder), const Rect.fromLTWH(0, 0, 100, 100));
  var image = await recorder.endRecording().toImage(100, 100);
  return (await image.toByteData())!;
}

Future<Uint8List> _bytes(LottieDrawable drawable) async =>
    (await _render(drawable)).buffer.asUint8List();

const _boundary = Key('boundary');

Future<void> _pump(WidgetTester tester, Widget child) async {
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    Center(
      child: RepaintBoundary(
        key: _boundary,
        child: SizedBox(width: 100, height: 100, child: child),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

Future<ByteData> _capture(WidgetTester tester) async {
  var boundary = tester.renderObject<RenderRepaintBoundary>(
    find.byKey(_boundary),
  );
  return (await tester.runAsync(() async {
    var image = await boundary.toImage();
    return (await image.toByteData())!;
  }))!;
}
