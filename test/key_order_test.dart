import 'dart:collection';
import 'dart:convert';
import 'dart:typed_data';
import 'dart:ui';

import 'package:archive/archive.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lottie/lottie.dart';

const _red = [255, 0, 0, 255];
const _green = [0, 255, 0, 255];
const _blue = [0, 0, 255, 255];
const _nothing = [0, 0, 0, 0];

/// From (20, 30) to (80, 70).
const _rect = '{"ty":"rc","p":{"k":[50,50]},"s":{"k":[60,40]},"r":{"k":0}}';
const _color = '"c":{"k":[1,0,0,1]},"o":{"k":100}';
const _fill = '{"ty":"fl",$_color}';
const _transform =
    '{"ty":"tr","p":{"k":[0,0]},"a":{"k":[0,0]},"s":{"k":[100,100]},'
    '"r":{"k":0},"o":{"k":100}}';
const _gradient = '"t":1,"s":{"k":[20,50]},"e":{"k":[80,50]},"o":{"k":100}';

/// Two red stops, then the opacity stops: from 1 to 0.
const _stops = '{"k":[0,1,0,0,1,1,0,0,0,1,1,0]}';

void main() {
  group('The type can be the last key of', () {
    for (var (name, shapes, expected) in <(String, _Ordered, _Pixels)>[
      (
        'a fill',
        ({required last}) => '$_rect,${_typed('fl', _color, last: last)}',
        {(50, 50): _red, (10, 50): _nothing},
      ),
      (
        'a dashed stroke',
        ({required last}) {
          var stroke = _typed(
            'st',
            '"d":[{"n":"d","v":{"k":8}},{"n":"g","v":{"k":4}}],$_color,'
                '"w":{"k":10},"lc":1,"lj":1',
            last: last,
          );
          return '$_rect,$stroke';
        },
        {(78, 34): _red, (78, 40): _nothing, (50, 50): _nothing},
      ),
      (
        'a reversed ellipse',
        ({required last}) {
          var ellipse = _typed(
            'el',
            '"d":3,"p":{"k":[50,50]},"s":{"k":[60,60]}',
            last: last,
          );
          return '$ellipse,$_trimmedStroke';
        },
        {(26, 32): _red, (74, 32): _nothing},
      ),
      (
        'a reversed star',
        ({required last}) {
          var star = _typed(
            'sr',
            '"d":3,"sy":1,"pt":{"k":4},"p":{"k":[50,50]},"r":{"k":0},'
                '"or":{"k":30},"os":{"k":0},"ir":{"k":21},"is":{"k":0}',
            last: last,
          );
          return '$star,$_trimmedStroke';
        },
        {(32, 38): _red, (68, 38): _nothing},
      ),
      (
        'a fill in a group whose type is first',
        ({required last}) =>
            _group('$_rect,${_typed('fl', _color, last: last)}', last: false),
        {(50, 50): _red, (10, 50): _nothing},
      ),
      ('nested groups', _threeGroups, {(50, 50): _red, (10, 50): _nothing}),
    ]) {
      test(name, () async {
        var image = await _draw(_animation(shapes(last: false)));
        _expectPixels(image, expected);
        expect(await _draw(_animation(shapes(last: true))), image);
      });
    }

    for (var version in ['4.7.1', '5.5.7']) {
      test('the groups of a glyph of Bodymovin $version', () async {
        String text({required bool last}) {
          const points = '[[10,-50],[50,-50],[50,-10],[10,-10]]';
          var tangents = version == '4.7.1'
              ? points
              : '[[0,0],[0,0],[0,0],[0,0]]';
          var path = _typed(
            'sh',
            '"ks":{"k":{"i":$tangents,"o":$tangents,"v":$points,"c":true}}',
            last: last,
          );
          var group = _typed('gr', '"it":[$path]', last: last);
          return _file(
            '{"ty":5,"ind":1,"ip":0,"op":60,"st":0,"ks":{"p":{"k":[20,80]}},'
            '"t":{"d":{"k":[{"t":0,"s":{"s":100,"f":"Test","t":"O","j":0,'
            '"tr":0,"lh":50,"ls":0,"fc":[1,0,0]}}]}}}',
            version: version,
            before:
                '"op":60,"fonts":{"list":[{"fName":"Test","fFamily":"Test",'
                '"fStyle":"Regular","ascent":75}]},"chars":[{"ch":"O",'
                '"size":50,"style":"Regular","fFamily":"Test","w":60,'
                '"data":{"shapes":[$group]}}],',
          );
        }

        var image = await _draw(text(last: false));
        _expectPixels(image, {(50, 50): _red, (10, 50): _nothing});
        expect(await _draw(text(last: true)), image);
      });
    }
  });

  test('A property applies before and after the type', () async {
    var image = await _draw(
      _animation('$_rect,{"c":{"k":[1,0,0,1]},"ty":"fl","o":{"k":50}}'),
    );
    _expectPixels(image, {
      (50, 50): [128, 0, 0, 128],
    });
    expect(
      image,
      await _draw(
        _animation('$_rect,{"ty":"fl","c":{"k":[1,0,0,1]},"o":{"k":50}}'),
      ),
    );
  });

  group('The type can be after the parameters of', () {
    Future<Uint8List> draw(String effects) =>
        _draw(_animation('$_rect,$_fill', layer: '"op":60,"ef":[$effects],'));

    for (var (name, effects, expected) in <(String, _Ordered, _Pixels)>[
      ('a blur', _blurEffect, {}),
      ('a shadow', _shadowEffect, {(50, 50): _red, (90, 50): _green}),
      ('a Fill', _fillEffect, {(50, 50): _blue, (10, 50): _nothing}),
      (
        'a Fill before a shadow',
        ({required last}) =>
            '${_fillEffect(last: last)},${_shadowEffect(last: false)}',
        {(50, 50): _blue, (90, 50): _green},
      ),
      (
        'the Fill effects around a shadow',
        ({required last}) =>
            '${_fillEffect(last: last)},${_shadowEffect(last: false)},'
            '${_fillEffect(last: last)}',
        {(50, 50): _blue, (90, 50): _blue},
      ),
    ]) {
      test(name, () async {
        var image = await draw(effects(last: false));
        _expectPixels(image, expected);
        expect(image, isNot(await draw('')));
        expect(await draw(effects(last: true)), image);
      });
    }
  });

  group('The name can be after the value of', () {
    Future<Uint8List> draw(Set<String> valueFirst) => _draw(
      _animation(
        '$_rect,$_fill',
        layer:
            '"op":60,"ef":[{"ty":25,"ef":'
            '${_shadowParameters(valueFirst: valueFirst)}}],',
      ),
    );

    for (var (name, valueFirst) in [
      ('all the parameters of a shadow', _shadowValues.keys.toSet()),
      ('a parameter of a shadow', {'Opacity'}),
    ]) {
      test(name, () async {
        var image = await draw({});
        _expectPixels(image, {(50, 50): _red, (90, 50): _green});
        expect(await draw(valueFirst), image);
      });
    }
  });

  group('The number of stops', () {
    for (var (name, type, y) in [
      ('gradient fill', 'gf', 50),
      ('gradient stroke', 'gs', 30),
    ]) {
      String animation(String gradient) => _animation(
        '$_rect,{"ty":"$type",$_gradient,"w":{"k":10},"lc":1,"lj":1,'
        '"g":{$gradient}}',
      );

      for (var (kind, stops) in [
        ('a', _stops),
        (
          'an animated',
          '{"k":[{"t":0,"s":[0,1,0,0,1,1,0,0,0,1,1,0]},'
              '{"t":60,"s":[0,1,0,0,1,1,0,0,0,0.8,1,0]}]}',
        ),
      ]) {
        test('can be after the stops of $kind $name', () async {
          var image = await _draw(animation('"p":2,"k":$stops'), progress: 0.5);
          expect(_pixel(image, 25, y)[3], greaterThan(190));
          expect(_pixel(image, 75, y)[3], inInclusiveRange(1, 60));
          expect(
            await _draw(animation('"k":$stops,"p":2'), progress: 0.5),
            image,
          );
        });
      }

      test('comes from the stops of a $name without it', () async {
        expect(
          await _draw(animation('"k":$_stops')),
          await _draw(animation('"p":3,"k":$_stops')),
        );
      });
    }
  });

  group('The end of the animation can be after', () {
    const slotFill =
        '{"ty":"fl","c":{"sid":"main","k":[1,0,0,1]},"o":{"k":100}}';
    const slots = ',"slots":{"main":{"p":{"k":[0,0,1,1]}}}';
    String precomp(String end) =>
        '"assets":[{"id":"a","layers":'
        '[${_layer('$_rect,$_fill', more: end)}]}],';
    const precompLayer = '"ty":0,"refId":"a","ip":0,"st":0,"w":100,"h":100';

    for (var (name, layers, assets, slots, color) in [
      ('a layer without an end', _layer('$_rect,$_fill'), '', '', _red),
      (
        'a layer that ends at 0',
        _layer('$_rect,$_fill', more: '"op":0,'),
        '',
        '',
        _red,
      ),
      (
        'a layer that ends before 0',
        _layer('$_rect,$_fill', more: '"op":-5,'),
        '',
        '',
        _red,
      ),
      (
        'a layer of a pre-composition without an end',
        '{$precompLayer,"op":60}',
        precomp(''),
        '',
        _red,
      ),
      (
        'a pre-composition without an end',
        '{$precompLayer}',
        precomp('"op":60,'),
        '',
        _red,
      ),
      (
        'a layer without an end that uses a slot',
        _layer('$_rect,$slotFill'),
        '',
        slots,
        _blue,
      ),
    ]) {
      test(name, () async {
        var first = _file(layers, before: '"op":60,$assets', after: slots);
        var last = _file(layers, before: assets, after: ',"op":60$slots');
        for (var progress in [0.0, 0.5, 0.99]) {
          var image = await _draw(first, progress: progress);
          _expectPixels(image, {(50, 50): color});
          expect(await _draw(last, progress: progress), image);
        }
      });
    }

    test('a layer with a warning, given once', () {
      var composition = _parse(
        _file(_layer('{"ty":"zz"}'), before: '', after: ',"op":60'),
      );
      expect(composition.warnings, ['Unknown shape type zz']);
    });
  });

  test('An animation without an end says so', () {
    for (var more in ['', '"op":0,', '"op":60,']) {
      expect(
        _message(_file(_layer('$_rect,$_fill', more: more), before: '')),
        'Expected start (ip) and end (op) frames that give a duration '
        'but the animation starts and ends at ${0.0}',
      );
    }
  });

  group('The rotation of a first keyframe without a value stays with', () {
    const turning =
        '"op":60,"ks":{"a":{"k":[50,50]},"p":{"k":[50,50]},'
        '"rz":{"k":[{"t":0},{"t":1,"s":[30]},{"t":60,"s":[30]}]}},';
    for (var (name, fill, last) in [
      (
        'slots',
        '{"ty":"fl","c":{"sid":"main","k":[1,0,0,1]},"o":{"k":100}}',
        ',"slots":{"main":{"p":{"k":[1,0,0,1]}}}',
      ),
      ('__complete', _fill, ',"__complete":true'),
    ]) {
      test('$name last', () async {
        String animation(String last) => _animation(
          '$_rect,$fill',
          before: '',
          after: ',"op":60$last',
          layer: turning,
        );
        var image = await _draw(animation(''), progress: 0.5);
        _expectPixels(image, {(50, 50): _red, (22, 32): _nothing});
        expect(await _draw(animation(last), progress: 0.5), image);
      });
    }
  });

  group('The cost', () {
    for (var (name, layer, reads) in [
      ('a layer without an end is two parses', '', greaterThan(3.5)),
      ('a layer with an end is one parse', '"op":60,', lessThan(3)),
    ]) {
      test('of $name', () {
        var shapes = List.filled(200, '$_rect,$_fill').join(',');
        expect(
          _readsPerByte(
            _animation(shapes, before: '', after: ',"op":60', layer: layer),
          ),
          reads,
        );
      });
    }

    for (var (name, inner, isLast) in [
      ('groups', _rect, (int level) => true),
      ('every other group', _rect, (int level) => level.isEven),
      (
        'the groups of a fill with items',
        '{"it":[$_rect,$_rect],$_color,"ty":"fl"}',
        (int level) => true,
      ),
      (
        'the groups of a shape without a type',
        '{$_color}',
        (int level) => true,
      ),
    ]) {
      test('of a last type does not grow with the depth of $name', () {
        double reads(int depth) =>
            _readsPerByte(_nested(depth, isLast: isLast, inner: inner));
        var deep = reads(120);
        expect(deep, lessThan(reads(15) * 1.1));
        expect(deep, lessThan(6));
      });
    }

    for (var (name, animation) in <(String, String Function(String))>[
      (
        'a gradient',
        (repeated) =>
            _animation('{"ty":"gf",$_gradient,"g":{$repeated,"p":1}}'),
      ),
      (
        'an effect',
        (repeated) => _animation(_rect, layer: '"op":60,"ef":[{$repeated}],'),
      ),
      ('a shape', (repeated) => _animation('{$repeated}')),
    ]) {
      test('does not grow with the repeated keys of $name', () {
        double reads(int count) => _readsPerByte(
          animation(List.filled(count, '"k":{"k":[0,1,0,0]}').join(',')),
        );
        expect(reads(4000), lessThan(reads(1000) * 1.1));
      });
    }
  });

  group('A shape', () {
    Map<String, String> places(String shapes) => {
      'in a layer': _animation(shapes),
      'in a group': _animation(_group(shapes, last: true)),
      'in two groups': _animation(
        _group(_group(shapes, last: true), last: true),
      ),
    };

    for (var (name, shapes) in [
      ('without a type is skipped', '$_rect,{$_color},$_fill'),
      (
        'with two types has the first one',
        '$_rect,{$_color,"ty":"fl","ty":"st"}',
      ),
      (
        'that is not a group ignores its items',
        '$_rect,{"it":[$_rect],$_color,"ty":"fl"}',
      ),
      (
        'that is not a group ignores items that are not a list',
        '$_rect,{"it":null,$_color,"ty":"fl"}',
      ),
      (
        'that is not a group ignores items that are not objects',
        '$_rect,{"it":[null,1],$_color,"ty":"fl"}',
      ),
      (
        'with a color before and after its type has the last one',
        '$_rect,{"c":{"k":[0,0,1,1]},"ty":"fl",$_color}',
      ),
      (
        'with items before and after its type has all of them',
        '{"it":[$_rect],"ty":"gr","it":[$_fill,$_transform]}',
      ),
    ]) {
      for (var MapEntry(key: place, value: json) in places(shapes).entries) {
        test('$name, $place', () async {
          var image = await _draw(json);
          _expectPixels(image, {(50, 50): _red});
          expect(image, await _draw(_animation('$_rect,$_fill')));
          expect(_parse(json).warnings, isEmpty);
        });
      }
    }

    for (var (name, shapes, warnings) in [
      (
        'hidden before its type is hidden',
        '$_rect,{"hd":true,$_color,"ty":"fl"}',
        <String>[],
      ),
      (
        'with a number as its type is unknown',
        '$_rect,{$_color,"ty":5}',
        ['Unknown shape type 5'],
      ),
      (
        'with a number as its first type is unknown',
        '$_rect,{"nm":"a","ty":5,"ty":"fl",$_color}',
        ['Unknown shape type 5'],
      ),
      (
        'with an unknown type is skipped',
        '$_rect,{$_color,"ty":"zz"}',
        ['Unknown shape type zz'],
      ),
      (
        'with an unknown type and items is skipped',
        '{"it":[$_rect,$_fill,$_transform],"ty":"zz"}',
        ['Unknown shape type zz'],
      ),
    ]) {
      for (var MapEntry(key: place, value: json) in places(shapes).entries) {
        test('$name, $place', () async {
          _expectPixels(await _draw(json), {(50, 50): _nothing});
          expect(_parse(json).warnings, warnings);
        });
      }
    }

    for (var (name, type, token) in [
      ('a null type', '"ty":null', 'nullToken'),
      ('a null type, then another one', '"ty":null,"ty":"fl"', 'nullToken'),
      ('an object as its type', '"ty":{}', 'beginObject'),
      ('an array as its type', '"ty":[]', 'beginArray'),
    ]) {
      for (var MapEntry(key: place, value: json) in places(
        '$_rect,{$_color,$type}',
      ).entries) {
        test('with $name fails, $place', () {
          expect(
            _message(json),
            allOf(
              startsWith('Expected a string but was Token.$token at path '),
              endsWith('[1].ty'),
            ),
          );
        });
      }
    }
  });

  group('An effect with two types has', () {
    Future<Uint8List> draw(String effect) =>
        _draw(_animation('$_rect,$_fill', layer: '"op":60,"ef":[$effect],'));

    for (var (name, effect) in [
      ('the first one', '{"ef":$_fillParameters,"ty":21,"ty":29}'),
      ('the first supported one', '{"ty":5,"ty":21,"ef":$_fillParameters}'),
    ]) {
      test(name, () async {
        expect(await draw(effect), await draw(_fillEffect(last: false)));
      });
    }
  });

  group('A value that can not be read fails like after the type:', () {
    const color = '"c":{"k":{}},"o":{"k":100}';
    String effect(int type, String parameters, {required bool last}) =>
        _animation(
          _rect,
          layer: '"op":60,"ef":[${_typed(type, parameters, last: last)}],',
        );
    String gradient(String type, {required bool last}) {
      var entries = ['"p":4', '"k":$_stops'];
      var ordered = (last ? entries.reversed : entries).join(',');
      return _animation(
        '$_rect,{"ty":"$type",$_gradient,"w":{"k":1},"g":{$ordered}}',
      );
    }

    for (var (name, animation) in <(String, _Ordered)>[
      (
        'a property of a shape',
        ({required last}) =>
            _animation(_typed('fl', '"hd":null,$_color', last: last)),
      ),
      (
        'a property of an item of a group',
        ({required last}) =>
            _animation(_group('$_rect,{"ty":"fl",$color}', last: last)),
      ),
      (
        'a parameter of a blur',
        ({required last}) =>
            effect(29, '"ef":[{"ty":0,"v":{"k":{}}}]', last: last),
      ),
      (
        'the parameters of a blur',
        ({required last}) => effect(29, '"ef":null', last: last),
      ),
      (
        'a parameter of a shadow',
        ({required last}) =>
            effect(25, '"ef":[{"nm":"Opacity","v":{"k":{}}}]', last: last),
      ),
      (
        'a parameter of a shadow, before its name',
        ({required last}) {
          var entries = ['"nm":"Opacity"', '"v":{"k":{}}'];
          var ordered = (last ? entries.reversed : entries).join(',');
          return effect(25, '"ef":[{$ordered}]', last: false);
        },
      ),
      (
        'a number of stops of a gradient fill',
        ({required last}) => gradient('gf', last: last),
      ),
      (
        'a number of stops of a gradient stroke',
        ({required last}) => gradient('gs', last: last),
      ),
    ]) {
      test(name, () {
        var message = _message(animation(last: false));
        expect(message, isNot('loads'));
        expect(_message(animation(last: true)), message);
      });
    }

    test('but not one of a Fill effect', () async {
      for (var parameters in ['null', '[0,0,{"v":null},0,0,0,{"v":{"k":1}}]']) {
        _expectPixels(
          await _draw(
            _animation(
              '$_rect,$_fill',
              layer: '"op":60,"ef":[{"ef":$parameters,"ty":21}],',
            ),
          ),
          {(50, 50): _red},
        );
      }
    });
  });

  group('The error is the same as after the type', () {
    String nested(String start, {required bool last}) {
      var open = last ? '{"it":[$_rect,' : '{"ty":"gr","it":[$_rect,';
      return _animation('').split(']}]}').first + open * 3 + start;
    }

    var effects = '${_animation('').split('"shapes"').first}"ef":[{';

    for (var (name, first, last, content) in [
      (
        'a fill',
        nested('{"ty":"fl",', last: false),
        nested('{', last: true),
        '"o":{"k":100},"c":{"k":[{"t":0,"s":[1,0,0,1]},{"t":5,"s":[0,1,0,1]}]',
      ),
      (
        'a gradient',
        nested('{"ty":"gf",', last: false),
        nested('{', last: true),
        '$_gradient,"g":{"p":2,"k":$_stops}',
      ),
      (
        'a gradient fill whose number of stops is last',
        nested('{"ty":"gf",$_gradient,"g":{"p":2,', last: false),
        nested('{"ty":"gf",$_gradient,"g":{', last: false),
        '"k":$_stops',
      ),
      (
        'a gradient stroke whose number of stops is last',
        nested('{"ty":"gs",$_gradient,"g":{"p":2,', last: false),
        nested('{"ty":"gs",$_gradient,"g":{', last: false),
        '"k":$_stops',
      ),
      (
        'a blur',
        '$effects"ty":29,',
        effects,
        '"ef":[{"ty":0,"v":{"k":[{"t":0,"s":[20]},{"t":5,"s":[3]}]}}]',
      ),
      (
        'a parameter of a shadow',
        '$effects"ty":25,"ef":[{"nm":"Opacity",',
        '$effects"ty":25,"ef":[{',
        '"v":{"k":[{"t":0,"s":[20]},{"t":5,"s":[3]}]}',
      ),
    ]) {
      test('wherever $name is cut', () {
        for (var end = 4; end < content.length; end++) {
          var start = content.substring(0, end);
          // Between a name and its colon, the name is not in the path yet.
          if (RegExp(r'"\w+"$').hasMatch(start)) continue;
          var message = _message('$first$start');
          expect(message, contains('incomplete: its content ends after N'));
          expect(_message('$last$start'), message, reason: start);
        }
      });

      test('wherever $name has a syntax error', () {
        for (var end = 4; end < content.length; end++) {
          if (!'0123456789[{'.contains(content[end])) continue;
          var broken = '${content.substring(0, end)}x${content.substring(end)}';
          var message = _message('$first$broken');
          expect(message, contains(' at path '));
          expect(_message('$last$broken'), message, reason: broken);
        }
      });
    }

    test('in a color of nested groups', () {
      expect(
        _message(
          _animation(
            _threeGroups(last: true, color: '"c":{"k":{}},"o":{"k":100}'),
          ),
        ),
        endsWith(r' at path $.layers[0].shapes[0].it[0].it[0].it[1].c.k'),
      );
    });

    test('in the stops of a gradient without their number', () {
      var start = nested(
        '{"ty":"gf",$_gradient,"g":{"k":{"k":[0,1,0,0,1,',
        last: false,
      );
      for (var json in [start, '$start}']) {
        expect(
          _message(json),
          endsWith(
            r' at path $.layers[0].shapes[0].it[1].it[1].it[1].g.k.k[5]',
          ),
        );
      }
    });
  });

  test('An animation whose keys are all last is incomplete wherever '
      'it is cut', () {
    var gradient = _typed(
      'gf',
      '$_gradient,"g":{"k":$_stops,"p":2}',
      last: true,
    );
    var shadow = _typed(
      25,
      '"ef":${_shadowParameters(valueFirst: _shadowValues.keys.toSet())}',
      last: true,
    );
    var json = _animation(
      '${_threeGroups(last: true)},$_rect,$gradient',
      before: '',
      layer: '"ef":[$shadow],',
      after: ',"op":60',
    );
    jsonDecode(json);
    for (var end = 2; end < json.length; end++) {
      expect(
        _message(json.substring(0, end)),
        startsWith('The animation is incomplete: its content ends after N'),
        reason: json.substring(0, end),
      );
    }
  });

  group('The type of a shape can be last in', () {
    Uint8List zip(Map<String, String> files) {
      var archive = Archive();
      for (var MapEntry(key: name, value: content) in files.entries) {
        archive.addFile(ArchiveFile.string(name, content));
      }
      return ZipEncoder().encodeBytes(archive);
    }

    for (var (name, load)
        in <(String, Future<LottieComposition> Function(String))>[
          (
            'a zip',
            (json) =>
                LottieComposition.fromBytes(zip({'animation.json': json})),
          ),
          (
            'a dotLottie file',
            (json) => LottieComposition.fromBytes(
              zip({
                'manifest.json': '{"animations":[{"id":"a"}]}',
                'animations/a.json': json,
              }),
            ),
          ),
          (
            'an animation loaded in the background',
            (json) =>
                MemoryLottie(utf8.encode(json), backgroundLoading: true).load(),
          ),
        ]) {
      test(name, () async {
        var image = await _draw(_animation(_threeGroups(last: false)));
        _expectPixels(image, {(50, 50): _red});
        expect(
          await _drawComposition(
            await load(_animation(_threeGroups(last: true))),
          ),
          image,
        );
      });
    }
  });
}

/// The JSON of something whose type, name... is its first or [last] key.
typedef _Ordered = String Function({required bool last});

typedef _Pixels = Map<(int, int), List<int>>;

String _typed(Object type, String properties, {required bool last}) => last
    ? '{$properties,"ty":${jsonEncode(type)}}'
    : '{"ty":${jsonEncode(type)},$properties}';

String _group(String items, {required bool last}) =>
    _typed('gr', '"it":[$items,$_transform]', last: last);

String _threeGroups({required bool last, String color = _color}) {
  var shapes = '$_rect,${_typed('fl', color, last: last)}';
  for (var i = 0; i < 3; i++) {
    shapes = _group(shapes, last: last);
  }
  return shapes;
}

/// A stroke on the first 30% of a path.
const _trimmedStroke =
    '{"ty":"tm","s":{"k":0},"e":{"k":30},"o":{"k":0},"m":1},'
    '{"ty":"st",$_color,"w":{"k":10},"lc":1,"lj":1}';

String _blurEffect({required bool last}) =>
    _typed(29, '"ef":[{"ty":0,"v":{"k":20}}]', last: last);

/// By position: the color is the third one and the opacity the last one.
const _fillParameters = '[0,0,{"v":{"k":[0,0,1,1]}},0,0,0,{"v":{"k":1}}]';

String _fillEffect({required bool last}) =>
    _typed(21, '"ef":$_fillParameters', last: last);

/// A green shadow, 30 on the right.
const _shadowValues = {
  'Shadow Color': '[0,1,0,1]',
  'Opacity': '255',
  'Direction': '90',
  'Distance': '30',
  'Softness': '0',
};

String _shadowEffect({required bool last}) =>
    _typed(25, '"ef":${_shadowParameters()}', last: last);

String _shadowParameters({Set<String> valueFirst = const {}}) {
  var parameters = [
    for (var MapEntry(key: name, :value) in _shadowValues.entries)
      if (valueFirst.contains(name))
        '{"v":{"k":$value},"nm":"$name"}'
      else
        '{"nm":"$name","v":{"k":$value}}',
  ];
  return '[${parameters.join(',')}]';
}

String _layer(String shapes, {String more = ''}) =>
    '{"ty":4,"ind":1,"ip":0,$more"st":0,"shapes":[$shapes]}';

String _file(
  String layers, {
  String version = '5.5.7',
  String before = '"op":60,',
  String after = '',
}) =>
    '{"v":"$version","fr":30,"ip":0,$before"w":100,"h":100,'
    '"layers":[$layers]$after}';

String _animation(
  String shapes, {
  String before = '"op":60,',
  String after = '',
  String layer = '"op":60,',
}) => _file(
  _layer(shapes, more: layer),
  before: before,
  after: after,
);

/// [depth] groups, with [inner] in the innermost one. The type of a group is
/// last when [isLast] says so for its level, 0 being the outermost one.
String _nested(
  int depth, {
  required bool Function(int level) isLast,
  required String inner,
}) {
  var sibling = _typed(
    'sh',
    '"ks":{"k":{"i":[[0,0],[0,0]],"o":[[0,0],[0,0]],'
        '"v":[[1.5,2.5],[30,40]],"c":false}}',
    last: true,
  );
  var siblings = List.filled(300000 ~/ depth ~/ sibling.length, sibling);
  var json = inner;
  for (var level = depth - 1; level >= 0; level--) {
    json = _typed(
      'gr',
      '"it":[${[json, ...siblings].join(',')}]',
      last: isLast(level),
    );
  }
  return _animation(json);
}

LottieComposition _parse(String json) =>
    LottieComposition.parseJsonBytes(utf8.encode(json));

/// The error of the parser, or 'loads'.
String _message(String json) {
  try {
    _parse(json);
  } catch (e) {
    return '$e'.replaceFirst('${json.length} bytes', 'N bytes');
  }
  return 'loads';
}

Future<Uint8List> _draw(String json, {double progress = 0}) =>
    _drawComposition(_parse(json), progress: progress);

Future<Uint8List> _drawComposition(
  LottieComposition composition, {
  double progress = 0,
}) async {
  var drawable = LottieDrawable(composition)..setProgress(progress);
  var recorder = PictureRecorder();
  drawable.draw(Canvas(recorder), const Rect.fromLTWH(0, 0, 100, 100));
  var image = await recorder.endRecording().toImage(100, 100);
  var pixels = (await image.toByteData())!.buffer.asUint8List();
  image.dispose();
  return pixels;
}

List<int> _pixel(Uint8List image, int x, int y) =>
    image.sublist((y * 100 + x) * 4, (y * 100 + x + 1) * 4);

void _expectPixels(Uint8List image, _Pixels expected) {
  for (var MapEntry(key: (x, y), value: color) in expected.entries) {
    expect(_pixel(image, x, y), [
      for (var component in color) closeTo(component, 2),
    ], reason: 'at ($x, $y)');
  }
}

double _readsPerByte(String json) {
  var bytes = _CountingBytes(utf8.encode(json));
  LottieComposition.parseJsonBytes(bytes);
  return bytes.reads / bytes.length;
}

class _CountingBytes extends ListBase<int> {
  _CountingBytes(this._bytes);

  final Uint8List _bytes;
  int reads = 0;

  @override
  int get length => _bytes.length;

  @override
  set length(int value) => throw UnsupportedError('');

  @override
  int operator [](int index) {
    reads++;
    return _bytes[index];
  }

  @override
  void operator []=(int index, int value) => throw UnsupportedError('');
}
