import 'dart:convert';
import 'dart:io';
import 'dart:ui';

import 'package:flutter_test/flutter_test.dart';
import 'package:godview/data/empty_pics.dart';

void main() {
  test('everything that can be empty has its own picture, and the picture exists', () {
    final words = RegExp(r'''(?:Fact\.none|EmptyNote)\(\s*'([^']+)'|EmptyNote\([^'\n]*\? '([^']+)' : '([^']+)' ''');
    var n = 0;
    for (final f in Directory('lib').listSync(recursive: true).whereType<File>().where((f) => f.path.endsWith('.dart'))) {
      for (final m in words.allMatches(f.readAsStringSync())) {
        for (final text in [m[1], m[2], m[3]].nonNulls) {
          if (text.startsWith(r'Couldn')) continue;
          n++;
          final (_, pic, _, _) = emptyLook(text);
          expect(File('assets/icons/$pic.webp').existsSync(), isTrue, reason: pic);
          if (pic == 'school') printOnFailure('$text (${f.path})');
          expect(pic == 'school' && !text.contains('Nothing') && !text.contains(r'$'), isFalse, reason: text);
        }
      }
    }
    expect(n, greaterThan(60));
  });

  test('the same looks as the website, and every scene exists', () {
    String hex(Color c) => (c.toARGB32() & 0xFFFFFF).toRadixString(16).padLeft(6, '0');
    final web = jsonDecode(File('../frontend/src/data/emptyPics.json').readAsStringSync()) as List;
    expect([for (final (a, b, c, d) in emptyLooks) [a, b, c, hex(d)]], web);
    for (final (_, _, scene, _) in emptyLooks) {
      expect(File('assets/scenes/$scene.webp').existsSync(), isTrue, reason: scene);
    }
    // No two looks alike, picture and scene together
    expect({for (final (_, pic, scene, _) in emptyLooks) '$pic $scene'}.length, emptyLooks.length);
  });
}
