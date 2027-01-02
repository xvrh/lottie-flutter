import 'dart:ui';

import '../../model/content/shape_trim_path.dart';
import 'content.dart';
import 'merge_paths_content.dart';
import 'path_content.dart';
import 'trim_path_content.dart';

/// Data class to help drawing trim paths individually.
class PathGroup {
  /// From the last one to the first one.
  final List<PathContent> paths = <PathContent>[];
  final TrimPathContent? trimPath;

  PathGroup(this.trimPath);

  /// The groups of a fill or a stroke, from the last one to the first one.
  static List<PathGroup> fromContents(
    List<Content> contentsBefore,
    List<Content> contentsAfter, {
    required void Function() onTrimPathChanged,
  }) {
    var pathGroups = <PathGroup>[];
    TrimPathContent? trimPathContentBefore;
    for (var i = contentsBefore.length - 1; i >= 0; i--) {
      var content = contentsBefore[i];
      if (content is TrimPathContent &&
          content.type == ShapeTrimPathType.individually) {
        trimPathContentBefore = content;
      }
    }
    if (trimPathContentBefore != null) {
      trimPathContentBefore.addListener(onTrimPathChanged);
    }

    PathGroup? currentPathGroup;
    for (var i = contentsAfter.length - 1; i >= 0; i--) {
      var content = contentsAfter[i];
      if (content is TrimPathContent &&
          content.type == ShapeTrimPathType.individually) {
        if (currentPathGroup != null) {
          pathGroups.add(currentPathGroup);
        }
        currentPathGroup = PathGroup(content);
        content.addListener(onTrimPathChanged);
      } else if (content is PathContent) {
        currentPathGroup ??= PathGroup(trimPathContentBefore);
        currentPathGroup.paths.add(content);
      }
    }
    if (currentPathGroup != null) {
      pathGroups.add(currentPathGroup);
    }
    return pathGroups;
  }

  /// Adds these paths to [path], trimmed together, to fill them.
  void addTo(Path path) {
    var trimPath = this.trimPath;
    if (trimPath != null) {
      path.addPath(
        MergePathsContent.trimIndividually(paths.reversed, trimPath),
        Offset.zero,
      );
      return;
    }
    for (var i = paths.length - 1; i >= 0; i--) {
      path.addPath(paths[i].getPath(), Offset.zero);
    }
  }
}
