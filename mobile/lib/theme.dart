import 'package:flutter/material.dart';

// The web app's colours (frontend/src/App.css :root), so both feel the same.
class C {
  static const appBg = Color(0xFFFAF9F6);
  static const surface = Colors.white;
  static const surface2 = Color(0xFFF3F4FA);
  static const border = Color(0xFFE4E4E8);
  static const text = Color(0xFF111111);
  static const text2 = Color(0xFF444444);
  static const text3 = Color(0xFF6B6B6B);
  static const brand = Color(0xFF5B68C4);
  static const brandSoft = Color(0xFFECEEFA);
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

const radiusTile = 22.0;
const radiusField = 12.0;

ThemeData godviewTheme() {
  final base = ThemeData(
    useMaterial3: true,
    fontFamily: 'Montserrat',
    colorScheme: ColorScheme.fromSeed(seedColor: C.brand, primary: C.brand, surface: C.surface),
    scaffoldBackgroundColor: C.appBg,
  );
  return base.copyWith(
    textTheme: base.textTheme.apply(bodyColor: C.text, displayColor: C.text),
    appBarTheme: const AppBarTheme(
      backgroundColor: C.surface,
      surfaceTintColor: Colors.transparent,
      foregroundColor: C.text,
      elevation: 0,
      scrolledUnderElevation: 0.5,
      centerTitle: false,
      titleTextStyle: TextStyle(fontFamily: 'Montserrat', fontSize: 17, fontWeight: FontWeight.w600, color: C.text),
    ),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: C.surface,
      contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      border: OutlineInputBorder(borderRadius: BorderRadius.circular(999), borderSide: const BorderSide(color: C.border)),
      enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(999), borderSide: const BorderSide(color: C.border)),
      focusedBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(999), borderSide: const BorderSide(color: C.brand, width: 1.5)),
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        backgroundColor: C.brand,
        minimumSize: const Size(0, 46),
        shape: const StadiumBorder(),
        textStyle: const TextStyle(fontFamily: 'Montserrat', fontWeight: FontWeight.w600, fontSize: 15),
      ),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        foregroundColor: C.text,
        minimumSize: const Size(0, 42),
        shape: const StadiumBorder(),
        side: const BorderSide(color: C.border),
        textStyle: const TextStyle(fontFamily: 'Montserrat', fontWeight: FontWeight.w600, fontSize: 14),
      ),
    ),
    chipTheme: const ChipThemeData(shape: StadiumBorder(), side: BorderSide(color: C.border), backgroundColor: C.surface),
    dividerTheme: const DividerThemeData(color: C.border, space: 1, thickness: 1),
  );
}
