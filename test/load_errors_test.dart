import 'dart:convert';
import 'dart:math';

import 'package:archive/archive.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:lottie/lottie.dart';
import 'package:lottie/src/model/content/shape_fill.dart';
import 'package:lottie/src/parser/moshi/json_reader.dart';

Uint8List _animation({
  String version = '"5.5.7"',
  String? frameRate = '30',
  String frames = '"ip": 0, "op": 60',
}) => utf8.encode(
  '{"v": $version, ${frameRate != null ? '"fr": $frameRate, ' : ''}$frames, '
  '"w": 10, "h": 10, "layers": []}',
);

/// An animation with each kind of JSON value, in the properties that the parser
/// reads and in the ones it skips.
const _everyToken =
    r'{"v":"5.5.7","fr":30,"ip":0,"op":60.5,"w":10,"h":10,'
    r'"nm":"A\u00e9\"é","unknown":[1,-2.5,1e3,1.5E-2,true,false,null,'
    r'{"a\n":"b\\é"},[]],"markers":[{"tm":1,"cm":"m\u00e9","dr":2}],'
    r'"layers":[{"ty":4,"ks":{"r":{"k":-90}},"nm":"L","hd":false,"ip":0,'
    r'"ind":1.5e1,'
    r'"op":60,"shapes":[{"ty":"rc","s":{"k":[1.5,2e1]},"p":{"k":[0,0]},'
    r'"r":{"k":0}},{"ty":"fl","c":{"k":[1,0,0,1]},"o":{"k":100}}]}]}';

Uint8List _zip(Map<String, String> files) {
  var archive = Archive();
  for (var MapEntry(key: name, value: content) in files.entries) {
    archive.addFile(ArchiveFile.string(name, content));
  }
  return ZipEncoder().encodeBytes(archive);
}

Color? _fillColor(LottieComposition composition) => composition
    .layers
    .single
    .shapes
    .whereType<ShapeFill>()
    .single
    .color!
    .keyframes
    .single
    .startValue;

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

  test('Explains that the animation is incomplete, wherever it is cut', () {
    var bytes = utf8.encode(_everyToken);
    LottieComposition.parseJsonBytes(bytes);

    for (var length = 2; length < bytes.length; length++) {
      expect(
        () => LottieComposition.parseJsonBytes(bytes.sublist(0, length)),
        throwsA(
          isA<JsonDataException>().having(
            (e) => e.message,
            'message',
            startsWith(
              'The animation is incomplete: its content ends after '
              '$length bytes at path \$',
            ),
          ),
        ),
        reason: _everyToken.substring(0, min(length, _everyToken.length)),
      );
    }
  });

  test('Says where the animation is cut', () {
    for (var (end, path) in [
      ('"layers":[{"ty":4,"ks":{"r":{"k":-', r'$.layers[0].ks.r.k'),
      ('"markers":[{"tm":1,"cm":"m', r'$.markers[0].cm'),
    ]) {
      var bytes = utf8.encode(
        _everyToken.substring(0, _everyToken.indexOf(end) + end.length),
      );
      expect(
        () => LottieComposition.parseJsonBytes(bytes),
        _throwsDataError(
          'The animation is incomplete: its content ends after '
          '${bytes.length} bytes at path $path',
        ),
      );
    }
  });

  test('Explains that a gzip is incomplete, wherever it is cut', () async {
    var bytes = GZipEncoder().encodeBytes(utf8.encode(_everyToken));
    Future<LottieComposition> load(int length) => LottieComposition.fromBytes(
      bytes.sublist(0, length),
      decoder: LottieComposition.decodeGZip,
    );

    // The last 8 bytes are a checksum and a length: the animation is complete
    // without them.
    await load(bytes.length - 8);
    for (var length = 0; length < bytes.length - 10; length++) {
      await expectLater(
        load(length),
        throwsA(isA<JsonDataException>()),
        reason: '$length bytes',
      );
    }
  });

  for (var name in ['animation.json', 'animations/animation.json']) {
    test('Explains that a zip is incomplete, wherever it is cut: $name', () async {
      var bytes = _zip({'manifest.json': '{}', name: _everyToken});
      await LottieComposition.fromBytes(bytes);

      for (var length = 2; length < bytes.length; length++) {
        await expectLater(
          LottieComposition.fromBytes(bytes.sublist(0, length)),
          _throwsDataError(
            'Expected an archive with an animation but it is empty, incomplete '
            'or damaged (length: $length)',
          ),
        );
      }
    });
  }

  test('Explains that an archive has no animation', () async {
    for (var files in [
      {'readme.txt': 'text'},
      {'manifest.json': '{}'},
      {'manifest.json': '{}', 'images/image.png': ''},
    ]) {
      for (var filePicker in [null, (List<ArchiveFile> _) => null]) {
        await expectLater(
          LottieComposition.decodeZip(_zip(files), filePicker: filePicker),
          _throwsDataError(
            'Expected an animation (.json) in the archive but none of its '
            'files is one (files: ${files.length})',
          ),
          reason: '${files.keys}',
        );
      }
    }

    var empty = _zip({});
    await expectLater(
      LottieComposition.fromBytes(empty),
      _throwsDataError(
        'Expected an archive with an animation but it is empty, incomplete '
        'or damaged (length: ${empty.length})',
      ),
    );
  });

  test(
    'The filePicker can replace the animation of an incomplete zip',
    () async {
      var bytes = _zip({'animation.json': _everyToken});
      for (var length in [4, 100, bytes.length - 1]) {
        var composition = await LottieComposition.decodeZip(
          bytes.sublist(0, length),
          filePicker: (files) =>
              files.firstOrNull ??
              ArchiveFile.string('other.json', _everyToken),
        );
        expect(composition!.endFrame, closeTo(60.5, 0.1), reason: '$length');
      }
    },
  );

  test('Explains that the content has no animation', () {
    for (var content in ['  ', ' \n\t \r\n', 'null', '12', 'tru']) {
      expect(
        () => LottieComposition.parseJsonBytes(utf8.encode(content)),
        _throwsDataError(
          'Expected an animation but the content is empty or too short '
          '(length: ${content.length})',
        ),
        reason: '"$content"',
      );
    }
  });

  test('Explains that the content is not a JSON object', () async {
    for (var content in [
      for (var text in [
        '<!DOCTYPE html><html></html>',
        '\n  <html></html>',
        '<?xml version="1.0"?><Error></Error>',
        'Not found',
        'not found',
        '404 Not Found',
        '[error] not found',
        '/* comment */ {}',
        '# comment',
        ',$_everyToken',
        '[]',
        '[$_everyToken]',
        '"Not found"',
        'true ',
        '12345678901234567890',
        jsonEncode(_everyToken),
      ])
        utf8.encode(text),
      // The start of a PNG, of a JPEG and of an MP4.
      [0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A],
      [0xFF, 0xD8, 0xFF, 0xE0, 0x00, 0x10],
      [0x00, 0x00, 0x00, 0x18, 0x66, 0x74, 0x79, 0x70],
    ]) {
      var zip = Archive()
        ..addFile(ArchiveFile.bytes('animation.json', content));
      for (var (decoder, bytes) in [
        (LottieComposition.decodeZip, content),
        (LottieComposition.decodeZip, ZipEncoder().encodeBytes(zip)),
        (LottieComposition.decodeGZip, GZipEncoder().encodeBytes(content)),
      ]) {
        await expectLater(
          LottieComposition.fromBytes(bytes, decoder: decoder),
          _throwsDataError(
            'Expected an animation but the content is not a JSON object '
            '(length: ${content.length})',
          ),
          reason: utf8.decode(content, allowMalformed: true),
        );
      }
    }
  });

  test("Doesn't say that an invalid animation is incomplete", () {
    const lenient =
        'Use JsonReader.setLenient(true) to accept malformed JSON at path';
    const notObject =
        'Expected an animation but the content is not a JSON object';
    for (var (valid, invalid, message) in [
      ('"fr":30,', '"fr":30 ', r'Unterminated object at path $.fr'),
      ('"fr":30,', '"fr" 30,', r"Expected ':' at path $.fr"),
      ('"fr":30,', '"fr":[],', 'Expected a double but was'),
      ('"hd":false', '"hd":fals', '$lenient \$.layers[0].hd'),
      ('"op":60.5', '"op":60.', '$lenient \$.op'),
      ('"nm":"L"', '"nm":"L', r'Unterminated object at path $.layers[0].nm'),
      ('"k":-90}}', '"k":-90}', r'Unterminated object at path $.layers[0].ks'),
      ('{"v"', '<html>{"v"', notObject),
      ('{"v"', '[{"v"', notObject),
      ('100}}]}]}', '100}}]}]/', '$lenient \$.layers'),
      ('100}}]}]}', r'100}}]}],"nm":"\u"}', r'Invalid escape sequence: \u at'),
      ('100}}]}]}', r'100}}]}],"nm":"\u12"}', r'Invalid escape sequence: \u'),
      (_everyToken, '12345678901234567890', notObject),
      (_everyToken, 'not found', notObject),
    ]) {
      expect(_everyToken, contains(valid));
      expect(
        () => LottieComposition.parseJsonBytes(
          utf8.encode(_everyToken.replaceFirst(valid, invalid)),
        ),
        throwsA(
          isA<Exception>().having((e) => '$e', 'message', startsWith(message)),
        ),
        reason: '$valid -> $invalid',
      );
    }
  });

  test('Loads an animation followed by other bytes', () async {
    var bytes = utf8.encode(_everyToken);
    for (var end in [utf8.encode(' text'), bytes, Uint8List(3)]) {
      LottieComposition.parseJsonBytes([...bytes, ...end]);
    }
    await LottieComposition.fromBytes([
      ..._zip({'animation.json': _everyToken}),
      ...Uint8List(3),
    ]);
  });

  group('With a byte order mark,', () {
    const byteOrderMark = '\uFEFF';

    for (var MapEntry(key: name, value: load) in {
      'an animation': (String json) =>
          LottieComposition.fromBytes(utf8.encode(json)),
      'a gzip': (String json) => LottieComposition.fromBytes(
        GZipEncoder().encodeBytes(utf8.encode(json)),
        decoder: LottieComposition.decodeGZip,
      ),
      'a zip': (String json) =>
          LottieComposition.fromBytes(_zip({'animation.json': json})),
      'a dotLottie': (String json) =>
          LottieComposition.fromBytes(_zip({'a/animation.json': json})),
    }.entries) {
      test('loads $name', () async {
        for (var json in [
          _everyToken,
          // Parsed twice: the slots come after the property that uses them.
          _everyToken
              .replaceFirst('"c":{', '"c":{"sid":"color",')
              .replaceFirst(
                RegExp(r'}$'),
                ',"slots":{"color":{"p":{"k":[0,0,1,1]}}}}',
              ),
        ]) {
          var expected = await load(json);
          var composition = await load('$byteOrderMark$json');

          expect('$composition', '$expected');
          expect(_fillColor(composition), _fillColor(expected));
          expect(composition.bounds, expected.bounds);
          expect(composition.startFrame, expected.startFrame);
          expect(composition.endFrame, expected.endFrame);
          expect(composition.frameRate, expected.frameRate);
          expect(composition.markers.single.name, 'mé');
          expect(composition.warnings, expected.warnings);
        }
      });
    }

    test('explains that the content is too short', () {
      for (var content in ['', ' ', '{', '5', '  ', 'null']) {
        expect(
          () => LottieComposition.parseJsonBytes(
            utf8.encode('$byteOrderMark$content'),
          ),
          _throwsDataError(
            'Expected an animation but the content is empty or too short '
            '(length: ${3 + content.length})',
          ),
          reason: '"$content"',
        );
      }
    });

    test('explains that the animation is incomplete, wherever it is cut', () {
      String error(List<int> bytes) {
        try {
          LottieComposition.parseJsonBytes(bytes);
        } on JsonDataException catch (e) {
          return e.message;
        }
        return 'no error';
      }

      var bytes = utf8.encode(_everyToken);
      for (var length = 2; length < bytes.length; length++) {
        var cut = bytes.sublist(0, length);
        var expected = error(cut);
        expect(expected, contains('after $length bytes at path'));
        expect(
          error([...utf8.encode(byteOrderMark), ...cut]),
          expected.replaceFirst('$length bytes', '${length + 3} bytes'),
        );
      }
    });

    test('ignores only the one at the start', () {
      for (var bytes in [
        utf8.encode('$byteOrderMark$byteOrderMark$_everyToken'),
        utf8.encode(' $byteOrderMark$_everyToken'),
        [0xEF, 0xBB, ...utf8.encode(_everyToken)],
      ]) {
        expect(
          () => LottieComposition.parseJsonBytes(bytes),
          throwsA(isA<Exception>()),
          reason: '${bytes.take(6)}',
        );
      }
    });
  });

  group('The errorBuilder receives the error', () {
    var contents = {
      'incomplete animation': _animation().sublist(0, 40),
      'incomplete archive': _zip({'animation.json': _everyToken})
          .sublist(0, 100),
      'archive without an animation': _zip({'readme.txt': 'text'}),
      'empty content': Uint8List(0),
      'HTML page': utf8.encode('<!DOCTYPE html><html></html>'),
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
