@TestOn('vm')
library;

import 'dart:convert';
import 'dart:developer';
import 'dart:typed_data';

import 'package:flutter/animation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lottie/lottie.dart';
import 'package:lottie/src/parser/keyframe_parser.dart';

// One layer whose opacity goes from 0 to 100 over 10 frames. Each [id] has its
// own easing.
Uint8List _fade(int id) => utf8.encode(
  jsonEncode({
    'v': '5.7.0',
    'fr': 10,
    'ip': 0,
    'op': 10,
    'w': 10,
    'h': 10,
    'layers': [
      {
        'ty': 3,
        'ind': 1,
        'ip': 0,
        'op': 10,
        'st': 0,
        'ks': {
          'o': {
            'a': 1,
            'k': [
              {
                't': 0,
                's': [0],
                'e': [100],
                'o': {
                  'x': [0.5],
                  'y': [id / 1000],
                },
                'i': {
                  'x': [0.5],
                  'y': [1],
                },
              },
              {
                't': 10,
                's': [100],
              },
            ],
          },
        },
      },
    ],
  }),
);

Curve _curveOf(LottieComposition composition) =>
    composition.layers.first.transform.opacity!.keyframes.first.interpolator!;

// Not inlined, so that no local of the caller keeps the composition alive.
@pragma('vm:never-inline')
WeakReference<Curve> _parseAndDrop(int id) =>
    WeakReference(_curveOf(LottieComposition.parseJsonBytes(_fade(id))));

// Allocates until the VM reports that everything unreachable before the call
// has been collected. Synchronous: no finalizer runs meanwhile.
void _collectGarbage() {
  var target = reachabilityBarrier + 2;
  var held = <List<int>>[];
  while (reachabilityBarrier < target) {
    held.add(List.filled(30000, 0));
    if (held.length > 100) held.removeAt(0);
  }
}

void main() {
  test('curves are released with the animations that use them', () async {
    var curves = [for (var id = 0; id < 50; id++) _parseAndDrop(id)];

    _collectGarbage();
    await pumpEventQueue();

    expect(curves.where((curve) => curve.target != null), isEmpty);
    expect(KeyframeParser.pathInterpolatorCacheLength, 0);
  });

  test(
    'a curve still in use stays shared after a garbage collection',
    () async {
      var inUse = LottieComposition.parseJsonBytes(_fade(100));
      _parseAndDrop(101);

      _collectGarbage();
      await pumpEventQueue();

      expect(KeyframeParser.pathInterpolatorCacheLength, 1);
      var again = LottieComposition.parseJsonBytes(_fade(100));
      expect(_curveOf(again), same(_curveOf(inUse)));
    },
  );

  test('a curve parsed again before its finalizer runs stays shared', () async {
    var dropped = _parseAndDrop(200);
    _collectGarbage();
    expect(dropped.target, isNull);

    var parsedAgain = LottieComposition.parseJsonBytes(_fade(200));
    await pumpEventQueue();

    var other = LottieComposition.parseJsonBytes(_fade(200));
    expect(_curveOf(other), same(_curveOf(parsedAgain)));
  });

  test(
    'curves of an animation parsed in the background are released',
    () async {
      Future<WeakReference<Curve>> loadAndClear() async {
        var composition = await MemoryLottie(
          _fade(300),
          backgroundLoading: true,
        ).load();
        var curve = _curveOf(composition);
        expect(curve.transform(0.5), closeTo(0.6125, 0.001));
        Lottie.cache.clear();
        return WeakReference(curve);
      }

      var curve = await loadAndClear();
      await pumpEventQueue();
      _collectGarbage();

      expect(curve.target, isNull);
    },
  );
}
