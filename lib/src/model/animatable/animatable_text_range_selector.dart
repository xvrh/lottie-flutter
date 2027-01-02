import '../../value/keyframe.dart';
import '../content/text_range_basis.dart';
import '../content/text_range_units.dart';
import 'animatable_integer_value.dart';
import 'base_animatable_value.dart';

/// Defines an animated range of text that should have an [AnimatableTextStyle] applied to it.
class AnimatableTextRangeSelector {
  final BaseAnimatableValue<num, num>? start;
  final BaseAnimatableValue<num, num>? end;
  final BaseAnimatableValue<num, num>? offset;
  final TextRangeUnits units;

  final TextRangeBasis basis;

  /// Whether the range takes what it counts in a random order.
  final bool isRandom;

  final BaseAnimatableValue<num, num>? smoothness;
  final BaseAnimatableValue<num, num>? amount;
  final BaseAnimatableValue<num, num>? easeHigh;
  final BaseAnimatableValue<num, num>? easeLow;

  AnimatableTextRangeSelector({
    this.start,
    this.end,
    this.offset,
    required this.units,
    this.basis = TextRangeBasis.characters,
    this.isRandom = false,
    this.smoothness,
    this.amount,
    this.easeHigh,
    this.easeLow,
  });

  /// The same range for an animator without a position: animated with integers,
  /// it only counts the characters, in order.
  AnimatableTextRangeSelector rounded() {
    return AnimatableTextRangeSelector(
      start: _rounded(start),
      end: _rounded(end),
      offset: _rounded(offset),
      units: units,
      basis: basis == TextRangeBasis.charactersWithoutSpaces
          ? basis
          : TextRangeBasis.characters,
    );
  }

  static AnimatableIntegerValue? _rounded(
    BaseAnimatableValue<num, num>? value,
  ) {
    if (value == null) {
      return null;
    }
    return AnimatableIntegerValue.fromKeyframes([
      for (var keyframe in value.keyframes)
        Keyframe(
          keyframe.composition,
          startValue: keyframe.startValue?.round(),
          endValue: keyframe.endValue?.round(),
          interpolator: keyframe.interpolator,
          xInterpolator: keyframe.xInterpolator,
          yInterpolator: keyframe.yInterpolator,
          startFrame: keyframe.startFrame,
          endFrame: keyframe.endFrame,
        ),
    ], loop: value.loop);
  }
}
