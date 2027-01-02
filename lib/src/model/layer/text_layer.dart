import 'dart:math' as math;

import 'package:flutter/widgets.dart';

import '../../animation/content/content_group.dart';
import '../../animation/keyframe/base_keyframe_animation.dart';
import '../../animation/keyframe/text_keyframe_animation.dart';
import '../../animation/keyframe/value_callback_keyframe_animation.dart';
import '../../composition.dart';
import '../../lottie_drawable.dart';
import '../../lottie_property.dart';
import '../../utils.dart';
import '../../utils/characters.dart';
import '../../value/lottie_value_callback.dart';
import '../content/text_range_basis.dart';
import '../content/text_range_units.dart';
import '../document_data.dart';
import '../font.dart';
import '../font_character.dart';
import 'base_layer.dart';
import 'layer.dart';

class TextLayer extends BaseLayer {
  // TODO(xha): take from context.
  final TextDirection _textDirection = TextDirection.ltr;
  final _matrix = Matrix4.identity();
  final _fillPaint = Paint()..style = PaintingStyle.fill;
  final _strokePaint = Paint()..style = PaintingStyle.stroke;
  final _contentsForCharacter = <FontCharacter, List<ContentGroup>>{};

  /// If this is paragraph text, one line may wrap depending on the size of the document data box.
  final _textSubLines = <_TextSubLine>[];
  final TextKeyframeAnimation _textAnimation;
  final LottieComposition _composition;

  BaseKeyframeAnimation<Color, Color>? _colorAnimation;

  BaseKeyframeAnimation<Color, Color>? _colorCallbackAnimation;

  BaseKeyframeAnimation<Color, Color>? _strokeColorAnimation;

  BaseKeyframeAnimation<Color, Color>? _strokeColorCallbackAnimation;

  BaseKeyframeAnimation<double, double>? _strokeWidthAnimation;

  BaseKeyframeAnimation<double, double>? _strokeWidthCallbackAnimation;

  BaseKeyframeAnimation<double, double>? _trackingAnimation;

  BaseKeyframeAnimation<double, double>? _trackingCallbackAnimation;

  BaseKeyframeAnimation<double, double>? _textSizeAnimation;

  BaseKeyframeAnimation<double, double>? _textSizeCallbackAnimation;

  BaseKeyframeAnimation<int, int>? _opacityAnimation;

  BaseKeyframeAnimation<Offset, Offset>? _positionAnimation;

  BaseKeyframeAnimation<num, num>? _textRangeStartAnimation;

  BaseKeyframeAnimation<num, num>? _textRangeEndAnimation;

  BaseKeyframeAnimation<num, num>? _textRangeOffsetAnimation;

  TextRangeUnits _textRangeUnits = TextRangeUnits.charIndex;

  TextRangeBasis _textRangeBasis = TextRangeBasis.characters;

  bool _isTextRangeRandom = false;

  BaseKeyframeAnimation<num, num>? _textRangeSmoothnessAnimation;

  BaseKeyframeAnimation<num, num>? _textRangeAmountAnimation;

  BaseKeyframeAnimation<num, num>? _textRangeEaseHighAnimation;

  BaseKeyframeAnimation<num, num>? _textRangeEaseLowAnimation;

  /// The result of [_getRangeIndexes] for the text being drawn, if its range
  /// has a start but no end, or counts something else than the characters in
  /// order.
  List<int>? _rangeIndexes;

  List<int> _randomOrder = const [];

  TextLayer(LottieDrawable lottieDrawable, Layer layerModel)
    : _composition = layerModel.composition,
      _textAnimation = layerModel.text!.createAnimation(),
      super(lottieDrawable, layerModel) {
    _textAnimation.addUpdateListener(invalidateSelf);
    addAnimation(_textAnimation);

    var textProperties = layerModel.textProperties;
    var textStyle = textProperties?.textStyle;
    if (textStyle != null && textStyle.color != null) {
      _colorAnimation = textStyle.color!.createAnimation()
        ..addUpdateListener(invalidateSelf);
      addAnimation(_colorAnimation);
    }

    if (textStyle != null && textStyle.stroke != null) {
      _strokeColorAnimation = textStyle.stroke!.createAnimation()
        ..addUpdateListener(invalidateSelf);
      addAnimation(_strokeColorAnimation);
    }

    if (textStyle != null && textStyle.strokeWidth != null) {
      _strokeWidthAnimation = textStyle.strokeWidth!.createAnimation()
        ..addUpdateListener(invalidateSelf);
      addAnimation(_strokeWidthAnimation);
    }

    if (textStyle != null && textStyle.tracking != null) {
      _trackingAnimation = textStyle.tracking!.createAnimation()
        ..addUpdateListener(invalidateSelf);
      addAnimation(_trackingAnimation);
    }

    if (textStyle != null && textStyle.opacity != null) {
      _opacityAnimation = textStyle.opacity!.createAnimation()
        ..addUpdateListener(invalidateSelf);
      addAnimation(_opacityAnimation);
    }

    if (textStyle != null && textStyle.position != null) {
      _positionAnimation = textStyle.position!.createAnimation()
        ..addUpdateListener(invalidateSelf);
      addAnimation(_positionAnimation);
    }

    var rangeSelector = textProperties?.rangeSelector;
    if (rangeSelector != null && rangeSelector.start != null) {
      _textRangeStartAnimation = rangeSelector.start!.createAnimation()
        ..addUpdateListener(invalidateSelf);
      addAnimation(_textRangeStartAnimation);
    }

    if (rangeSelector != null && rangeSelector.end != null) {
      _textRangeEndAnimation = rangeSelector.end!.createAnimation()
        ..addUpdateListener(invalidateSelf);
      addAnimation(_textRangeEndAnimation);
    }

    if (rangeSelector != null && rangeSelector.offset != null) {
      _textRangeOffsetAnimation = rangeSelector.offset!.createAnimation()
        ..addUpdateListener(invalidateSelf);
      addAnimation(_textRangeOffsetAnimation);
    }

    if (rangeSelector != null && rangeSelector.smoothness != null) {
      _textRangeSmoothnessAnimation =
          rangeSelector.smoothness!.createAnimation()
            ..addUpdateListener(invalidateSelf);
      addAnimation(_textRangeSmoothnessAnimation);
    }

    if (rangeSelector != null && rangeSelector.amount != null) {
      _textRangeAmountAnimation = rangeSelector.amount!.createAnimation()
        ..addUpdateListener(invalidateSelf);
      addAnimation(_textRangeAmountAnimation);
    }

    if (rangeSelector != null && rangeSelector.easeHigh != null) {
      _textRangeEaseHighAnimation = rangeSelector.easeHigh!.createAnimation()
        ..addUpdateListener(invalidateSelf);
      addAnimation(_textRangeEaseHighAnimation);
    }

    if (rangeSelector != null && rangeSelector.easeLow != null) {
      _textRangeEaseLowAnimation = rangeSelector.easeLow!.createAnimation()
        ..addUpdateListener(invalidateSelf);
      addAnimation(_textRangeEaseLowAnimation);
    }

    if (rangeSelector != null) {
      _textRangeUnits = rangeSelector.units;
      _textRangeBasis = rangeSelector.basis;
      _isTextRangeRandom = rangeSelector.isRandom;
    }
  }

  @override
  Rect getBounds(Matrix4 parentMatrix, {required bool applyParents}) {
    super.getBounds(parentMatrix, applyParents: applyParents);
    // The text is not measured: these are the bounds of the whole composition, at
    // the size it is being drawn. Nothing shows outside of them.
    return lottieDrawable.compositionLayer.clipRect;
  }

  @override
  void drawLayer(
    Canvas canvas,
    Matrix4 parentMatrix, {
    required int parentAlpha,
  }) {
    var documentData = _textAnimation.value;
    var font = _composition.fonts[documentData.fontName];
    if (font == null) {
      return;
    }
    canvas.save();
    canvas.transform(parentMatrix.storage);

    _fillPaint.isAntiAlias = lottieDrawable.antiAliasingSuggested;
    _strokePaint.isAntiAlias = lottieDrawable.antiAliasingSuggested;
    _configurePaint(documentData, parentAlpha, 0);

    if (lottieDrawable.useTextGlyphs) {
      _drawTextWithGlyphs(
        documentData,
        parentMatrix,
        font,
        canvas,
        parentAlpha,
      );
    } else {
      _drawTextWithFont(documentData, font, canvas, parentAlpha);
    }

    canvas.restore();
  }

  /// Configures the [_fillPaint] and [_strokePaint] used for drawing based on the
  /// currently active text ranges.
  ///
  /// [parentAlpha] is a value from 0 to 255 that already includes the opacity of this layer.
  void _configurePaint(
    DocumentData documentData,
    int parentAlpha,
    int indexInDocument,
  ) {
    Color fillPaintColor;
    if (_colorCallbackAnimation?.valueCallback?.isSet ?? false) {
      // dynamic property takes priority
      fillPaintColor = _colorCallbackAnimation!.value;
    } else if (_colorAnimation != null &&
        _isIndexInRangeSelection(indexInDocument)) {
      fillPaintColor = _colorAnimation!.value;
    } else {
      // fall back to the document color
      fillPaintColor = documentData.color;
    }
    _fillPaint.color = fillPaintColor.withValues(alpha: _fillPaint.color.a);

    Color strokePaintColor;
    if (_strokeColorCallbackAnimation?.valueCallback?.isSet ?? false) {
      strokePaintColor = _strokeColorCallbackAnimation!.value;
    } else if (_strokeColorAnimation != null &&
        _isIndexInRangeSelection(indexInDocument)) {
      strokePaintColor = _strokeColorAnimation!.value;
    } else {
      strokePaintColor = documentData.strokeColor;
    }
    _strokePaint.color = strokePaintColor.withValues(
      alpha: _strokePaint.color.a,
    );

    // This opacity value is in the range 0 to 100.
    var textRangeOpacity =
        _opacityAnimation != null && _isIndexInRangeSelection(indexInDocument)
        ? _opacityAnimation!.value.clamp(0, 100)
        : 100;
    var alpha = (parentAlpha * textRangeOpacity / 100).round();
    _fillPaint.setAlpha(alpha);
    _strokePaint.setAlpha(alpha);

    if (_strokeWidthCallbackAnimation?.valueCallback?.isSet ?? false) {
      _strokePaint.strokeWidth = _strokeWidthCallbackAnimation!.value;
    } else if (_strokeWidthAnimation != null &&
        _isIndexInRangeSelection(indexInDocument)) {
      _strokePaint.strokeWidth = _strokeWidthAnimation!.value;
    } else {
      _strokePaint.strokeWidth = documentData.strokeWidth;
    }
  }

  bool _isIndexInRangeSelection(int indexInDocument) {
    var textLength = _textAnimation.value.text.length;
    var rangeIndexes = _rangeIndexes;
    if (rangeIndexes != null) {
      indexInDocument = rangeIndexes[indexInDocument];
      textLength = rangeIndexes.last;
    }
    var textRangeStartAnimation = _textRangeStartAnimation;
    if (textRangeStartAnimation != null) {
      var start = textRangeStartAnimation.value.round();
      var end =
          _textRangeEndAnimation?.value.round() ??
          (_textRangeUnits == TextRangeUnits.percent ? 100 : textLength);
      // After Effects supports reversed text ranges where the start index is greater than
      // the end index. For the purposes of determining if the given index is inside of the
      // range, we take the start as the smaller value.
      var rangeStart = math.min(start, end);
      var rangeEnd = math.max(start, end);

      var textRangeOffsetAnimation = _textRangeOffsetAnimation;
      if (textRangeOffsetAnimation != null) {
        var offset = textRangeOffsetAnimation.value.round();
        rangeStart += offset;
        rangeEnd += offset;
      }

      if (_textRangeUnits == TextRangeUnits.charIndex) {
        return indexInDocument >= rangeStart && indexInDocument < rangeEnd;
      } else {
        var currentIndexAsPercent = indexInDocument / textLength * 100;
        return currentIndexAsPercent >= rangeStart &&
            currentIndexAsPercent < rangeEnd;
      }
    }
    return true;
  }

  bool get _countsLineBreaks =>
      _textRangeBasis == TextRangeBasis.words ||
      _textRangeBasis == TextRangeBasis.lines;

  /// The index in the range of what each of the characters of [lines] belongs
  /// to, like in lottie-web, followed by the length of the range.
  List<int> _getRangeIndexes(Iterable<Characters> lines) {
    var countsLineBreaks = _countsLineBreaks;
    var indexes = <int>[];
    var index = 0;
    var isInUnit = false;
    for (var (lineIndex, line) in lines.indexed) {
      if (countsLineBreaks && lineIndex > 0) {
        index++;
        isInUnit = false;
      }
      for (var character in line) {
        indexes.add(index);
        var endsUnit = switch (_textRangeBasis) {
          TextRangeBasis.characters => true,
          TextRangeBasis.charactersWithoutSpaces => character != ' ',
          TextRangeBasis.words => character == ' ',
          TextRangeBasis.lines => false,
        };
        if (endsUnit) index++;
        isInUnit = countsLineBreaks && !endsUnit;
      }
    }
    var length = isInUnit ? index + 1 : index;

    if (_isTextRangeRandom) {
      if (_randomOrder.length != length) {
        // Always the same order, for the frames to be the same at each run.
        _randomOrder = List.generate(length, (i) => i)..shuffle(math.Random(0));
      }
      for (var (i, index) in indexes.indexed) {
        if (index < length) indexes[i] = _randomOrder[index];
      }
    }
    return indexes..add(length);
  }

  void _updateRangeIndexes(Iterable<Characters> lines) {
    _rangeIndexes =
        _isTextRangeRandom ||
            _countsLineBreaks ||
            (_textRangeStartAnimation != null && _textRangeEndAnimation == null)
        ? _getRangeIndexes(lines)
        : null;
  }

  /// How far the animator moves each of the characters of [lines], or null if
  /// it has no position.
  ///
  /// A character moves in proportion to the part of it that is inside of the
  /// range, like in lottie-web.
  List<Offset>? _getCharacterOffsets(Iterable<_TextLine> lines) {
    var position = _positionAnimation?.value;
    if (position == null) {
      return null;
    }

    var indexes =
        _rangeIndexes ?? _getRangeIndexes(lines.map((line) => line.text));
    var length = indexes.last;

    var isPercent = _textRangeUnits == TextRangeUnits.percent;
    var start = _textRangeStartAnimation?.value ?? 0.0;
    var end = _textRangeEndAnimation?.value ?? (isPercent ? 100.0 : length);
    var offset = _textRangeOffsetAnimation?.value ?? 0.0;
    var unit = isPercent ? length / 100 : 1.0;
    var rangeStart = (math.min(start, end) + offset) * unit;
    var rangeEnd = (math.max(start, end) + offset) * unit;

    var smoothness = ((_textRangeSmoothnessAnimation?.value ?? 100) / 100)
        .clamp(1e-8, 1.0);
    var amount = (_textRangeAmountAnimation?.value ?? 100) / 100;
    var easeHigh = ((_textRangeEaseHighAnimation?.value ?? 0) / 100).clamp(
      -1.0,
      1.0,
    );
    var easeLow = ((_textRangeEaseLowAnimation?.value ?? 0) / 100).clamp(
      -1.0,
      1.0,
    );

    double factorAt(int index) {
      var covered =
          (math.min(rangeEnd, index + 1.0) -
                  math.max(rangeStart, index.toDouble()))
              .clamp(0.0, 1.0);
      var eased = _easeRangeFactor(covered, easeLow, easeHigh);
      var smoothed = (eased - (1 - smoothness) / 2) / smoothness;
      return smoothed.clamp(0.0, 1.0) * amount;
    }

    return [for (var index in indexes) position * factorAt(index)];
  }

  double _easeRangeFactor(double factor, double low, double high) {
    if (factor == 0 || factor == 1 || (low == 0 && high == 0)) {
      return factor;
    }
    double bezier(double t, double p1, double p2) =>
        3 * (1 - t) * (1 - t) * t * p1 + 3 * (1 - t) * t * t * p2 + t * t * t;

    // Not with [Cubic], which is not precise enough where the curve is steep.
    var start = 0.0;
    var end = 1.0;
    for (var i = 0; i < 30; i++) {
      var middle = (start + end) / 2;
      var x = bezier(middle, math.max(low, 0), 1 - math.max(high, 0));
      if (x < factor) {
        start = middle;
      } else {
        end = middle;
      }
    }
    return bezier(start, math.max(-low, 0), 1 + math.min(high, 0));
  }

  void _drawTextWithGlyphs(
    DocumentData documentData,
    Matrix4 parentMatrix,
    Font font,
    Canvas canvas,
    int parentAlpha,
  ) {
    double textSize;
    if (_textSizeCallbackAnimation?.valueCallback?.isSet ?? false) {
      textSize = _textSizeCallbackAnimation!.value;
    } else if (_textSizeAnimation != null) {
      textSize = _textSizeAnimation!.value;
    } else {
      textSize = documentData.size;
    }
    var fontScale = textSize / 100.0;
    var parentScale = parentMatrix.getScale();

    var text = documentData.text;

    // Add tracking
    var tracking = documentData.tracking / 10;
    if (_trackingCallbackAnimation?.valueCallback?.isSet ?? false) {
      tracking += _trackingCallbackAnimation!.value;
    } else if (_trackingAnimation != null) {
      tracking += _trackingAnimation!.value;
    }
    var textLines = _getWrappedLines(
      text,
      documentData,
      font,
      fontScale,
      tracking,
      null,
    );
    _updateRangeIndexes(textLines.map((line) => line.text));
    var lines = textLines.where((line) => line.isDrawn);
    var offsets = _getCharacterOffsets(lines);
    var characterIndexAtStartOfLine = 0;
    for (var (lineIndex, line) in lines.indexed) {
      canvas.save();

      _offsetCanvas(canvas, documentData, lineIndex, line.width);
      _drawGlyphTextLine(
        line.text,
        documentData,
        font,
        canvas,
        parentScale,
        fontScale,
        tracking,
        characterIndexAtStartOfLine,
        offsets,
        parentAlpha,
      );

      characterIndexAtStartOfLine += line.text.length;

      canvas.restore();
    }
  }

  void _drawGlyphTextLine(
    Characters text,
    DocumentData documentData,
    Font font,
    Canvas canvas,
    double parentScale,
    double fontScale,
    double tracking,
    int characterIndexAtStartOfLine,
    List<Offset>? offsets,
    int parentAlpha,
  ) {
    var index = 0;
    for (var c in text) {
      var characterHash = FontCharacter.hashFor(c, font.family, font.style);
      var character = _composition.characters[characterHash];
      if (character == null) {
        // Something is wrong. Potentially, they didn't export the text as a glyph.
        index++;
        continue;
      }
      _drawCharacterAsGlyph(
        character,
        fontScale,
        documentData,
        canvas,
        _rangeIndexes == null ? index : characterIndexAtStartOfLine + index,
        offsets?[characterIndexAtStartOfLine + index] ?? Offset.zero,
        parentAlpha,
      );
      var tx = character.width * fontScale + tracking;
      canvas.translate(tx, 0);
      index++;
    }
  }

  void _drawTextWithFont(
    DocumentData documentData,
    Font font,
    Canvas canvas,
    int parentAlpha,
  ) {
    var textStyle = lottieDrawable.getTextStyle(font.family, font.style);
    var embeddedFamily = font.embeddedFamily;
    if (embeddedFamily != null && textStyle.fontFamily == font.family) {
      // Glyphs missing from the embedded font come from the app's font.
      textStyle = textStyle.copyWith(
        fontFamily: embeddedFamily,
        fontFamilyFallback: [font.family, ...?textStyle.fontFamilyFallback],
      );
    }
    var text = documentData.text;
    var textDelegate = lottieDrawable.delegates?.text;
    if (textDelegate != null) {
      text = textDelegate(text);
    }
    double textSize;
    if (_textSizeCallbackAnimation?.valueCallback?.isSet ?? false) {
      textSize = _textSizeCallbackAnimation!.value;
    } else if (_textSizeAnimation != null) {
      textSize = _textSizeAnimation!.value;
    } else {
      textSize = documentData.size;
    }
    textStyle = textStyle.copyWith(fontSize: textSize);

    // Calculate tracking
    var tracking = documentData.tracking / 10;
    if (_trackingCallbackAnimation?.valueCallback?.isSet ?? false) {
      tracking += _trackingCallbackAnimation!.value;
    } else if (_trackingAnimation != null) {
      tracking += _trackingAnimation!.value;
    }
    tracking = tracking * textSize / 100.0;

    var delegates = lottieDrawable.delegates;
    if (delegates?.textDirection != null ||
        delegates?.textStyleForRange != null) {
      _drawTextParagraph(
        documentData,
        text,
        textStyle.copyWith(
          letterSpacing: tracking + (textStyle.letterSpacing ?? 0.0),
        ),
        canvas,
        parentAlpha,
      );
      return;
    }

    var textLines = _getWrappedLines(
      text,
      documentData,
      font,
      0.0,
      tracking,
      textStyle,
    );
    _updateRangeIndexes(textLines.map((line) => line.text));
    var lines = textLines.where((line) => line.isDrawn);
    var offsets = _getCharacterOffsets(lines);
    var characterIndexAtStartOfLine = 0;
    for (var (lineIndex, line) in lines.indexed) {
      canvas.save();

      _offsetCanvas(canvas, documentData, lineIndex, line.width);
      _drawFontTextLine(
        line.text,
        textStyle,
        documentData,
        canvas,
        tracking,
        characterIndexAtStartOfLine,
        offsets,
        parentAlpha,
      );

      characterIndexAtStartOfLine += line.text.length;

      canvas.restore();
    }
  }

  void _drawTextParagraph(
    DocumentData documentData,
    String text,
    TextStyle textStyle,
    Canvas canvas,
    int parentAlpha,
  ) {
    var fontSize = textStyle.fontSize!;
    if (text.isEmpty || fontSize <= 0.0) return;

    // Lines stay lineHeight apart when the text size is animated, as in the
    // other renderers.
    if (textStyle.height == null && documentData.lineHeight > 0.0) {
      textStyle = textStyle.copyWith(
        height: documentData.lineHeight / fontSize,
      );
    }
    var delegates = lottieDrawable.delegates;

    _updateRangeIndexes(_getTextLines(text));
    var graphemes = <_Grapheme>[];
    var index = 0;
    var offset = 0;
    for (var character in text.characters) {
      var end = offset + character.length;
      var style = delegates?.textStyleForRange?.call(text, offset, end);
      offset = end;
      _configurePaint(documentData, parentAlpha, index);
      var opacity = _fillPaint.color.a;
      var color = style?.color;
      var normalized = switch (character) {
        '\r\n' || '\r' || '\u0003' => '\n',
        _ => character,
      };
      if (normalized != '\n') index++;
      graphemes.add((
        text: normalized,
        style: style,
        opacity: opacity,
        fill: color == null
            ? _fillPaint.color
            : color.withValues(alpha: color.a * opacity),
        stroke: _strokePaint.strokeWidth > 0.0
            ? _strokePaint.color
            : const Color(0x00000000),
        strokeWidth: _strokePaint.strokeWidth,
      ));
    }

    var decorated = false;
    for (var stroke
        in documentData.strokeOverFill ? [false, true] : [true, false]) {
      var runs = <_ParagraphRun>[];
      for (var grapheme in graphemes) {
        var color = stroke ? grapheme.stroke : grapheme.fill;
        var width = stroke ? grapheme.strokeWidth : 0.0;
        // Compare colors before Paint quantizes them, keeping ligatures intact.
        if (runs.isEmpty ||
            runs.last.color != color ||
            runs.last.width != width ||
            runs.last.opacity != grapheme.opacity ||
            runs.last.style != grapheme.style) {
          runs.add((
            text: StringBuffer(),
            style: grapheme.style,
            opacity: grapheme.opacity,
            color: color,
            width: width,
          ));
        }
        runs.last.text.write(grapheme.text);
      }
      // Backgrounds and shadows are painted once, under the fill and the stroke.
      var styles = [
        for (var run in runs)
          _paragraphRunStyle(
            textStyle.merge(run.style),
            run,
            stroke: stroke,
            decorate: !decorated,
          ),
      ];
      if (!styles.any(_paintsSomething)) continue;
      decorated = true;

      var painter = TextPainter(
        text: TextSpan(
          style: textStyle,
          children: [
            for (var i = 0; i < runs.length; i++)
              TextSpan(text: runs[i].text.toString(), style: styles[i]),
          ],
        ),
        textDirection: delegates?.textDirection ?? _textDirection,
        textAlign: switch (documentData.justification) {
          Justification.leftAlign => TextAlign.left,
          Justification.rightAlign => TextAlign.right,
          Justification.center => TextAlign.center,
        },
      );
      var boxWidth = documentData.boxSize?.dx ?? 0.0;
      painter.layout(maxWidth: boxWidth > 0.0 ? boxWidth : double.infinity);

      canvas.save();
      _offsetCanvas(canvas, documentData, 0, painter.width);
      var baseline = painter.computeDistanceToActualBaseline(
        TextBaseline.alphabetic,
      );
      painter.paint(
        canvas,
        Offset(0.0, -baseline - documentData.baselineShift),
      );
      canvas.restore();
      painter.dispose();
    }
  }

  TextStyle _paragraphRunStyle(
    TextStyle style,
    _ParagraphRun run, {
    required bool stroke,
    required bool decorate,
  }) {
    Color fade(Color color) => color.withValues(alpha: color.a * run.opacity);
    Paint? background;
    if (style.background != null || style.backgroundColor != null) {
      var paint = style.background ?? (Paint()..color = style.backgroundColor!);
      // The copy keeps the shader and filters of the paint.
      background = decorate
          ? (Paint.from(paint)..color = fade(paint.color))
          : (Paint()..color = const Color(0x00000000));
    }
    var decorationColor = style.decorationColor;
    return style.copyWith(
      foreground: Paint()
        ..color = run.color
        ..style = stroke ? PaintingStyle.stroke : PaintingStyle.fill
        ..strokeWidth = run.width,
      background: background,
      shadows: style.shadows == null
          ? null
          : [
              if (decorate)
                for (var shadow in style.shadows!)
                  Shadow(
                    color: fade(shadow.color),
                    offset: shadow.offset,
                    blurRadius: shadow.blurRadius,
                  ),
            ],
      decoration: stroke ? TextDecoration.none : style.decoration,
      decorationColor: decorationColor == null ? null : fade(decorationColor),
    );
  }

  static bool _paintsSomething(TextStyle style) {
    var decoration = style.decoration ?? TextDecoration.none;
    return style.foreground!.color.a > 0.0 ||
        (style.background?.color.a ?? 0.0) > 0.0 ||
        (style.shadows?.any((shadow) => shadow.color.a > 0.0) ?? false) ||
        (decoration != TextDecoration.none &&
            (style.decorationColor?.a ?? 0.0) > 0.0);
  }

  void _offsetCanvas(
    Canvas canvas,
    DocumentData documentData,
    int lineIndex,
    double lineWidth,
  ) {
    var position = documentData.boxPosition;
    var size = documentData.boxSize;
    var lineStartY = position == null
        ? 0
        : documentData.lineHeight + position.dy;
    var lineOffset = lineIndex * documentData.lineHeight + lineStartY;
    var lineStart = position?.dx ?? 0.0;
    var boxWidth = size?.dx ?? 0.0;
    switch (documentData.justification) {
      case Justification.leftAlign:
        canvas.translate(lineStart, lineOffset);
      case Justification.rightAlign:
        canvas.translate(lineStart + boxWidth - lineWidth, lineOffset);
      case Justification.center:
        canvas.translate(
          lineStart + boxWidth / 2.0 - lineWidth / 2.0,
          lineOffset,
        );
    }
  }

  List<Characters> _getTextLines(String text) {
    // Split full text by carriage return character
    var formattedText = text
        .replaceAll('\r\n', '\r')
        .replaceAll('\u0003', '\r')
        .replaceAll('\n', '\r');
    var textLinesArray = formattedText.split('\r');
    return textLinesArray.map((l) => l.characters).toList();
  }

  /// Splits [text] at its line breaks, and wraps the lines in the box of
  /// [documentData] if it has one.
  List<_TextLine> _getWrappedLines(
    String text,
    DocumentData documentData,
    Font font,
    double fontScale,
    double tracking,
    TextStyle? textStyle,
  ) {
    var boxWidth = documentData.boxSize?.dx ?? 0.0;
    var lines = <_TextLine>[];
    for (var textLine in _getTextLines(text)) {
      var subLines = _splitGlyphTextIntoLines(
        textLine,
        boxWidth,
        font,
        fontScale,
        tracking,
        textStyle,
      );
      if (subLines.isEmpty) {
        lines.add((text: Characters.empty, width: 0, isDrawn: false));
      }
      for (var subLine in subLines) {
        // Copied, because the elements are reused for the next line.
        lines.add((text: subLine.text, width: subLine.width, isDrawn: true));
      }
    }
    return lines;
  }

  /// [characterIndexAtStartOfLine] is the index within the overall document of the character
  /// at the start of the line.
  void _drawFontTextLine(
    Characters text,
    TextStyle textStyle,
    DocumentData documentData,
    Canvas canvas,
    double tracking,
    int characterIndexAtStartOfLine,
    List<Offset>? offsets,
    int parentAlpha,
  ) {
    var index = 0;
    for (var char in text) {
      var charString = char;
      _drawCharacterFromFont(
        charString,
        textStyle,
        documentData,
        canvas,
        characterIndexAtStartOfLine + index,
        offsets?[characterIndexAtStartOfLine + index] ?? Offset.zero,
        parentAlpha,
      );
      var textPainter = TextPainter(
        text: TextSpan(text: charString, style: textStyle),
        textDirection: _textDirection,
      );
      textPainter.layout();
      var charWidth = textPainter.width;
      var tx = charWidth + tracking;
      canvas.translate(tx, 0);
      index++;
    }
  }

  List<_TextSubLine> _splitGlyphTextIntoLines(
    Characters textLine,
    double boxWidth,
    Font font,
    double fontScale,
    double tracking,
    TextStyle? textStyle,
  ) {
    var usingGlyphs = textStyle == null;
    var lineCount = 0;

    var currentLineWidth = 0.0;
    var currentLineStartIndex = 0;

    var currentWordStartIndex = 0;
    var currentWordWidth = 0.0;
    var nextCharacterStartsWord = false;

    // The measured size of a space.
    var spaceWidth = 0.0;

    var textPainter = TextPainter(
      text: TextSpan(text: '', style: textStyle),
      textDirection: _textDirection,
    );
    for (var (i, c) in textLine.indexed) {
      double currentCharWidth;
      if (usingGlyphs) {
        var characterHash = FontCharacter.hashFor(c, font.family, font.style);
        var character = _composition.characters[characterHash];
        currentCharWidth = character == null
            ? 0.0
            : character.width * fontScale + tracking;
      } else {
        textPainter.text = TextSpan(text: c, style: textStyle);
        textPainter.layout();
        currentCharWidth = textPainter.width + tracking;
      }

      if (c == ' ') {
        spaceWidth = currentCharWidth;
        nextCharacterStartsWord = true;
      } else if (nextCharacterStartsWord) {
        nextCharacterStartsWord = false;
        currentWordStartIndex = i;
        currentWordWidth = currentCharWidth;
      } else {
        currentWordWidth += currentCharWidth;
      }
      currentLineWidth += currentCharWidth;

      if (boxWidth > 0 && currentLineWidth >= boxWidth) {
        if (c == ' ') {
          // Spaces at the end of a line don't do anything. Ignore it.
          // The next non-space character will hit the conditions below.
          continue;
        }
        var subLine = _ensureEnoughSubLines(++lineCount);
        if (currentWordStartIndex == currentLineStartIndex) {
          // Only word on line is wider than box, start wrapping mid-word.
          var substr = textLine.getRange(currentLineStartIndex, i);
          var trimmed = substr.trim(' '.characters);
          var trimmedSpace = (trimmed.length - substr.length) * spaceWidth;
          subLine.set(
            trimmed,
            currentLineWidth - currentCharWidth - trimmedSpace,
          );
          currentLineStartIndex = i;
          currentLineWidth = currentCharWidth;
          currentWordStartIndex = currentLineStartIndex;
          currentWordWidth = currentCharWidth;
        } else {
          var substr = textLine.getRange(
            currentLineStartIndex,
            currentWordStartIndex - 1,
          );
          var trimmed = substr.trimTrailing(' '.characters);
          var trimmedSpace = (substr.length - trimmed.length) * spaceWidth;
          subLine.set(
            trimmed,
            currentLineWidth - currentWordWidth - trimmedSpace - spaceWidth,
          );
          currentLineStartIndex = currentWordStartIndex;
          currentLineWidth = currentWordWidth;
        }
      }
    }
    if (currentLineWidth > 0) {
      var line = _ensureEnoughSubLines(++lineCount);
      line.set(textLine.getRange(currentLineStartIndex), currentLineWidth);
    }
    return _textSubLines.sublist(0, lineCount);
  }

  /// Elements are reused and not deleted to save allocations.
  _TextSubLine _ensureEnoughSubLines(int numLines) {
    for (var i = _textSubLines.length; i < numLines; i++) {
      _textSubLines.add(_TextSubLine());
    }
    return _textSubLines[numLines - 1];
  }

  void _drawCharacterAsGlyph(
    FontCharacter character,
    double fontScale,
    DocumentData documentData,
    Canvas canvas,
    int indexInDocument,
    Offset offset,
    int parentAlpha,
  ) {
    _configurePaint(documentData, parentAlpha, indexInDocument);
    var contentGroups = _getContentsForCharacter(character);
    for (var j = 0; j < contentGroups.length; j++) {
      var path = contentGroups[j].getPath();
      _matrix.reset();
      _matrix.translateByDouble(
        offset.dx,
        offset.dy - documentData.baselineShift,
        0,
        1,
      );
      _matrix.scaleByDouble(fontScale, fontScale, fontScale, 1);
      path = path.transform(_matrix.storage);
      if (documentData.strokeOverFill) {
        _drawGlyph(path, _fillPaint, canvas);
        _drawGlyph(path, _strokePaint, canvas);
      } else {
        _drawGlyph(path, _strokePaint, canvas);
        _drawGlyph(path, _fillPaint, canvas);
      }
    }
  }

  void _drawGlyph(Path path, Paint paint, Canvas canvas) {
    if (paint.color.a == 0) {
      return;
    }
    if (paint.style == PaintingStyle.stroke && paint.strokeWidth == 0) {
      return;
    }
    canvas.drawPath(path, paint);
  }

  void _drawCharacterFromFont(
    String character,
    TextStyle textStyle,
    DocumentData documentData,
    Canvas canvas,
    int indexInDocument,
    Offset offset,
    int parentAlpha,
  ) {
    _configurePaint(documentData, parentAlpha, indexInDocument);
    if (documentData.strokeOverFill) {
      _drawCharacter(character, textStyle, _fillPaint, canvas, offset);
      _drawCharacter(character, textStyle, _strokePaint, canvas, offset);
    } else {
      _drawCharacter(character, textStyle, _strokePaint, canvas, offset);
      _drawCharacter(character, textStyle, _fillPaint, canvas, offset);
    }
  }

  void _drawCharacter(
    String character,
    TextStyle textStyle,
    Paint paint,
    Canvas canvas,
    Offset offset,
  ) {
    if (paint.color.a == 0) {
      return;
    }
    if (paint.style == PaintingStyle.stroke && paint.strokeWidth == 0) {
      return;
    }

    textStyle = textStyle.copyWith(foreground: paint);

    var painter = TextPainter(
      text: TextSpan(text: character, style: textStyle),
      textDirection: _textDirection,
    );
    painter.layout();
    painter.paint(canvas, offset.translate(0, -textStyle.fontSize!));
  }

  List<ContentGroup> _getContentsForCharacter(FontCharacter character) {
    if (_contentsForCharacter.containsKey(character)) {
      return _contentsForCharacter[character]!;
    }
    var shapes = character.shapes;
    var size = shapes.length;
    var contents = <ContentGroup>[];
    for (var i = 0; i < size; i++) {
      var sg = shapes[i];
      contents.add(ContentGroup(lottieDrawable, this, sg));
    }
    _contentsForCharacter[character] = contents;
    return contents;
  }

  @override
  void addValueCallback<T>(T property, LottieValueCallback<T>? callback) {
    super.addValueCallback(property, callback);
    if (property == LottieProperty.color) {
      if (_colorCallbackAnimation != null) {
        removeAnimation(_colorCallbackAnimation);
      }

      if (callback == null) {
        _colorCallbackAnimation = null;
      } else {
        _colorCallbackAnimation = ValueCallbackKeyframeAnimation(
          callback as LottieValueCallback<Color>,
          const Color(0x00000000),
        )..addUpdateListener(invalidateSelf);
        addAnimation(_colorCallbackAnimation);
      }
    } else if (property == LottieProperty.strokeColor) {
      if (_strokeColorCallbackAnimation != null) {
        removeAnimation(_strokeColorCallbackAnimation);
      }

      if (callback == null) {
        _strokeColorCallbackAnimation = null;
      } else {
        _strokeColorCallbackAnimation = ValueCallbackKeyframeAnimation(
          callback as LottieValueCallback<Color>,
          const Color(0x00000000),
        )..addUpdateListener(invalidateSelf);
        addAnimation(_strokeColorCallbackAnimation);
      }
    } else if (property == LottieProperty.strokeWidth) {
      if (_strokeWidthCallbackAnimation != null) {
        removeAnimation(_strokeWidthCallbackAnimation);
      }

      if (callback == null) {
        _strokeWidthCallbackAnimation = null;
      } else {
        _strokeWidthCallbackAnimation = ValueCallbackKeyframeAnimation(
          callback as LottieValueCallback<double>,
          0,
        )..addUpdateListener(invalidateSelf);
        addAnimation(_strokeWidthCallbackAnimation);
      }
    } else if (property == LottieProperty.textTracking) {
      if (_trackingCallbackAnimation != null) {
        removeAnimation(_trackingCallbackAnimation);
      }

      if (callback == null) {
        _trackingCallbackAnimation = null;
      } else {
        _trackingCallbackAnimation = ValueCallbackKeyframeAnimation(
          callback as LottieValueCallback<double>,
          0,
        )..addUpdateListener(invalidateSelf);
        addAnimation(_trackingCallbackAnimation);
      }
    } else if (property == LottieProperty.textSize) {
      if (_textSizeCallbackAnimation != null) {
        removeAnimation(_textSizeCallbackAnimation);
      }

      if (callback == null) {
        _textSizeCallbackAnimation = null;
      } else {
        _textSizeCallbackAnimation = ValueCallbackKeyframeAnimation(
          callback as LottieValueCallback<double>,
          10,
        )..addUpdateListener(invalidateSelf);
        addAnimation(_textSizeCallbackAnimation);
      }
    } else if (property == LottieProperty.text) {
      if (callback != null) {
        _textAnimation.setStringValueCallback(
          callback as LottieValueCallback<String>,
        );
      }
    }
  }
}

typedef _Grapheme = ({
  String text,
  TextStyle? style,
  double opacity,
  Color fill,
  Color stroke,
  double strokeWidth,
});

typedef _ParagraphRun = ({
  StringBuffer text,
  TextStyle? style,
  double opacity,
  Color color,
  double width,
});

/// A line that is not drawn is empty: it takes no room, but a range can count it.
typedef _TextLine = ({Characters text, double width, bool isDrawn});

class _TextSubLine {
  Characters text = Characters.empty;
  double width = 0.0;

  void set(Characters text, double width) {
    this.text = text;
    this.width = width;
  }
}
