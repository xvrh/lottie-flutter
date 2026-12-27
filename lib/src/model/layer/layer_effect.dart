import 'dart:math' as math;
import 'dart:ui';

/// A drop shadow in canvas pixels.
class LayerShadow {
  final Offset offset;
  final double sigma;
  final Color color;

  LayerShadow({required this.offset, required this.sigma, required this.color});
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
      ..colorFilter = null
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
    required Paint tintPaint,
    required Paint blurPaint,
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
    if (blurFilter != null) {
      blurPaint
        ..colorFilter = null
        ..imageFilter = blurFilter;
      canvas.saveLayer(localBounds, blurPaint);
    }
    tintPaint
      ..imageFilter = null
      ..colorFilter = ColorFilter.mode(color, BlendMode.srcIn);
    canvas.saveLayer(localBounds, tintPaint);
    canvas.drawPicture(content);
    canvas.restore();
    if (blurFilter != null) {
      canvas.restore();
    }
    canvas.restore();
  }
}
