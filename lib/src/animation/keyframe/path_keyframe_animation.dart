import 'dart:ui';

import '../../value/keyframe.dart';
import 'keyframe_animation.dart';
import 'path_keyframe.dart';

class PathKeyframeAnimation extends KeyframeAnimation<Offset> {
  PathKeyframe? _pathMeasureKeyframe;
  PathMetric? _pathMeasure;

  PathKeyframeAnimation(super.keyframes, {super.loop});

  @override
  Offset getValue(Keyframe<Offset> keyframe, double keyframeProgress) {
    var pathKeyframe = keyframe as PathKeyframe;
    if (pathKeyframe.getPath() == null) {
      return keyframe.startValue!;
    }

    if (valueCallback != null) {
      var value = getValueFromCallback(
        pathKeyframe.startFrame,
        pathKeyframe.endFrame,
        pathKeyframe.startValue,
        pathKeyframe.endValue,
        getLinearCurrentKeyframeProgress(),
        keyframeProgress,
      );
      if (value != null) {
        return value;
      }
    }

    return getLoopValue(keyframe, keyframeProgress, keyframeProgress);
  }

  @override
  Offset getLoopValue(
    Keyframe<Offset> keyframe,
    double xProgress,
    double yProgress,
  ) {
    var pathKeyframe = keyframe as PathKeyframe;
    var path = pathKeyframe.getPath();
    if (path == null) {
      return keyframe.startValue!;
    }

    if (_pathMeasureKeyframe != pathKeyframe) {
      _pathMeasure = path.computeMetrics().firstOrNull;
      _pathMeasureKeyframe = pathKeyframe;
    }

    final measure = _pathMeasure;
    // Distinct double positions can coincide in the engine's path geometry.
    if (measure == null) return keyframe.startValue!;
    var length = measure.length;

    // allow bounce easings to calculate positions outside the path
    // by using the tangent at the extremities

    if (xProgress < 0) {
      var tangent = measure.getTangentForOffset(0)!;
      return tangent.position + tangent.vector * (xProgress * length);
    } else if (xProgress > 1) {
      var tangent = measure.getTangentForOffset(length)!;
      return tangent.position + tangent.vector * ((xProgress - 1) * length);
    } else {
      return measure.getTangentForOffset(xProgress * length)!.position;
    }
  }
}
