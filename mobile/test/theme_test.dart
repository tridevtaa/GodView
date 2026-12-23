import 'package:flutter_test/flutter_test.dart';
import 'package:godview/theme.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('Onyx is the default on first launch and when a school has no colour', () async {
    SharedPreferences.setMockInitialValues({});
    expect(accent.value.key, 'onyx');
    await loadAccent();
    expect(C.brand.toARGB32(), 0xFF1E293B);
    expect(accentFor('unknown').key, 'onyx');
    useAccent('iris');
    expect(accent.value.key, 'iris');
    useAccent(null);
    expect(accent.value.key, 'onyx');
  });

  test('personal and school choices take priority over Onyx', () async {
    SharedPreferences.setMockInitialValues({'godview.accent': 'emerald', 'godview.accent.mine': 'iris'});
    await loadAccent();
    expect(accent.value.key, 'iris');
    useMyAccent(null);
    expect(accent.value.key, 'emerald');
    useAccent(null);
    await loadAccent();
    expect(accent.value.key, 'onyx');
  });
}
