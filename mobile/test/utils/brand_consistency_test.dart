import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tripthread/utils/app_theme.dart';

/// Guards the places that drifted before: fonts, native splash, icons and name.
/// Files are read relative to `mobile/`, where `flutter test` runs.
void main() {
  String read(String path) => File(path).readAsStringSync();

  Iterable<File> dartSources() => Directory('lib')
      .listSync(recursive: true)
      .whereType<File>()
      .where((f) => f.path.endsWith('.dart'));

  String hex(Color color) =>
      '#${color.toARGB32().toRadixString(16).toUpperCase()}';

  test('both theme families are bundled, and every listed file exists', () {
    final pubspec = read('pubspec.yaml');
    expect(pubspec, contains('family: ${AppTheme.displayFont}'));
    expect(pubspec, contains('family: ${AppTheme.bodyFont}'));
    expect(pubspec, isNot(contains('google_fonts')));
    for (final match
        in RegExp(r'asset: (assets/fonts/\S+)').allMatches(pubspec)) {
      expect(File(match.group(1)!).existsSync(), isTrue,
          reason: match.group(1));
    }
  });

  test('the theme names only the bundled families', () {
    for (final theme in [AppTheme.lightTheme, AppTheme.darkTheme]) {
      expect(theme.textTheme.displayMedium?.fontFamily, AppTheme.displayFont);
      expect(theme.textTheme.bodyLarge?.fontFamily, AppTheme.bodyFont);
    }
  });

  test('native splash colors match the Flutter splash screen', () {
    const res = 'android/app/src/main/res';
    expect(read('$res/values/colors.xml'), contains(hex(AppTheme.ink)));
    expect(read('$res/values-night/colors.xml'),
        contains(hex(AppTheme.darkBackground)));
  });

  test('the logo keeps its blue-to-teal gradient', () {
    for (final path in [
      'assets/images/tripthread-icon.svg',
      'android/app/src/main/res/drawable/ic_launcher_background.xml',
      'android/app/src/main/res/drawable/splash_mark.xml',
      'android/app/src/main/res/drawable/splash_mark_v31.xml',
    ]) {
      final art = read(path);
      for (final stop in ['#0284C7', '#0D9488', '#14B8A6']) {
        expect(art, contains(stop), reason: path);
      }
    }
  });

  test('launcher PNGs keep a transparent background', () {
    for (final density in ['mdpi', 'hdpi', 'xhdpi', 'xxhdpi', 'xxxhdpi']) {
      final bytes = File(
              'android/app/src/main/res/mipmap-$density/ic_launcher.png')
          .readAsBytesSync();
      // PNG colour type: 6 is RGB with alpha.
      expect(bytes[25], 6, reason: density);
    }
  });

  test('screens take fonts and brand colors from AppTheme', () {
    for (final file in dartSources()) {
      if (file.path.endsWith('app_theme.dart')) continue;
      final source = file.readAsStringSync();
      expect(source, isNot(matches(RegExp(r'''fontFamily:\s*['"]'''))),
          reason: file.path);
      expect(
        source,
        isNot(matches(RegExp(
            r'Colors\.(indigo|deepPurple|purple|teal|amber|orange|pink)\b'))),
        reason: file.path,
      );
    }
  });

  test('users see one product name', () {
    for (final file in dartSources()) {
      expect(file.readAsStringSync(), isNot(matches(RegExp(r'\bTripThread\b'))),
          reason: file.path);
    }
  });
}
