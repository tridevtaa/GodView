import 'dart:io';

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
          final pic = emptyPic(text);
          expect(File('assets/icons/$pic.webp').existsSync(), isTrue, reason: pic);
          if (pic == 'school') printOnFailure('$text (${f.path})');
          expect(pic == 'school' && !text.contains('Nothing') && !text.contains(r'$'), isFalse, reason: text);
        }
      }
    }
    expect(n, greaterThan(60));
  });
}
