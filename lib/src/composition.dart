import 'dart:math';
import 'dart:typed_data';

import 'package:archive/archive.dart';
import 'package:flutter/widgets.dart';
import 'package:path/path.dart' as p;

import 'frame_rate.dart';
import 'lottie_image_asset.dart';
import 'model/font.dart';
import 'model/font_character.dart';
import 'model/layer/layer.dart';
import 'model/marker.dart';
import 'parser/lottie_composition_parser.dart';
import 'parser/moshi/json_reader.dart';
import 'parser/slots_parser.dart';
import 'performance_tracker.dart';
import 'providers/load_image.dart';
import 'utils.dart';

typedef WarningCallback = void Function(String);

/// A function that knows how to transform a list of bytes to a `LottieComposition`
typedef LottieDecoder = Future<LottieComposition?> Function(List<int> bytes);

class CompositionParameters {
  MutableRectangle<int> bounds = MutableRectangle<int>(0, 0, 0, 0);
  double startFrame = 0.0;
  double endFrame = 0;
  double frameRate = 0;
  final layers = <Layer>[];
  final layerMap = <int, Layer>{};
  final precomps = <String, List<Layer>>{};
  final images = <String, LottieImageAsset>{};
  final characters = <int, FontCharacter>{};
  final fonts = <String, Font>{};
  final markers = <Marker>[];

  /// The property of each slot, as JSON bytes, by slot id.
  var slots = const <String, List<int>>{};

  /// Whether a property had the id of a slot that wasn't known yet.
  bool hasUnresolvedSlotIds = false;

  /// Whether one of these properties has no value of its own.
  bool needsSlots = false;

  /// Whether the file was saved after lottie-web processed it (`__complete`):
  /// the tangents of its paths are absolute, not relative to their vertex.
  bool hasAbsoluteTangents = false;

  static CompositionParameters forComposition(LottieComposition composition) =>
      composition._parameters;
}

class LottieComposition {
  static LottieComposition parseJsonBytes(List<int> bytes) {
    var start = 0;
    // A UTF-8 byte order mark is not part of the JSON.
    if (bytes case [0xEF, 0xBB, 0xBF, ...]) start = 3;
    if (bytes.length - start < 2) {
      throw _tooShortException(bytes);
    }
    var composition = _parse(bytes, start);
    var parameters = composition._parameters;
    if ((parameters.hasUnresolvedSlotIds && parameters.slots.isNotEmpty) ||
        parameters.hasAbsoluteTangents) {
      // The slots or `__complete` come after properties that depend on them in
      // the file: parse it again with both known from the start.
      composition = _parse(
        bytes,
        start,
        slots: parameters.slots,
        hasAbsoluteTangents: parameters.hasAbsoluteTangents,
      );
    }
    return composition;
  }

  static LottieComposition _parse(
    List<int> bytes,
    int start, {
    Map<String, List<int>> slots = const {},
    bool hasAbsoluteTangents = false,
  }) {
    var composition = LottieComposition._();
    composition._parameters
      ..slots = slots
      ..hasAbsoluteTangents = hasAbsoluteTangents;
    var reader = JsonReader.fromBytes(bytes, start);
    try {
      return LottieCompositionParser.parse(composition, reader);
    } catch (e) {
      var parameters = composition._parameters;
      if (parameters.needsSlots && parameters.slots.isEmpty) {
        // The slots can come later in the file than the property that failed.
        slots = SlotsParser.find(JsonReader.fromBytes(bytes, start));
        if (slots.isNotEmpty) {
          return _parse(
            bytes,
            start,
            slots: slots,
            hasAbsoluteTangents: hasAbsoluteTangents,
          );
        }
      }
      // The first scope is the document: without another one, the animation
      // has not started.
      if (reader.stackSize == 1) {
        if (reader.isExhausted && e is! JsonDataException) {
          throw _tooShortException(bytes);
        }
        throw JsonDataException(
          'Expected an animation but the content is not a JSON object '
          '(length: ${bytes.length})',
        );
      }
      if (!reader.isExhausted) rethrow;
      throw JsonDataException(
        'The animation is incomplete: its content ends after '
        '${bytes.length} bytes at path ${reader.getPath()}',
      );
    }
  }

  static JsonDataException _tooShortException(List<int> bytes) =>
      JsonDataException(
        'Expected an animation but the content is empty or too short '
        '(length: ${bytes.length})',
      );

  static Future<LottieComposition> fromByteData(
    ByteData data, {
    LottieDecoder? decoder,
  }) {
    return fromBytes(data.buffer.asUint8List(), decoder: decoder);
  }

  static Future<LottieComposition> fromBytes(
    List<int> bytes, {
    LottieDecoder? decoder,
  }) async {
    decoder ??= decodeZip;

    var compositionFuture = await decoder(bytes);
    if (compositionFuture != null) {
      return compositionFuture;
    }
    return parseJsonBytes(bytes);
  }

  static Future<LottieComposition?> decodeZip(
    List<int> bytes, {
    LottieImageProviderFactory? imageProviderFactory,
    ArchiveFile? Function(List<ArchiveFile>)? filePicker,
  }) async {
    if (bytes case [0x50, 0x4B, ...]) {
      var archive = _decodeArchive(bytes);

      ArchiveFile? jsonFile;
      if (filePicker != null) {
        jsonFile = filePicker(archive.files);
      }
      // The animations are in "a/" in dotLottie 2.0, "animations/" in 1.0.
      jsonFile ??= archive.files.firstWhereOrNull(
        (e) =>
            (e.name.startsWith('a/') || e.name.startsWith('animations/')) &&
            e.name.endsWith('.json'),
      );
      jsonFile ??= archive.files.firstWhereOrNull(
        (e) =>
            e.name.endsWith('.json') && p.basename(e.name) != 'manifest.json',
      );
      if (jsonFile == null) {
        throw JsonDataException(
          archive.files.isEmpty
              ? 'Expected an archive with an animation but it is empty, '
                    'incomplete or damaged (length: ${bytes.length})'
              : 'Expected an animation (.json) in the archive but none of its '
                    'files is one (files: ${archive.files.length})',
        );
      }

      var composition = parseJsonBytes(jsonFile.content);

      await loadImages(composition.images.values, (image) async {
        var imagePath = p.posix.join(image.dirName, image.fileName);
        var found = archive.files.firstWhereOrNull(
          (f) =>
              _normalizeArchivePath(f.name) == _normalizeArchivePath(imagePath),
        );

        ImageProvider? provider;
        if (imageProviderFactory != null) {
          provider = imageProviderFactory(image);
        }

        if (provider != null) {
          image.loadedImage = await loadImage(composition, image, provider);
        }

        if (found != null) {
          image.loadedImage ??= await loadImage(
            composition,
            image,
            MemoryImage(found.content),
          );
        }
      });

      var fontFiles = {
        for (var file in archive.files)
          if (_fontExtensions.contains(p.extension(file.name).toLowerCase()))
            p.basenameWithoutExtension(file.name).toLowerCase(): file,
      };
      for (var font in composition.fonts.values) {
        var file =
            fontFiles[font.name.toLowerCase()] ??
            fontFiles[font.family.toLowerCase()];
        if (file != null) {
          composition._fontsToLoad.add(FontToLoad(file.content, font));
        }
      }
      return composition;
    }
    return null;
  }

  static Archive _decodeArchive(List<int> bytes) {
    // The record that ends a zip takes at least 22 bytes.
    if (bytes.length < 22) return Archive();
    try {
      return ZipDecoder().decodeBytes(bytes);
    } on RangeError catch (_) {
      // ZipDecoder can read past the end when that record is incomplete.
      return Archive();
    }
  }

  static const _fontExtensions = {'.ttf', '.otf'};

  static String _normalizeArchivePath(String path) {
    var normalized = p.posix.normalize(path).toLowerCase();
    if (normalized.startsWith('/')) {
      normalized = normalized.substring(1);
    }
    return normalized;
  }

  static Future<LottieComposition?> decodeGZip(List<int> bytes) async {
    if (bytes case [31, 139, ...]) {
      List<int> decodedBytes;
      try {
        decodedBytes = GZipDecoder().decodeBytes(bytes);
      } on RangeError catch (_) {
        // On the web, GZipDecoder reads past the end of an incomplete gzip.
        throw JsonDataException(
          'Expected a gzip with an animation but it is incomplete or damaged '
          '(length: ${bytes.length})',
        );
      }
      return LottieComposition.parseJsonBytes(decodedBytes);
    }
    return null;
  }

  LottieComposition._();

  final _performanceTracker = PerformanceTracker();
  // This is stored as a set to avoid duplicates.
  final _warnings = <String>{};

  /// Map of font names to fonts */
  final _parameters = CompositionParameters();

  /// Used to determine if an animation can be drawn with hardware acceleration.
  bool hasDashPattern = false;

  /// Counts the number of mattes and masks. Before Android switched to SKIA
  /// for drawing in Oreo (API 28), using hardware acceleration with mattes and masks
  /// was only faster until you had ~4 masks after which it would actually become slower.
  int _maskAndMatteCount = 0;

  final _fontsToLoad = <FontToLoad>[];

  WarningCallback? onWarning;

  void addWarning(String warning) {
    var isNew = _warnings.add(warning);
    if (isNew) {
      onWarning?.call(warning);
    }
  }

  void incrementMatteOrMaskCount(int amount) {
    _maskAndMatteCount += amount;
  }

  /// Used to determine if an animation can be drawn with hardware acceleration.
  int get maskAndMatteCount => _maskAndMatteCount;

  List<String> get warnings => _warnings.toList();

  bool get performanceTrackingEnabled => _performanceTracker.enabled;
  set performanceTrackingEnabled(bool enabled) {
    _performanceTracker.enabled = enabled;
  }

  PerformanceTracker get performanceTracker => _performanceTracker;

  Layer? layerModelForId(int id) {
    return _parameters.layerMap[id];
  }

  Rectangle<int> get bounds => _parameters.bounds;

  Duration get duration {
    return Duration(milliseconds: (seconds * 1000).round());
  }

  double get seconds => durationFrames / frameRate;

  double get startFrame => _parameters.startFrame;

  double get endFrame => _parameters.endFrame;

  double get frameRate => _parameters.frameRate;

  List<Layer> get layers => _parameters.layers;

  List<Layer>? getPrecomps(String? id) {
    return _parameters.precomps[id];
  }

  Map<int, FontCharacter> get characters => _parameters.characters;

  Map<String, Font> get fonts => _parameters.fonts;

  List<Marker> get markers => _parameters.markers;

  Marker? getMarker(String markerName) {
    for (var i = 0; i < markers.length; i++) {
      var marker = markers[i];
      if (marker.matchesName(markerName)) {
        return marker;
      }
    }
    return null;
  }

  bool get hasImages {
    return images.isNotEmpty;
  }

  Map<String, LottieImageAsset> get images {
    return _parameters.images;
  }

  /// Number of frames in the animation
  double get durationFrames => endFrame - startFrame;

  /// The progress at which [frame] plays, as `Keyframe.startProgress` gives
  /// it for a keyframe on that frame.
  double progressOfFrame(double frame) => (frame - startFrame) / durationFrames;

  /// Returns a "rounded" progress value according to the frameRate
  double roundProgress(double progress, {required FrameRate frameRate}) {
    var fps = frameRate.resolveFps(this.frameRate);
    if (fps == null) {
      return progress;
    }

    var noOffsetDurationFrames = durationFrames + 0.01;
    var totalFrameCount = (noOffsetDurationFrames / this.frameRate) * fps;
    // The epsilon absorbs the float error of adding back the 0.01 offset
    // (e.g. 69.99 - 10 + 0.01 == 59.99999999999999).
    var frameIndex = (totalFrameCount * progress + 1e-6).toInt();
    // Back to a composition frame, then to a progress relative to
    // durationFrames (which excludes the 0.01 offset) with the same expression
    // as the keyframes' progress, so that a frame lands exactly on the
    // keyframes placed on it.
    var frame = fps == this.frameRate
        ? frameIndex.toDouble()
        : frameIndex * this.frameRate / fps;
    var roundedProgress = min(frame / durationFrames, 1.0);
    assert(
      roundedProgress >= 0 && roundedProgress <= 1,
      'Progress is $roundedProgress',
    );
    return roundedProgress;
  }

  @override
  String toString() {
    final sb = StringBuffer('LottieComposition:\n');
    for (var layer in layers) {
      sb.write(layer.toStringWithPrefix('\t'));
    }
    return sb.toString();
  }
}

class FontToLoad {
  final Uint8List bytes;
  final Font font;

  FontToLoad(this.bytes, this.font);

  static List<FontToLoad>? getAndClear(LottieComposition composition) {
    if (composition._fontsToLoad.isNotEmpty) {
      var fonts = composition._fontsToLoad.toList();
      composition._fontsToLoad.clear();
      return fonts;
    }
    return null;
  }
}
