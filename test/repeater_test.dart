import 'package:flutter/painting.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lottie/src/model/animatable/animatable_double_value.dart';
import 'package:lottie/src/model/animatable/animatable_path_value.dart';
import 'package:lottie/src/model/animatable/animatable_scale_value.dart';
import 'package:lottie/src/model/animatable/animatable_transform.dart';
import 'package:lottie/src/value/keyframe.dart';

void main() {
  const anchor = Offset(30, 120);
  const point = Offset(30, 20);

  test('a repeater rotates around its anchor point', () {
    expect(
      _copy(anchor, amount: 1, anchor: anchor, rotation: 90),
      _closeTo(anchor),
    );
    expect(
      _copy(point, amount: 1, anchor: anchor, rotation: 90),
      _closeTo(const Offset(130, 120)),
    );
  });

  test('a repeater without anchor point rotates around the origin', () {
    expect(
      _copy(const Offset(10, 0), amount: 1, rotation: 90),
      _closeTo(const Offset(0, 10)),
    );
  });

  test('a repeater rotates by a fractional number of copies', () {
    expect(
      _copy(point, amount: 0.5, anchor: anchor, rotation: 180),
      _closeTo(const Offset(130, 120)),
    );
  });

  test('a repeater rotates counterclockwise with a negative angle', () {
    expect(
      _copy(point, amount: 1.5, anchor: anchor, rotation: -60),
      _closeTo(const Offset(-70, 120)),
    );
  });

  test('a repeater rotates, then scales, then moves a copy', () {
    expect(
      _copy(
        point,
        amount: 2,
        anchor: anchor,
        position: const Offset(10, 20),
        scale: const Offset(2, 3),
        rotation: 45,
      ),
      _closeTo(const Offset(540, 1120)),
    );
  });

  test('the anchor point does not move the copies without rotation', () {
    for (var rotation in [null, 0.0]) {
      expect(
        _copy(
          point,
          amount: 2,
          anchor: anchor,
          position: const Offset(10, 20),
          scale: const Offset(2, 3),
          rotation: rotation,
        ),
        _closeTo(const Offset(140, 220)),
      );
    }
  });
}

Offset _copy(
  Offset point, {
  required double amount,
  Offset? anchor,
  Offset? position,
  Offset? scale,
  double? rotation,
}) {
  var transform = AnimatableTransform(
    anchorPoint: anchor == null ? null : _path(anchor),
    position: position == null ? null : _path(position),
    scale: scale == null ? null : AnimatableScaleValue(scale),
    rotation: rotation == null
        ? null
        : AnimatableDoubleValue.fromKeyframes([Keyframe.nonAnimated(rotation)]),
  ).createAnimation();
  return MatrixUtils.transformPoint(
    transform.getMatrixForRepeater(amount),
    point,
  );
}

AnimatablePathValue _path(Offset value) =>
    AnimatablePathValue.fromKeyframes([Keyframe.nonAnimated(value)]);

Matcher _closeTo(Offset expected) => within(distance: 1e-6, from: expected);
