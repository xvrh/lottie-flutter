import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:lottie/lottie.dart';
import 'package:lottie/src/parser/moshi/json_reader.dart';

Uint8List _animation({
  String version = '"5.5.7"',
  String? frameRate = '30',
  String frames = '"ip": 0, "op": 60',
}) => utf8.encode(
  '{"v": $version, ${frameRate != null ? '"fr": $frameRate, ' : ''}$frames, '
  '"w": 10, "h": 10, "layers": []}',
);

Matcher _throwsDataError(String message) => throwsA(
  isA<JsonDataException>().having((e) => e.message, 'message', message),
);

const _decoders = {
  'decodeZip': LottieComposition.decodeZip,
  'decodeGZip': LottieComposition.decodeGZip,
};

void main() {
  for (var MapEntry(key: name, value: decoder) in _decoders.entries) {
    test('$name ignores a content too short to have a signature', () async {
      for (var bytes in [
        <int>[],
        [0x50],
        [31],
      ]) {
        expect(await decoder(bytes), isNull, reason: '$bytes');
      }
    });

    test('Explains that the content is too short: $name', () async {
      for (var content in ['', '{', ' ', 'P', '5']) {
        await expectLater(
          LottieComposition.fromBytes(utf8.encode(content), decoder: decoder),
          _throwsDataError(
            'Expected an animation but the content is empty or too short '
            '(length: ${content.length})',
          ),
          reason: '"$content"',
        );
      }
    });
  }

  test('Explains that the version is invalid', () {
    for (var version in ['', '5', '5.5', '5.5.', '5.5.7-beta', 'a.b.c']) {
      expect(
        () =>
            LottieComposition.parseJsonBytes(_animation(version: '"$version"')),
        _throwsDataError(
          'Expected a version like 5.5.7 but was "$version" at path \$.v',
        ),
        reason: '"$version"',
      );
    }
  });

  test('Only warns about an old version', () {
    List<String> warnings(String version) =>
        LottieComposition.parseJsonBytes(_animation(version: '"$version"'))
            .warnings;

    expect(warnings('5.5.7'), isEmpty);
    expect(warnings('5.5.7.1'), isEmpty);
    expect(warnings('5.5.7.beta'), isEmpty);
    expect(warnings('4.3.9'), ['Lottie only supports bodymovin >= 4.4.0']);
  });

  test('Explains that the frame rate is invalid', () {
    for (var (frameRate, value) in [('0', 0.0), (null, 0.0), ('-30', -30.0)]) {
      expect(
        () =>
            LottieComposition.parseJsonBytes(_animation(frameRate: frameRate)),
        _throwsDataError(
          'Expected a frame rate (fr) greater than 0 but was $value',
        ),
        reason: 'fr: $frameRate',
      );
    }
  });

  test('Explains that the animation has no duration', () {
    expect(
      () => LottieComposition.parseJsonBytes(
        _animation(frames: '"ip": 10, "op": 10.01'),
      ),
      _throwsDataError(
        'Expected start (ip) and end (op) frames that give a duration '
        'but the animation starts and ends at 10.0',
      ),
    );
    expect(
      () => LottieComposition.parseJsonBytes(utf8.encode('{}')),
      _throwsDataError(
        'Expected start (ip) and end (op) frames that give a duration '
        'but the animation starts and ends at 0.0',
      ),
    );
  });

  group('The errorBuilder receives the error', () {
    var contents = {
      'empty content': Uint8List(0),
      'invalid version': _animation(version: '"5.5"'),
      'frame rate of 0': _animation(frameRate: '0'),
      'no duration': _animation(frames: '"ip": 0, "op": 0.01'),
    };

    for (var MapEntry(key: name, value: bytes) in contents.entries) {
      testWidgets(name, (tester) async {
        var errors = <String, Object>{};
        ImageErrorWidgetBuilder errorBuilder(String source) =>
            (context, error, stackTrace) {
              errors[source] = error;
              return const SizedBox();
            };

        await tester.pumpWidget(
          Column(
            children: [
              Lottie.asset(
                'animation.json',
                bundle: _Bundle(bytes),
                errorBuilder: errorBuilder('asset'),
              ),
              Lottie.memory(bytes, errorBuilder: errorBuilder('memory')),
              LottieBuilder(
                lottie: NetworkLottie(
                  'https://example.com/$name.json',
                  client: MockClient(
                    (_) async => http.Response.bytes(bytes, 200),
                  ),
                ),
                errorBuilder: errorBuilder('network'),
              ),
            ],
          ),
        );
        await tester.pumpAndSettle();

        expect(errors, {
          'asset': isA<JsonDataException>(),
          'memory': isA<JsonDataException>(),
          'network': isA<JsonDataException>(),
        });
      });
    }
  });
}

class _Bundle extends CachingAssetBundle {
  _Bundle(this.bytes);

  final Uint8List bytes;

  @override
  Future<ByteData> load(String key) async => ByteData.sublistView(bytes);
}
