import 'dart:ui';

import '../../lottie_drawable.dart';
import '../../model/content/merge_paths.dart';
import '../../model/content/shape_trim_path.dart';
import '../../model/key_path.dart';
import '../../model/key_path_element.dart';
import '../../utils.dart';
import '../../utils/utils.dart';
import '../../value/lottie_value_callback.dart';
import 'content.dart';
import 'content_group.dart';
import 'greedy_content.dart';
import 'path_content.dart';
import 'repeater_content.dart';
import 'trim_path_content.dart';

class MergePathsContent implements PathContent, GreedyContent, KeyPathElement {
  final Path _path = Path();

  /// The absorbed contents, from the last one to the first one.
  final List<PathContent> _pathContents = <PathContent>[];

  /// For each absorbed content, the modifiers (e.g. trim paths) between it and
  /// this content, from the last one to the first one.
  final _modifiers = <List<Content>>[];

  /// The contents to combine, from the first one to the last one. Like in
  /// Skottie, those that are trimmed individually are joined in a single path.
  late final _operands = _findOperands();

  /// The trim paths that apply to the result, from the last one to the first
  /// one.
  final _trimPaths = <TrimPathContent>[];
  final LottieDrawable _lottieDrawable;
  final MergePaths _mergePaths;

  MergePathsContent(this._lottieDrawable, this._mergePaths);

  /// The fill type to use for [contents]: [Path.combine] gives a path that must
  /// be filled with [PathFillType.evenOdd] to keep its holes.
  static PathFillType fillTypeOf(
    List<PathContent> contents, {
    PathFillType defaultType = PathFillType.nonZero,
  }) => contents.any(_isCombined) ? PathFillType.evenOdd : defaultType;

  static bool _isCombined(PathContent content) => switch (content) {
    MergePathsContent(:var _mergePaths, :var _operands, :var _pathContents) =>
      _mergePaths.mode != MergePathsMode.merge &&
              (_operands.length > 1 ||
                  _operands.any(
                    (operand) =>
                        operand.$1 == null &&
                        operand.$2.expand(_flatten).length > 1,
                  )) ||
          _pathContents.any(_isCombined),
    ContentGroup() => content.getPathList().any(_isCombined),
    RepeaterContent() => content.getPathList().any(_isCombined),
    _ => false,
  };

  /// The contours of [content], one by one when they come from merge paths:
  /// a stroke only measures the first contour of each path.
  static Iterable<Path> contoursOf(PathContent content) {
    var path = content.getPath();
    if (!_hasMergePaths(content)) return [path];

    var metrics = path.computeMetrics().toList();
    if (metrics.length < 2) return [path];
    return metrics.map((metric) => _extract(metric, 0, metric.length));
  }

  static Path _extract(PathMetric metric, double start, double end) {
    var path = metric.extractPath(start, end);
    // extractPath leaves a whole contour open, without a join at its start.
    if (metric.isClosed && start <= 0 && end >= metric.length) path.close();
    return path;
  }

  static bool _hasMergePaths(PathContent content) => switch (content) {
    MergePathsContent() => true,
    ContentGroup() => content.getPathList().any(_hasMergePaths),
    RepeaterContent() => content.getPathList().any(_hasMergePaths),
    _ => false,
  };

  bool get hasIndividualTrimPaths => _pathContents.any(
    (content) => switch (content) {
      ContentGroup() => content.hasIndividualTrimPaths,
      RepeaterContent() => content.hasIndividualTrimPaths,
      MergePathsContent() => content.hasIndividualTrimPaths,
      _ => false,
    },
  );

  static Iterable<PathContent> _flatten(
    PathContent content, {
    bool trimmed = false,
  }) => switch (content) {
    ContentGroup() => content.getPathList().expand(
      (child) => _flatten(
        child,
        trimmed: trimmed || content.isTrimmedIndividually(child),
      ),
    ),
    RepeaterContent(hasIndividualTrimPaths: false) when !trimmed =>
      content.getPathList().expand(_flatten),
    _ => [content],
  };

  @override
  void absorbContent(List<Content> contents) {
    // Fast forward the iterator until after this content.
    var index = contents.lastIndexOf(this) - 1;
    var modifiers = <Content>[];

    while (index >= 0) {
      var content = contents[index];
      if (content is PathContent) {
        _pathContents.add(content);
        _modifiers.add(modifiers.toList());
        contents.removeAt(index);
      } else {
        modifiers.add(content);
      }
      --index;
    }
  }

  @override
  void setContents(List<Content> contentsBefore, List<Content> contentsAfter) {
    // Path.combine closes the paths: trim its result, not the shapes.
    var shapeModifiers = <Content>[];
    for (var content in contentsBefore) {
      if (content is TrimPathContent &&
          content.type == ShapeTrimPathType.simultaneously) {
        _trimPaths.add(content);
        content.addListener(_lottieDrawable.invalidateSelf);
      } else {
        shapeModifiers.add(content);
      }
    }
    for (var (trimPath, _) in _operands) {
      trimPath?.addListener(_lottieDrawable.invalidateSelf);
    }
    for (var i = 0; i < _pathContents.length; i++) {
      _pathContents[i].setContents([
        ...shapeModifiers,
        ..._modifiers[i],
      ], contentsAfter);
    }
  }

  @override
  Path getPath() {
    _path.reset();

    switch (_mergePaths.mode) {
      case MergePathsMode.merge:
        _path.set(_join(_operandPaths()));
      case MergePathsMode.add:
        _combinePaths(PathOperation.union);
      case MergePathsMode.substract:
        _combinePaths(PathOperation.difference);
      case MergePathsMode.intersect:
        _combinePaths(PathOperation.intersect);
      case MergePathsMode.excludeIntersections:
        _combinePaths(PathOperation.xor);
    }

    return _trimPaths.reversed
        .where((trimPath) => !trimPath.hidden)
        .fold(_path, _trim);
  }

  List<(TrimPathContent?, List<PathContent>)> _findOperands() {
    var operands = <(TrimPathContent?, List<PathContent>)>[];
    for (var i = _pathContents.length - 1; i >= 0; i--) {
      // Like for a stroke, only the closest one to the shape applies.
      var trimPath = _modifiers[i]
          .whereType<TrimPathContent>()
          .where(
            (trimPath) =>
                trimPath.type == ShapeTrimPathType.individually &&
                !trimPath.hidden,
          )
          .lastOrNull;
      if (trimPath != null && operands.lastOrNull?.$1 == trimPath) {
        operands.last.$2.add(_pathContents[i]);
      } else {
        operands.add((trimPath, [_pathContents[i]]));
      }
    }
    return operands;
  }

  /// The paths to combine, from the first one to the last one.
  List<Path> _operandPaths() => [
    for (var (trimPath, contents) in _operands)
      if (trimPath == null)
        ...contents.expand(_pathsOf)
      else
        _trim(_join(contents.expand(_pathsOf)), trimPath),
  ];

  static Path _join(Iterable<Path> paths) {
    var result = Path();
    for (var path in paths) {
      result.addPath(path, Offset.zero);
    }
    return result;
  }

  /// The shapes of [contents], from the first one to the last one, in a single
  /// path that is trimmed by [trimPath]. Like for a stroke, it applies even when
  /// it is hidden.
  static Path trimIndividually(
    Iterable<PathContent> contents,
    TrimPathContent trimPath,
  ) {
    var path = _join(contents.expand(_pathsOf));
    if (path.computeMetrics().length > 1) return _trim(path, trimPath);

    // With a single contour, both types of trim paths give the same result.
    return Utils.applyTrimPathIfNeeded(
      path,
      trimPath.start.value / 100,
      trimPath.end.value / 100,
      trimPath.offset.value / 360,
    );
  }

  /// Trims [path] over the length of all its contours, one after the other.
  static Path _trim(Path path, TrimPathContent trimPath) {
    var metrics = path.computeMetrics().toList();
    var length = metrics.fold(0.0, (total, metric) => total + metric.length);
    var values = [trimPath.start.value / 100, trimPath.end.value / 100]..sort();
    if (length == 0 || values.last - values.first >= 1) return path;

    var offset = trimPath.offset.value / 360;
    var turns = (values.first + offset).floorToDouble();
    var start = (values.first + offset - turns) * length;
    var end = (values.last + offset - turns) * length;

    var result = Path();
    if (start == end) return result;

    var position = 0.0;
    // The end can be after the end of the path: it continues from its start.
    for (var metric in [...metrics, ...metrics]) {
      if (start < position + metric.length && end > position) {
        result.addPath(
          _extract(metric, start - position, end - position),
          Offset.zero,
        );
      }
      position += metric.length;
    }
    return result;
  }

  @override
  String get name => _mergePaths.name;

  void _combinePaths(PathOperation op) {
    var paths = _operandPaths();
    if (paths.isNotEmpty) {
      _path.set(
        paths.reduce(
          (path, other) =>
              // On the web, the result has the fill type of the first path.
              Path.combine(op, path, other)..fillType = PathFillType.evenOdd,
        ),
      );
    }
  }

  /// The paths of [content], one by one: opposite contours of a group would
  /// cancel each other in a single path. The copies of a path are joined, to
  /// combine the shapes of a repeater and not its copies. A repeater is a single
  /// path when it contains individual trim paths, or when those of a group apply
  /// to it ([trimmed]), as they join the shapes.
  static Iterable<Path> _pathsOf(PathContent content, {bool trimmed = false}) {
    if (content is ContentGroup) {
      if (content.hidden) return const [];
      var matrix = content.getTransformationMatrix().storage;
      return content
          .getPathList()
          .expand(
            (child) => _pathsOf(
              child,
              trimmed: trimmed || content.isTrimmedIndividually(child),
            ),
          )
          .map((path) => path.transform(matrix));
    }
    if (content is RepeaterContent &&
        !trimmed &&
        !content.hasIndividualTrimPaths) {
      return content.getPathList().expand(_pathsOf).map(content.repeat);
    }
    return [
      Path()
        ..fillType = fillTypeOf([content])
        ..addPath(content.getPath(), Offset.zero),
    ];
  }

  @override
  void resolveKeyPath(
    KeyPath keyPath,
    int depth,
    List<KeyPath> accumulator,
    KeyPath currentPartialKeyPath,
  ) {
    for (var content in _pathContents.reversed) {
      if (content is KeyPathElement) {
        (content as KeyPathElement).resolveKeyPath(
          keyPath,
          depth,
          accumulator,
          currentPartialKeyPath,
        );
      }
    }
  }

  @override
  void addValueCallback<T>(T property, LottieValueCallback<T>? callback) {}
}
