import 'dart:convert';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/rendering.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lottie/lottie.dart';
import 'package:lottie/src/lottie_drawable.dart' show RenderCacheContext;
import 'package:lottie/src/model/layer/composition_layer.dart';
import 'package:lottie/src/parser/layer_parser.dart';
import 'package:lottie/src/render_cache/store_raster.dart';

const _white = Color(0xFFFFFFFF);
const _black = Color(0xFF000000);
const _orange = Color(0xFFFF8800);

const _yellow = 0xFFCC33;
const _red = 0xE63333;

const _multiply = 1;
const _difference = 10;

const _rect = Rect.fromLTWH(0, 0, 100, 100);

typedef _Json = Map<String, Object?>;

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  for (var (cacheName, renderCache) in [
    ('no RenderCache', null),
    ('RenderCache.drawingCommands', RenderCache.drawingCommands),
    ('RenderCache.raster', RenderCache.raster),
    ('a full RenderCache.raster', const RenderCacheRaster(maxMemory: 1)),
  ]) {
    testWidgets('A blend mode ignores what is behind the widget '
        'with $cacheName', (tester) async {
      for (var mode = 1; mode <= 16; mode++) {
        var composition = await _load([_shape(bm: mode)]);
        for (var background in [_white, _black, _orange]) {
          var pixels = await _capture(
            tester,
            RawLottie(composition: composition, renderCache: renderCache),
            background: background,
          );
          _expectColor(pixels, 50, 50, _yellow, 'mode $mode on $background');
          _expectColor(pixels, 5, 5, _rgb(background), 'mode $mode');
        }
      }
    });
  }

  test('A blend mode still applies between the layers', () async {
    var composition = await _load([
      _shape(bm: _multiply, x: 40, width: 50),
      _shape(width: 50, color: [0.9, 0.2, 0.2]),
    ]);
    for (var background in [_white, _black, _orange]) {
      var pixels = await _draw(LottieDrawable(composition), background);
      _expectColor(pixels, 25, 50, _red);
      _expectColor(pixels, 50, 50, 0xE6290A);
      _expectColor(pixels, 75, 50, _yellow);
    }
  });

  test('A blend mode in a pre-composition applies to the layers below the '
      'pre-composition', () async {
    var composition = await _load(
      [
        _precomp(),
        _shape(y: 50, height: 40, color: [0.2, 0.4, 0.9]),
      ],
      precomp: [_shape(bm: _multiply)],
    );
    for (var background in [_white, _black, _orange]) {
      var pixels = await _draw(LottieDrawable(composition), background);
      _expectColor(pixels, 50, 30, _yellow);
      _expectColor(pixels, 50, 70, 0x33522E);
    }
  });

  group('An animation with a blend mode is drawn like on a transparent '
      'background', () {
    var below = _shape(width: 50, color: [0.9, 0.2, 0.2]);
    var precomp = [_shape(bm: _difference, x: 40, width: 50)];

    for (var (name, layers) in [
      ('with an opacity', [_shape(bm: _difference, opacity: 50), below]),
      (
        'with a mask',
        [
          _shape(
            bm: _difference,
            extra: {
              'hasMask': true,
              'masksProperties': [_mask(30, 30, 40, 40)],
            },
          ),
          below,
        ],
      ),
      (
        'with a matte',
        [
          _shape(x: 30, width: 40, extra: {'td': 1}),
          _shape(bm: _difference, extra: {'tt': 1}),
          below,
        ],
      ),
      (
        'with a blur',
        [
          _shape(bm: _difference, effects: [_blur]),
          below,
        ],
      ),
      (
        'with a shadow',
        [
          _shape(bm: _difference, effects: [_shadow]),
          below,
        ],
      ),
      (
        'with a Fill effect',
        [
          _shape(bm: _difference, effects: [_fill]),
          below,
        ],
      ),
      (
        'on a layer that leaves the composition',
        [_shape(bm: _difference, x: 60, width: 90, height: 90), below],
      ),
      ('in a pre-composition', [_precomp(), below]),
      ('in a pre-composition without a size', [_precomp(size: null), below]),
      ('in a translucent pre-composition', [_precomp(opacity: 50), below]),
      ('on a pre-composition', [_precomp(bm: _multiply), below]),
      ('on the lowest layer', [below, _shape(bm: _difference)]),
    ]) {
      test(name, () async {
        var composition = await _load(layers, precomp: precomp);
        var transparent = await _pixels((canvas) {
          LottieDrawable(composition).compositionLayer
              .draw(canvas, Matrix4.identity(), parentAlpha: 255);
        });
        for (var background in [_white, _black, _orange]) {
          _expectSame(
            await _draw(LottieDrawable(composition), background),
            _over(transparent, background),
          );
        }
      });
    }
  });

  group('A blend mode ignores what is behind a widget', () {
    for (var (name, wrap) in <(String, Widget Function(Widget))>[
      ('rotated', (child) => Transform.rotate(angle: 0.5, child: child)),
      ('scaled', (child) => Transform.scale(scale: 1.7, child: child)),
      ('translucent', (child) => Opacity(opacity: 0.5, child: child)),
      (
        'smaller than its animation',
        (child) => Center(child: SizedBox(width: 40, height: 60, child: child)),
      ),
    ]) {
      testWidgets(name, (tester) async {
        var composition = await _load([
          _shape(bm: _difference, effects: [_shadow]),
          _shape(width: 50, color: [0.9, 0.2, 0.2]),
        ]);
        for (var fit in [BoxFit.contain, BoxFit.cover]) {
          for (var renderCache in [null, RenderCache.drawingCommands]) {
            Future<ByteData> capture(Color background) => _capture(
              tester,
              wrap(
                RawLottie(
                  composition: composition,
                  fit: fit,
                  renderCache: renderCache,
                ),
              ),
              background: background,
            );
            var transparent = await capture(const Color(0x00000000));
            _expectColor(transparent, 50, 50, isNot(0));
            for (var background in [_white, _orange]) {
              _expectSame(
                await capture(background),
                _over(transparent, background),
              );
            }
          }
        }
      });
    }
  });

  group('The animation is drawn in a buffer', () {
    Future<(int, int)> buffers(
      List<_Json> layers, {
      List<_Json>? precomp,
      double progress = 0,
    }) async {
      var drawable = LottieDrawable(await _load(layers, precomp: precomp))
        ..setProgress(progress);
      var isolated = _BufferCountingCanvas();
      drawable.draw(isolated, _rect);
      var layersOnly = _BufferCountingCanvas();
      drawable.compositionLayer.draw(
        layersOnly,
        Matrix4.identity(),
        parentAlpha: 255,
      );
      return (isolated.buffers, layersOnly.buffers);
    }

    test('once, when a layer has a blend mode', () async {
      expect(await buffers([_shape(bm: _multiply)]), (2, 1));
      expect(await buffers([_shape(bm: _multiply), _shape(bm: _difference)]), (
        3,
        2,
      ));
      expect(await buffers([_precomp()], precomp: [_shape(bm: _multiply)]), (
        2,
        1,
      ));
      expect(await buffers([_precomp(bm: _multiply)], precomp: [_shape()]), (
        2,
        1,
      ));
    });

    testWidgets('but not with RenderCache.raster', (tester) async {
      await tester.pumpWidget(const SizedBox.expand());
      var drawable = _SpyDrawable(await _load([_shape(bm: _multiply)]));
      for (var (renderCache, saveCount) in [
        (RenderCache.raster, 1),
        (RenderCache.drawingCommands, 2),
      ]) {
        drawable.draw(
          Canvas(ui.PictureRecorder()),
          _rect,
          renderCache: RenderCacheContext(
            cache: renderCache.acquire(drawable),
            renderBox: tester.renderObject(find.byType(SizedBox)),
            devicePixelRatio: 1,
          ),
        );
        renderCache.release(drawable);
        expect(drawable.compositionLayer.saveCounts, [saveCount]);
        drawable.compositionLayer.saveCounts.clear();
      }
    });

    test('only while the layer is visible', () async {
      var layers = [
        _shape(bm: _multiply, extra: {'ip': 20, 'op': 40}),
        _shape(),
      ];
      expect(await buffers(layers, progress: 0.1), (0, 0));
      expect(await buffers(layers, progress: 0.5), (2, 1));
      expect(await buffers(layers, progress: 0.9), (0, 0));
    });

    test('only while the pre-composition of the layer is visible', () async {
      var layers = [
        _precomp(extra: {'ip': 20, 'op': 40}),
        _shape(),
      ];
      var precomp = [_shape(bm: _multiply)];
      expect(await buffers(layers, precomp: precomp, progress: 0.1), (0, 0));
      expect(await buffers(layers, precomp: precomp, progress: 0.5), (2, 1));
    });

    test('never, without a blend mode that shows', () async {
      expect(await buffers([_shape(), _shape()]), (0, 0));
      expect(await buffers([_precomp()], precomp: [_shape()]), (0, 0));
      expect(
        await buffers([
          _shape(bm: _multiply, extra: {'hd': true}),
          _shape(),
        ]),
        (0, 0),
      );
      expect(
        await buffers([
          _shape(bm: _multiply, extra: {'td': 1}),
          _shape(),
        ]),
        (0, 0),
      );
      expect(
        await buffers([
          _shape(bm: _multiply, extra: {'td': 1}),
          _shape(extra: {'tt': 1}),
        ]),
        (3, 3),
      );
    });
  });
}

class _SpyDrawable extends LottieDrawable {
  _SpyDrawable(super.composition);

  @override
  late final _SpyLayer compositionLayer = _SpyLayer(this);
}

/// Records how many times its canvas is already saved when it is drawn.
class _SpyLayer extends CompositionLayer {
  final saveCounts = <int>[];

  _SpyLayer(LottieDrawable drawable)
    : super(
        drawable,
        LayerParser.parse(drawable.composition),
        drawable.composition.layers,
        drawable.composition,
      );

  @override
  void draw(Canvas canvas, Matrix4 parentMatrix, {required int parentAlpha}) {
    saveCounts.add(canvas.getSaveCount());
    super.draw(canvas, parentMatrix, parentAlpha: parentAlpha);
  }
}

class _BufferCountingCanvas extends TestRecordingCanvas {
  int get buffers =>
      invocations.where((i) => i.invocation.memberName == #saveLayer).length;

  @override
  Rect getLocalClipBounds() => _rect;
}

Future<ByteData> _draw(LottieDrawable drawable, Color background) =>
    _pixels((canvas) {
      canvas.drawColor(background, BlendMode.src);
      drawable.draw(canvas, _rect);
    });

Future<ByteData> _pixels(void Function(Canvas canvas) draw) async {
  var recorder = ui.PictureRecorder();
  draw(Canvas(recorder));
  var image = await recorder.endRecording().toImage(100, 100);
  return (await image.toByteData())!;
}

Future<ByteData> _capture(
  WidgetTester tester,
  Widget child, {
  required Color background,
}) async {
  tester.view.physicalSize = const Size(100, 100);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    RepaintBoundary(
      key: const Key('capture'),
      child: ColoredBox(color: background, child: child),
    ),
  );
  var boundary = tester.renderObject<RenderRepaintBoundary>(
    find.byKey(const Key('capture')),
  );
  return (await tester.runAsync(() async {
    var image = await boundary.toImage();
    return (await image.toByteData())!;
  }))!;
}

/// The premultiplied [pixels] on top of an opaque [background].
ByteData _over(ByteData pixels, Color background) {
  var rgb = _rgb(background);
  var result = ByteData(pixels.lengthInBytes);
  for (var i = 0; i < pixels.lengthInBytes; i += 4) {
    var rest = 255 - pixels.getUint8(i + 3);
    for (var c = 0; c < 3; c++) {
      var behind = (rgb >> (16 - 8 * c)) & 0xFF;
      result.setUint8(
        i + c,
        (pixels.getUint8(i + c) + behind * rest / 255).round().clamp(0, 255),
      );
    }
    result.setUint8(i + 3, 255);
  }
  return result;
}

int _rgb(Color color) => color.toARGB32() & 0xFFFFFF;

void _expectColor(
  ByteData pixels,
  int x,
  int y,
  Object expected, [
  String? reason,
]) {
  var actual = pixels.getUint32((y * 100 + x) * 4) >> 8;
  if (expected is int) {
    for (var shift in [16, 8, 0]) {
      expect(
        (actual >> shift) & 0xFF,
        closeTo((expected >> shift) & 0xFF, 2),
        reason:
            '${actual.toRadixString(16)} instead of '
            '${expected.toRadixString(16)} at $x,$y ${reason ?? ''}',
      );
    }
  } else {
    expect(actual, expected, reason: reason);
  }
}

void _expectSame(ByteData actual, ByteData expected) {
  var largest = 0;
  for (var i = 0; i < actual.lengthInBytes; i++) {
    var difference = (actual.getUint8(i) - expected.getUint8(i)).abs();
    if (difference > largest) largest = difference;
  }
  expect(largest, lessThanOrEqualTo(3));
}

Future<LottieComposition> _load(
  List<_Json> layers, {
  List<_Json>? precomp,
}) async => LottieComposition.parseJsonBytes(
  utf8.encode(
    jsonEncode({
      'v': '5.13.0',
      'fr': 60,
      'ip': 0,
      'op': 60,
      'w': 100,
      'h': 100,
      'assets': [
        if (precomp != null) {'id': 'precomp', 'layers': precomp},
      ],
      'layers': layers,
    }),
  ),
);

_Json _layer(int type, int bm, num opacity) => {
  'ty': type,
  'nm': 'Layer',
  'ip': 0,
  'op': 60,
  'st': 0,
  'sr': 1,
  'bm': bm,
  'ks': {
    'o': _value(opacity),
    'r': _value(0),
    'p': _value([0, 0, 0]),
    'a': _value([0, 0, 0]),
    's': _value([100, 100, 100]),
  },
};

_Json _precomp({
  int bm = 0,
  num opacity = 100,
  int? size = 100,
  _Json extra = const {},
}) => {
  ..._layer(0, bm, opacity),
  'refId': 'precomp',
  if (size != null) ...{'w': size, 'h': size},
  ...extra,
};

_Json _shape({
  int bm = 0,
  double x = 10,
  double y = 10,
  double width = 80,
  double height = 80,
  List<double> color = const [1, 0.8, 0.2],
  num opacity = 100,
  List<_Json> effects = const [],
  _Json extra = const {},
}) => {
  ..._layer(4, bm, opacity),
  if (effects.isNotEmpty) 'ef': effects,
  'shapes': [
    {
      'ty': 'rc',
      'd': 1,
      's': _value([width, height]),
      'p': _value([x + width / 2, y + height / 2]),
      'r': _value(0),
    },
    {
      'ty': 'fl',
      'c': _value([...color, 1]),
      'o': _value(100),
      'r': 1,
    },
  ],
  ...extra,
};

_Json _mask(double x, double y, double width, double height) => {
  'inv': false,
  'mode': 'a',
  'pt': _value({
    'c': true,
    'v': [
      [x, y],
      [x + width, y],
      [x + width, y + height],
      [x, y + height],
    ],
    'i': List.filled(4, [0, 0]),
    'o': List.filled(4, [0, 0]),
  }),
  'o': _value(100),
  'x': _value(0),
};

final _blur = {
  'ty': 29,
  'nm': 'Gaussian Blur',
  'ef': [
    {'ty': 0, 'nm': 'Blurriness', 'v': _value(15)},
    {'ty': 7, 'nm': 'Blur Dimensions', 'v': _value(1)},
    {'ty': 7, 'nm': 'Repeat Edge Pixels', 'v': _value(0)},
  ],
};

final _shadow = {
  'ty': 25,
  'nm': 'Drop Shadow',
  'ef': [
    {
      'ty': 2,
      'nm': 'Shadow Color',
      'v': _value([0, 0.5, 0, 1]),
    },
    {'ty': 0, 'nm': 'Opacity', 'v': _value(255)},
    {'ty': 0, 'nm': 'Direction', 'v': _value(135)},
    {'ty': 0, 'nm': 'Distance', 'v': _value(12)},
    {'ty': 0, 'nm': 'Softness', 'v': _value(5)},
  ],
};

final _fill = {
  'ty': 21,
  'nm': 'Fill',
  'ef': [
    {'ty': 10, 'nm': 'Fill Mask', 'v': _value(0)},
    {'ty': 7, 'nm': 'All Masks', 'v': _value(0)},
    {
      'ty': 2,
      'nm': 'Color',
      'v': _value([0.2, 0.4, 0.9, 1]),
    },
    {'ty': 7, 'nm': 'Invert', 'v': _value(0)},
    {'ty': 0, 'nm': 'Horizontal Feather', 'v': _value(0)},
    {'ty': 0, 'nm': 'Vertical Feather', 'v': _value(0)},
    {'ty': 0, 'nm': 'Opacity', 'v': _value(1)},
  ],
};

_Json _value(Object value) => {'a': 0, 'k': value};
