import 'dart:math' as math;
import 'dart:ui';

/// A drop shadow in canvas pixels.
class LayerShadow {
  final Offset offset;
  final double sigma;
  final Color color;

  /// The color of the content that casts the shadow, when a Fill effect before
  /// the shadow changes it.
  final Color? contentFill;

  LayerShadow({
    required this.offset,
    required this.sigma,
    required this.color,
    required this.contentFill,
  });
}

/// The effects of a layer that only draws one solid fill: its blur or its
/// shadow, and the color of its Fill effects.
///
/// Blurring the outline of the fill looks the same as blurring the layer, without
/// the offscreen buffer that slows down the low-end phones. It is also closer to
/// an exact Gaussian blur with Impeller.
class FillEffect {
  final double blurSigma;
  final LayerShadow? shadow;
  final Color? color;

  FillEffect({
    required this.blurSigma,
    required this.shadow,
    required this.color,
  });

  /// The [path] is in canvas pixels, like the effect.
  void draw(Canvas canvas, Path path, Paint paint) {
    if (color case var color?) {
      paint.color = color.withValues(alpha: color.a * paint.color.a);
    }
    var shadow = this.shadow;
    if (shadow != null) {
      var color = shadow.color;
      canvas.drawPath(
        path.shift(shadow.offset),
        Paint()
          ..isAntiAlias = paint.isAntiAlias
          ..color = color.withValues(alpha: color.a * paint.color.a)
          ..maskFilter = _maskFilter(shadow.sigma),
      );
    }
    paint.maskFilter = _maskFilter(blurSigma);
    canvas.drawPath(path, paint);
  }

  static MaskFilter? _maskFilter(double sigma) =>
      sigma > 0 ? MaskFilter.blur(BlurStyle.normal, sigma) : null;
}

/// Draws Gaussian blur and drop shadow for one layer.
///
/// Callers should use this only when an effect is actually visible. Every
/// other layer keeps drawing directly, with no extra offscreen buffer.
class LayerEffectCompositor {
  static double sigmaForRadius(double radius) {
    if (radius <= 0) {
      return 0;
    }
    // The BlurMaskFilter of lottie-android takes half of the radius.
    return radius / 2 * 0.57735 + 0.5;
  }

  /// Keeps the offscreen rect near the canvas clip so a large glow cannot
  /// allocate a texture much bigger than the animation.
  ///
  /// The pixels up to [reach] outside of the clip are kept: once blurred, they
  /// show inside of it.
  static Rect limitToClip(Canvas canvas, Rect bounds, {double reach = 0}) {
    if (bounds.isEmpty) {
      return Rect.zero;
    }
    var clip = canvas.getLocalClipBounds();
    if (clip.width > 100000 || clip.height > 100000) {
      return bounds;
    }
    var limited = bounds.intersect(clip.inflate(reach));
    if (limited.isEmpty) {
      return Rect.zero;
    }
    return limited;
  }

  static void drawBlurred({
    required Canvas canvas,
    required Rect contentBounds,
    required double spread,
    required ImageFilter filter,
    required ColorFilter? colorFilter,
    required Paint paint,
    required void Function(Canvas canvas) drawContent,
  }) {
    var bounds = limitToClip(
      canvas,
      contentBounds.inflate(spread),
      reach: spread,
    );
    if (bounds.isEmpty) {
      return;
    }
    paint
      ..colorFilter = colorFilter
      ..imageFilter = filter;
    canvas.saveLayer(bounds, paint);
    drawContent(canvas);
    canvas.restore();
  }

  static void drawDropShadow({
    required Canvas canvas,
    required Rect contentBounds,
    required Offset offset,
    required double sigma,
    required Color color,
    required Paint paint,
    required ImageFilter? blurFilter,
    required Picture content,
  }) {
    if (color.a == 0) {
      return;
    }
    canvas.save();
    canvas.translate(offset.dx, offset.dy);
    var spread = math.max(sigma * 3, 1.0);
    var localBounds = limitToClip(
      canvas,
      contentBounds.inflate(spread),
      reach: spread,
    );
    if (localBounds.isEmpty) {
      canvas.restore();
      return;
    }
    // The color filter applies after the blur: one offscreen buffer is enough.
    paint
      ..imageFilter = blurFilter
      ..colorFilter = ColorFilter.mode(color, BlendMode.srcIn);
    canvas.saveLayer(localBounds, paint);
    canvas.drawPicture(content);
    canvas.restore();
    canvas.restore();
  }
}
