import 'dart:math';
import 'dart:ui';

import '../animation/content/trim_path_content.dart';
import '../l.dart';
import 'misc.dart';

class Utils {
  static Path createPath(
    Offset startPoint,
    Offset endPoint,
    Offset? cp1,
    Offset? cp2,
  ) {
    var path = Path();
    path.moveTo(startPoint.dx, startPoint.dy);

    if (cp1 != null &&
        cp2 != null &&
        (cp1.distance != 0 || cp2.distance != 0)) {
      path.cubicTo(
        startPoint.dx + cp1.dx,
        startPoint.dy + cp1.dy,
        endPoint.dx + cp2.dx,
        endPoint.dy + cp2.dy,
        endPoint.dx,
        endPoint.dy,
      );
    } else {
      path.lineTo(endPoint.dx, endPoint.dy);
    }
    return path;
  }

  static Path applyTrimPathContentIfNeeded(
    Path path,
    TrimPathContent? trimPath,
  ) {
    if (trimPath == null || trimPath.hidden) {
      return path;
    }
    var start = trimPath.start.value;
    var end = trimPath.end.value;
    var offset = trimPath.offset.value;
    return applyTrimPathIfNeeded(
      path,
      start / 100.0,
      end / 100.0,
      offset / 360.0,
    );
  }

  /// Returns [path] trimmed to `[startValue, endValue]` (plus [offsetValue]).
  ///
  /// The result is a new [Path] when any trim is applied. Callers must not
  /// `path.set(extractPath(path))`: on Flutter web, `extractPath` lazily
  /// references the source, so assigning it back cycles `LazyPath.builtPath`
  /// and stack-overflows CanvasKit (#411).
  static Path applyTrimPathIfNeeded(
    Path path,
    double startValue,
    double endValue,
    double offsetValue,
  ) {
    L.beginSection('applyTrimPathIfNeeded');
    var metrics = path.computeMetrics().toList();
    if (metrics.isEmpty) {
      L.endSection('applyTrimPathIfNeeded');
      return path;
    }

    var pathMeasure = metrics.first;

    if (startValue == 1.0 && endValue == 0.0) {
      L.endSection('applyTrimPathIfNeeded');
      return path;
    }
    var length = pathMeasure.length;
    if (length < 1.0 || (endValue - startValue - 1).abs() < .01) {
      L.endSection('applyTrimPathIfNeeded');
      return path;
    }
    var start = length * startValue;
    var end = length * endValue;
    var newStart = min(start, end);
    var newEnd = max(start, end);

    var offset = offsetValue * length;
    newStart += offset;
    newEnd += offset;

    // If the trim path has rotated around the path, we need to shift it back.
    if (newStart >= length && newEnd >= length) {
      newStart = MiscUtils.floorMod(newStart, length).toDouble();
      newEnd = MiscUtils.floorMod(newEnd, length).toDouble();
    }

    if (newStart < 0) {
      newStart = MiscUtils.floorMod(newStart, length).toDouble();
    }
    if (newEnd < 0) {
      newEnd = MiscUtils.floorMod(newEnd, length).toDouble();
    }

    // If the start and end are equals, return an empty path.
    if (newStart == newEnd) {
      L.endSection('applyTrimPathIfNeeded');
      return Path()..fillType = path.fillType;
    }

    if (newStart >= newEnd) {
      newStart -= length;
    }

    if (pathMeasure.isClosed && (newStart < 0 || newEnd > length)) {
      // In two contours, the corner at the start of the path would have no join.
      var tempPath = pathMeasure.extractPath(newStart % length, length)
        ..extendWithPath(
          pathMeasure.extractPath(0, newEnd % length),
          Offset.zero,
        );
      L.endSection('applyTrimPathIfNeeded');
      return tempPath;
    }

    var tempPath = pathMeasure.extractPath(newStart, newEnd);

    if (newEnd > length) {
      var tempPath2 = pathMeasure.extractPath(0, newEnd % length);
      tempPath.addPath(tempPath2, Offset.zero);
    } else if (newStart < 0) {
      var tempPath2 = pathMeasure.extractPath(length + newStart, length);
      tempPath.addPath(tempPath2, Offset.zero);
    }
    L.endSection('applyTrimPathIfNeeded');
    return tempPath;
  }
}
