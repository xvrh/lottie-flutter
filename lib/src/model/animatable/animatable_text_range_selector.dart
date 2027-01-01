import '../../value/keyframe.dart';
import '../content/text_range_units.dart';
import 'animatable_integer_value.dart';
import 'base_animatable_value.dart';

/// Defines an animated range of text that should have an [AnimatableTextStyle] applied to it.
class AnimatableTextRangeSelector {
  final BaseAnimatableValue<num, num>? start;
  final BaseAnimatableValue<num, num>? end;
  final BaseAnimatableValue<num, num>? offset;
  final TextRangeUnits units;

  /// Whether the spaces are left out when the characters are counted.
  final bool excludesSpaces;

  AnimatableTextRangeSelector({
    this.start,
    this.end,
    this.offset,
    required this.units,
    this.excludesSpaces = false,
  });

  /// The same range, animated with integers.
  AnimatableTextRangeSelector rounded() {
    return AnimatableTextRangeSelector(
      start: _rounded(start),
      end: _rounded(end),
      offset: _rounded(offset),
      units: units,
      excludesSpaces: excludesSpaces,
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
