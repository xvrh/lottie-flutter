import 'dart:convert';
import 'dart:typed_data';
import 'dart:ui';

import 'package:archive/archive.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lottie/lottie.dart';
import 'package:lottie/src/lottie_drawable.dart' show RenderCacheContext;
import 'package:lottie/src/model/layer/image_layer.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('An image is drawn with the size of the JSON', () {
    for (var (name, size) in _sizes) {
      test('when the image of the JSON is $name', () async {
        var composition = await _load(
          _animation([_imageLayer()], image: _dataUri(await _png(size))),
        );

        expect(_drawnArea(await _draw(composition)), _declaredArea);
      });

      test('when the image of the zip is $name', () async {
        var archive = Archive()
          ..addFile(
            ArchiveFile.bytes(
              'data.json',
              _encode(_animation([_imageLayer()])),
            ),
          )
          ..addFile(ArchiveFile.bytes('image.png', await _png(size)));
        var composition = await LottieComposition.fromBytes(
          ZipEncoder().encodeBytes(archive),
        );

        expect(_drawnArea(await _draw(composition)), _declaredArea);
      });

      test('when the image of imageProviderFactory is $name', () async {
        var image = MemoryImage(await _png(size));
        var composition = await _load(
          _animation([_imageLayer()]),
          imageProviderFactory: (_) => image,
        );

        expect(_drawnArea(await _draw(composition)), _declaredArea);
      });
    }

    test('when imageProviderFactory returns a ResizeImage', () async {
      var image = MemoryImage(await _png(const Size(100, 100)));
      var composition = await _load(
        _animation([_imageLayer()]),
        imageProviderFactory: (_) => ResizeImage(image, width: 30),
      );

      expect(composition.images['image']!.loadedImage!.width, 30);
      expect(_drawnArea(await _draw(composition)), _declaredArea);
    });

    test('when LottieDelegates.image returns the image of the JSON', () async {
      var composition = await _load(
        _animation([
          _imageLayer(),
        ], image: _dataUri(await _png(const Size(50, 50)))),
      );
      var pixels = await _draw(
        composition,
        delegates: LottieDelegates(
          image: (composition, asset) => asset.loadedImage,
        ),
      );

      expect(_drawnArea(pixels), _declaredArea);
    });
  });

  for (var (name, size) in const [
    ('wide', Size(300, 100)),
    ('tall', Size(100, 300)),
    ('wide and small', Size(60, 20)),
    ('tall and large', Size(200, 600)),
  ]) {
    test('The middle of a $name image fills its area', () async {
      var isWide = size.width > size.height;
      var third = isWide ? size.width / 3 : size.height / 3;
      var image = await _image(size, (canvas) {
        for (var (i, color) in const [_red, _green, _blue].indexed) {
          canvas.drawRect(
            isWide
                ? Rect.fromLTWH(i * third, 0, third, size.height)
                : Rect.fromLTWH(0, i * third, size.width, third),
            Paint()..color = color,
          );
        }
      });
      var composition = await _load(_animation([_imageLayer()]));
      composition.images['image']!.loadedImage = image;
      var pixels = await _draw(composition);

      expect(_drawnArea(pixels), _declaredArea);
      // Scaled up, the colors blend at the edges of the thirds.
      for (var offset in const [
        Offset(54, 54),
        Offset(145, 54),
        Offset(100, 100),
        Offset(54, 145),
        Offset(145, 145),
      ]) {
        expect(_colorAt(pixels, offset), _green, reason: '$offset');
      }
    });
  }

  for (var (name, size) in _sizes) {
    test(
      'The image of a delegate keeps its own size when it is $name',
      () async {
        var image = await _solidImage(size);
        var composition = await _load(
          _animation([
            _imageLayer(),
          ], image: _dataUri(await _png(const Size(100, 100)))),
        );
        var delegates = LottieDelegates(image: (_, _) => image);

        expect(
          _drawnArea(await _draw(composition, delegates: delegates)),
          (const Offset(50, 50) & size).intersect(_canvas),
        );
        expect(
          _layerBounds(composition, delegates: delegates),
          const Offset(50, 50) & size,
        );
      },
    );
  }

  for (var (name, declared) in const <(String, _Json)>[
    ('no size', {}),
    ('a size of 0', {'w': 0, 'h': 0}),
    ('no width', {'h': 100}),
    ('no height', {'w': 100}),
  ]) {
    test('An image keeps its own size when the JSON has $name', () async {
      var composition = await _load(
        _animation(
          [_imageLayer()],
          image: _dataUri(await _png(const Size(60, 40))),
          declared: declared,
        ),
      );
      const area = Rect.fromLTWH(50, 50, 60, 40);

      expect(_drawnArea(await _draw(composition)), area);
      expect(_layerBounds(composition), area);
    });
  }

  for (var (name, size) in _sizes) {
    test('The bounds are the drawn area when the image is $name', () async {
      var composition = await _load(
        _animation([_imageLayer()], image: _dataUri(await _png(size))),
      );

      expect(_layerBounds(composition), _declaredArea);
    });
  }

  group('The size of the image file makes no difference with', () {
    var filter = LottieDelegates(
      values: [
        ValueDelegate.colorFilter([
          'image',
        ], value: const ColorFilter.mode(_blue, BlendMode.srcIn)),
      ],
    );
    for (var (name, layers, delegates, antiAliasing) in [
      ('a mask', [_imageLayer(extra: _mask())], null, true),
      (
        'an inverted mask',
        [_imageLayer(extra: _mask(inverted: true))],
        null,
        true,
      ),
      (
        'a matte',
        [
          _solid(extra: {'td': 1}),
          _imageLayer(extra: {'tt': 1}),
        ],
        null,
        true,
      ),
      (
        'an inverted matte',
        [
          _solid(extra: {'td': 1}),
          _imageLayer(extra: {'tt': 2}),
        ],
        null,
        true,
      ),
      (
        'another layer that uses it as a matte',
        [
          _imageLayer(extra: {'td': 1}),
          _solid(extra: {'tt': 1}),
        ],
        null,
        true,
      ),
      (
        'another layer that uses it as an inverted matte',
        [
          _imageLayer(extra: {'td': 1}),
          _solid(extra: {'tt': 2}),
        ],
        null,
        true,
      ),
      (
        'a blend mode',
        [
          _imageLayer(extra: {'bm': 1}),
          _solid(),
        ],
        null,
        true,
      ),
      (
        'a blur',
        [
          _imageLayer(
            extra: {
              'ef': [_blur],
            },
          ),
        ],
        null,
        true,
      ),
      (
        'a shadow',
        [
          _imageLayer(
            extra: {
              'ef': [_shadow],
            },
          ),
        ],
        null,
        true,
      ),
      (
        'a Fill effect and a mask',
        [
          _imageLayer(
            extra: {
              'ef': [_fill],
              ..._mask(),
            },
          ),
        ],
        null,
        true,
      ),
      ('an opacity', [_imageLayer(opacity: 50)], null, true),
      ('a color filter', [_imageLayer()], filter, true),
      (
        'a color filter and an opacity',
        [_imageLayer(opacity: 50)],
        filter,
        true,
      ),
      ('a rotation', [_imageLayer(rotation: 20)], null, true),
      (
        'a rotation without anti-aliasing',
        [_imageLayer(rotation: 20)],
        null,
        false,
      ),
      ('a translucent pre-composition', [_precomp(opacity: 50)], null, true),
      (
        'a pre-composition with a blur',
        [
          _precomp(
            extra: {
              'ef': [_blur],
            },
          ),
        ],
        null,
        true,
      ),
    ]) {
      for (var (cacheName, cache) in [
        ('', null),
        (' and RenderCache.drawingCommands', RenderCache.drawingCommands),
        (' and RenderCache.raster', RenderCache.raster),
      ]) {
        test('$name$cacheName', () async {
          Future<Uint8List> draw(List<_Json> layers, Size size) async {
            var composition = await _load(
              _animation(layers, image: _dataUri(await _png(size))),
            );
            return _draw(
              composition,
              delegates: delegates,
              antiAliasing: antiAliasing,
              cache: cache,
            );
          }

          const declared = Size(100, 100);
          var expected = await draw(layers, declared);
          expect(_drawnArea(expected).isEmpty, isFalse);
          if (delegates == null) {
            expect(expected, isNot(await draw([_imageLayer()], declared)));
          }
          for (var (sizeName, size) in _sizes) {
            expect(await draw(layers, size), expected, reason: sizeName);
          }
        });
      }
    }
  });
}

typedef _Json = Map<String, Object?>;

const _red = Color(0xFFFF0000);
const _green = Color(0xFF00FF00);
const _blue = Color(0xFF0000FF);

/// The area of the image layer, whose image is 100 x 100 in the JSON.
const _declaredArea = Rect.fromLTWH(50, 50, 100, 100);

const _canvas = Rect.fromLTWH(0, 0, 200, 200);

const _sizes = [
  ('as large', Size(100, 100)),
  ('smaller', Size(50, 50)),
  ('larger', Size(200, 200)),
  ('wider', Size(100, 50)),
  ('taller', Size(40, 120)),
];

class _RenderBox extends RenderConstrainedBox {
  _RenderBox() : super(additionalConstraints: const BoxConstraints());

  @override
  Offset localToGlobal(Offset point, {RenderObject? ancestor}) => point;
}

Future<Image> _image(Size size, void Function(Canvas) draw) {
  var recorder = PictureRecorder();
  draw(Canvas(recorder));
  return recorder.endRecording().toImage(
    size.width.round(),
    size.height.round(),
  );
}

Future<Image> _solidImage(Size size) =>
    _image(size, (canvas) => canvas.drawColor(_red, BlendMode.src));

Future<Uint8List> _png(Size size) async {
  var image = await _solidImage(size);
  var png = (await image.toByteData(format: ImageByteFormat.png))!;
  image.dispose();
  return png.buffer.asUint8List();
}

String _dataUri(Uint8List png) => 'data:image/png;base64,${base64Encode(png)}';

Uint8List _encode(_Json json) => utf8.encode(jsonEncode(json));

Future<LottieComposition> _load(
  _Json json, {
  LottieImageProviderFactory? imageProviderFactory,
}) => MemoryLottie(
  _encode(json),
  imageProviderFactory: imageProviderFactory,
).load();

Future<Uint8List> _draw(
  LottieComposition composition, {
  LottieDelegates? delegates,
  bool antiAliasing = true,
  RenderCache? cache,
}) async {
  var drawable = LottieDrawable(composition)
    ..delegates = delegates
    ..antiAliasingSuggested = antiAliasing
    ..setProgress(0.5);
  var user = Object();
  var image = await _image(
    _canvas.size,
    (canvas) => drawable.draw(
      canvas,
      _canvas,
      renderCache: cache == null
          ? null
          : RenderCacheContext(
              cache: cache.acquire(user),
              renderBox: _RenderBox(),
              devicePixelRatio: 1,
            ),
    ),
  );
  cache?.release(user);
  var pixels = (await image.toByteData())!;
  image.dispose();
  return pixels.buffer.asUint8List();
}

Rect _layerBounds(LottieComposition composition, {LottieDelegates? delegates}) {
  var drawable = LottieDrawable(composition)..delegates = delegates;
  return ImageLayer(
    drawable,
    composition.layers.single,
  ).getBounds(Matrix4.identity(), applyParents: false);
}

/// The smallest area that contains all the pixels that are drawn.
Rect _drawnArea(Uint8List pixels) {
  Rect? area;
  for (var y = 0; y < 200; y++) {
    for (var x = 0; x < 200; x++) {
      if (pixels[(y * 200 + x) * 4 + 3] > 0) {
        var pixel = Rect.fromLTWH(x.toDouble(), y.toDouble(), 1, 1);
        area = area?.expandToInclude(pixel) ?? pixel;
      }
    }
  }
  return area ?? Rect.zero;
}

Color _colorAt(Uint8List pixels, Offset offset) {
  var i = (offset.dy.round() * 200 + offset.dx.round()) * 4;
  return Color.fromARGB(pixels[i + 3], pixels[i], pixels[i + 1], pixels[i + 2]);
}

_Json _animation(
  List<_Json> layers, {
  String image = 'image.png',
  _Json declared = const {'w': 100, 'h': 100},
}) => {
  'v': '5.7.4',
  'fr': 60,
  'ip': 0,
  'op': 60,
  'w': 200,
  'h': 200,
  'assets': [
    {'id': 'image', ...declared, 'u': '', 'p': image},
    {
      'id': 'precomp',
      'layers': [_imageLayer()],
    },
  ],
  'layers': layers,
};

_Json _value(Object? value) => {'a': 0, 'k': value};

_Json _layer(
  int type, {
  num opacity = 100,
  num rotation = 0,
  List<num> position = const [50, 50],
  _Json extra = const {},
}) => {
  'ty': type,
  'ip': 0,
  'op': 60,
  'st': 0,
  'ks': {
    'o': _value(opacity),
    'r': _value(rotation),
    'p': _value(position),
    'a': _value([0, 0]),
    's': _value([100, 100]),
  },
  ...extra,
};

_Json _imageLayer({
  num opacity = 100,
  num rotation = 0,
  _Json extra = const {},
}) => {
  ..._layer(2, opacity: opacity, rotation: rotation, extra: extra),
  'nm': 'image',
  'refId': 'image',
};

/// Covers the bottom right of the image, and goes past it.
_Json _solid({_Json extra = const {}}) => {
  ..._layer(1, position: const [120, 110], extra: extra),
  'nm': 'solid',
  'sw': 60,
  'sh': 60,
  'sc': '#00ffff',
};

_Json _precomp({num opacity = 100, _Json extra = const {}}) => {
  ..._layer(0, opacity: opacity, position: const [0, 0], extra: extra),
  'nm': 'precomp',
  'refId': 'precomp',
  'w': 200,
  'h': 200,
};

/// Covers the bottom right of the layer, and goes past it.
_Json _mask({bool inverted = false}) {
  var flat = List.filled(4, [0, 0]);
  return {
    'hasMask': true,
    'masksProperties': [
      {
        'mode': 'a',
        'inv': inverted,
        'o': _value(100),
        'pt': _value({
          'c': true,
          'i': flat,
          'o': flat,
          'v': [
            [60, 70],
            [140, 70],
            [140, 140],
            [60, 140],
          ],
        }),
      },
    ],
  };
}

final _blur = {
  'ty': 29,
  'nm': 'Gaussian Blur',
  'ef': [
    {'ty': 0, 'nm': 'Blurriness', 'v': _value(20)},
  ],
};

final _shadow = {
  'ty': 25,
  'nm': 'Drop Shadow',
  'ef': [
    {
      'ty': 2,
      'nm': 'Shadow Color',
      'v': _value([0, 0, 0]),
    },
    {'ty': 0, 'nm': 'Opacity', 'v': _value(255)},
    {'ty': 1, 'nm': 'Direction', 'v': _value(135)},
    {'ty': 0, 'nm': 'Distance', 'v': _value(20)},
    {'ty': 0, 'nm': 'Softness', 'v': _value(4)},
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
      'v': _value([0, 0, 1, 1]),
    },
    {'ty': 7, 'nm': 'Invert', 'v': _value(0)},
    {'ty': 0, 'nm': 'Horizontal Feather', 'v': _value(0)},
    {'ty': 0, 'nm': 'Vertical Feather', 'v': _value(0)},
    {'ty': 0, 'nm': 'Opacity', 'v': _value(1)},
  ],
};
