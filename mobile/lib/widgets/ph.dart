import 'package:flutter/widgets.dart';

// Phosphor icons (phosphor.app), used as plain IconData: the phosphor_flutter
// package ships the fonts, but its own Dart classes extend IconData, which
// this Flutter no longer allows, so they're never imported.
// Ph: outline (regular); PhFill: filled; PhBold: heavier strokes.

abstract final class Ph {
  static const squaresFour = IconData(0xe464, fontFamily: 'PhosphorRegular', fontPackage: 'phosphor_flutter');
  static const house = IconData(0xe2c2, fontFamily: 'PhosphorRegular', fontPackage: 'phosphor_flutter');
  static const graduationCap = IconData(0xe62c, fontFamily: 'PhosphorRegular', fontPackage: 'phosphor_flutter');
  static const currencyInr = IconData(0xe558, fontFamily: 'PhosphorRegular', fontPackage: 'phosphor_flutter');
  static const magnifyingGlass = IconData(0xe30c, fontFamily: 'PhosphorRegular', fontPackage: 'phosphor_flutter');
  static const paperPlaneTilt = IconData(0xe398, fontFamily: 'PhosphorRegular', fontPackage: 'phosphor_flutter');
  static const chartBar = IconData(0xe150, fontFamily: 'PhosphorRegular', fontPackage: 'phosphor_flutter');
  static const books = IconData(0xe758, fontFamily: 'PhosphorRegular', fontPackage: 'phosphor_flutter');
  static const userPlus = IconData(0xe4d0, fontFamily: 'PhosphorRegular', fontPackage: 'phosphor_flutter');
  static const checkSquareOffset = IconData(0xe188, fontFamily: 'PhosphorRegular', fontPackage: 'phosphor_flutter');
  static const exam = IconData(0xe742, fontFamily: 'PhosphorRegular', fontPackage: 'phosphor_flutter');
  static const megaphone = IconData(0xe324, fontFamily: 'PhosphorRegular', fontPackage: 'phosphor_flutter');
  static const calendarPlus = IconData(0xe714, fontFamily: 'PhosphorRegular', fontPackage: 'phosphor_flutter');
  static const calendarBlank = IconData(0xe10a, fontFamily: 'PhosphorRegular', fontPackage: 'phosphor_flutter');
  static const table = IconData(0xe476, fontFamily: 'PhosphorRegular', fontPackage: 'phosphor_flutter');
  static const bookOpenText = IconData(0xe8f2, fontFamily: 'PhosphorRegular', fontPackage: 'phosphor_flutter');
  static const identificationBadge = IconData(0xe6f6, fontFamily: 'PhosphorRegular', fontPackage: 'phosphor_flutter');
}

abstract final class PhFill {
  static const squaresFour = IconData(0xe464, fontFamily: 'PhosphorFill', fontPackage: 'phosphor_flutter');
  static const house = IconData(0xe2c2, fontFamily: 'PhosphorFill', fontPackage: 'phosphor_flutter');
  static const graduationCap = IconData(0xe62c, fontFamily: 'PhosphorFill', fontPackage: 'phosphor_flutter');
  static const paperPlaneTilt = IconData(0xe398, fontFamily: 'PhosphorFill', fontPackage: 'phosphor_flutter');
  static const chartBar = IconData(0xe150, fontFamily: 'PhosphorFill', fontPackage: 'phosphor_flutter');
  static const books = IconData(0xe758, fontFamily: 'PhosphorFill', fontPackage: 'phosphor_flutter');
}

abstract final class PhBold {
  static const currencyInr = IconData(0xe558, fontFamily: 'PhosphorBold', fontPackage: 'phosphor_flutter');
  static const magnifyingGlass = IconData(0xe30c, fontFamily: 'PhosphorBold', fontPackage: 'phosphor_flutter');
  static const plus = IconData(0xe3d4, fontFamily: 'PhosphorBold', fontPackage: 'phosphor_flutter');
}
