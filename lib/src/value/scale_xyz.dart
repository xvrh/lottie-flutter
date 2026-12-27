import 'dart:ui';

import 'package:flutter/foundation.dart';

/// A scale with its Z value, which only shows between two 3D layers.
@immutable
class ScaleXYZ extends Offset {
  const ScaleXYZ(super.dx, super.dy, this.dz);

  final double dz;

  @override
  bool operator ==(Object other) =>
      super == other && (other is! ScaleXYZ || other.dz == dz);

  @override
  int get hashCode => Object.hash(dx, dy);
}
