import 'package:flutter/material.dart';

import 'widgets/swipe_back.dart';
import 'package:shared_preferences/shared_preferences.dart';

// The web app's colours (frontend/src/App.css :root), so both feel the same.
class C {
  static const appBg = Color(0xFFFAF9F6);
  static const surface = Colors.white;
  static const surface2 = Color(0xFFF3F4F6);
  static const border = Color(0xFFE4E4E8);
  static const text = Color(0xFF111111);
  static const text2 = Color(0xFF444444);
  static const text3 = Color(0xFF63656B);
  // The school's own colour (owners pick it from [accents]): buttons, the
  // tab bar, the + and the main card on each page.
  static Color get brand => accent.value.main;
  static Color get cardStart => accent.value == defaultAccent ? const Color(0xFF424347) : brand;
  static Color get action => accent.value == defaultAccent ? defaultAccent.deep : brand;
  static Color get brandSoft => accent.value.soft;
  static Color get vivid => brand;
  static const success = Color(0xFF5A7D0C);
  static const successSoft = Color(0xFFF1F7E0);
  static const warning = Color(0xFFA8670A);
  static const warningSoft = Color(0xFFFDF6E6);
  static const danger = Color(0xFFC2412D);
  static const dangerSoft = Color(0xFFFDEEEB);
  static const feePaid = Color(0xFFA8C81F);
  static const feeDue = Color(0xFFF0B429);
  static const feeOverdue = Color(0xFFE5533D);
}

// A colour a school can pick. [deep] is where the main card's gradient ends.
// Each passes 4.5:1 for white text on it, and for itself on the page and on
// its own tint.
class Accent {
  const Accent(this.key, this.name, this.main, this.deep);
  final String key, name;
  final Color main, deep;

  Color get soft => Color.lerp(main, Colors.white, 0.92)!;
  Color get light => Color.lerp(main, Colors.white, 0.3)!; // the +'s highlight
  Color get mid => Color.lerp(main, deep, 0.45)!;
}

const defaultAccent = Accent('onyx', 'Onyx', Color(0xFF1E293B), Color(0xFF020617));

const accents = [
  Accent('iris', 'Iris', Color(0xFF4C5AF0), Color(0xFF2A36C2)),
  Accent('violet', 'Violet', Color(0xFF7C3AED), Color(0xFF4C1D95)),
  Accent('orchid', 'Orchid', Color(0xFFA21CAF), Color(0xFF701A75)),
  Accent('berry', 'Berry', Color(0xFFBE185D), Color(0xFF831843)),
  Accent('sunset', 'Sunset', Color(0xFFC2410C), Color(0xFF7C2D12)),
  Accent('emerald', 'Emerald', Color(0xFF047857), Color(0xFF064E3B)),
  Accent('ocean', 'Ocean', Color(0xFF0E7490), Color(0xFF164E63)),
  defaultAccent,
];

Accent accentFor(String? key) => accents.firstWhere((a) => a.key == key, orElse: () => defaultAccent);

// The colour in use. Changing it repaints the whole app (see main.dart).
final accent = ValueNotifier<Accent>(defaultAccent);

const _accentKey = 'godview.accent', _mineKey = 'godview.accent.mine';
String _school = defaultAccent.key;
String? _mine;

// The school's colour (owners set it), which anyone can swap for their own.
Accent get schoolAccent => accentFor(_school);

void _apply() {
  final a = accentFor(_mine ?? _school);
  if (a != accent.value) accent.value = a;
}

// The last colours used, so the app opens in them before anything loads.
Future<void> loadAccent() async {
  final p = await SharedPreferences.getInstance();
  _school = accentFor(p.getString(_accentKey)).key;
  _mine = p.getString(_mineKey);
  _apply();
}

// Follow a school's colour (its theme_color), and remember it.
void useAccent(String? key) {
  _school = accentFor(key).key;
  // Cache explicit school choices only, so a default can change on upgrade.
  SharedPreferences.getInstance().then((p) => key == null ? p.remove(_accentKey) : p.setString(_accentKey, _school));
  _apply();
}

// This person's own colour, on this phone. Null, or the school's colour, follows the school again.
void useMyAccent(String? key) {
  _mine = key == null || accentFor(key) == schoolAccent ? null : accentFor(key).key;
  SharedPreferences.getInstance().then((p) => _mine == null ? p.remove(_mineKey) : p.setString(_mineKey, _mine!));
  _apply();
}

const radiusTile = 22.0;
const radiusField = 16.0;

ThemeData godviewTheme() {
  final base = ThemeData(
    useMaterial3: true,
    fontFamily: 'Montserrat',
    colorScheme: ColorScheme.fromSeed(seedColor: C.brand, primary: C.brand, surface: C.surface),
    scaffoldBackgroundColor: C.appBg,
  );
  return base.copyWith(
    textTheme: base.textTheme.apply(bodyColor: C.text, displayColor: C.text),
    textSelectionTheme: TextSelectionThemeData(cursorColor: C.action, selectionColor: C.brand.withValues(alpha: .16), selectionHandleColor: C.action),
    dialogTheme: DialogThemeData(backgroundColor: C.surface, surfaceTintColor: Colors.transparent,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(26)),
      titleTextStyle: const TextStyle(fontFamily: 'Montserrat', fontWeight: FontWeight.w700, fontSize: 22, letterSpacing: -.65, color: C.text)),
    snackBarTheme: SnackBarThemeData(backgroundColor: defaultAccent.deep, actionTextColor: Colors.white, behavior: SnackBarBehavior.floating, shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18))),
    pageTransitionsTheme: PageTransitionsTheme(builders: {...const PageTransitionsTheme().builders, TargetPlatform.iOS: const SwipeBackTransitions()}),
    appBarTheme: const AppBarTheme(
      backgroundColor: C.surface,
      surfaceTintColor: Colors.transparent,
      foregroundColor: C.text,
      elevation: 0,
      scrolledUnderElevation: 0.5,
      centerTitle: false,
      titleTextStyle: TextStyle(fontFamily: 'Montserrat', fontSize: 19, fontWeight: FontWeight.w700, letterSpacing: -.54, color: C.text),
    ),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: C.surface,
      contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 15),
      border: OutlineInputBorder(borderRadius: BorderRadius.circular(radiusField), borderSide: const BorderSide(color: C.border)),
      enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(radiusField), borderSide: const BorderSide(color: C.border)),
      focusedBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(radiusField), borderSide: BorderSide(color: C.brand, width: 1.5)),
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        backgroundColor: C.action,
        foregroundColor: Colors.white,
        disabledBackgroundColor: const Color(0xFFE9E9EC),
        disabledForegroundColor: const Color(0xFF616368),
        minimumSize: const Size(0, 52),
        shape: const StadiumBorder(),
        textStyle: const TextStyle(fontFamily: 'Montserrat', fontWeight: FontWeight.w600, fontSize: 15),
      ),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        foregroundColor: C.text,
        minimumSize: const Size(0, 46),
        shape: const StadiumBorder(),
        side: const BorderSide(color: C.border),
        textStyle: const TextStyle(fontFamily: 'Montserrat', fontWeight: FontWeight.w600, fontSize: 14),
      ),
    ),
    segmentedButtonTheme: SegmentedButtonThemeData(
      style: SegmentedButton.styleFrom(
        minimumSize: const Size(0, 48),
        backgroundColor: C.surface,
        foregroundColor: C.text2,
        selectedBackgroundColor: C.brandSoft,
        selectedForegroundColor: C.brand,
        side: const BorderSide(color: C.border),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(radiusField)),
        textStyle: const TextStyle(fontFamily: 'Montserrat', fontWeight: FontWeight.w600, fontSize: 14),
      ),
    ),
    datePickerTheme: DatePickerThemeData(
      backgroundColor: C.surface,
      surfaceTintColor: Colors.transparent,
      headerBackgroundColor: C.brand,
      headerForegroundColor: Colors.white,
      headerHeadlineStyle: const TextStyle(fontFamily: 'Montserrat', fontSize: 28, fontWeight: FontWeight.w700, letterSpacing: -0.9),
      headerHelpStyle: const TextStyle(fontFamily: 'Montserrat', fontSize: 13, fontWeight: FontWeight.w500),
      weekdayStyle: const TextStyle(fontFamily: 'Montserrat', fontSize: 12, fontWeight: FontWeight.w600, color: C.text3),
      dayStyle: const TextStyle(fontFamily: 'Montserrat', fontSize: 14.5, fontWeight: FontWeight.w500),
      yearStyle: const TextStyle(fontFamily: 'Montserrat', fontSize: 14.5, fontWeight: FontWeight.w600),
      dividerColor: Colors.transparent,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(28)),
    ),
    bottomSheetTheme: const BottomSheetThemeData(
      backgroundColor: C.surface,
      surfaceTintColor: Colors.transparent,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(28))),
    ),
    chipTheme: const ChipThemeData(shape: StadiumBorder(), side: BorderSide(color: C.border), backgroundColor: C.surface),
    dividerTheme: const DividerThemeData(color: C.border, space: 1, thickness: 1),
  );
}
