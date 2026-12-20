import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tripthread/utils/app_theme.dart';

/// WCAG contrast ratio, 1 (none) to 21.
double contrast(Color a, Color b) {
  final x = a.computeLuminance(), y = b.computeLuminance();
  return (max(x, y) + 0.05) / (min(x, y) + 0.05);
}

void main() {
  for (final theme in [AppTheme.lightTheme, AppTheme.darkTheme]) {
    final name = theme.brightness.name;

    test('$name: button labels are readable', () {
      for (final style in [
        theme.elevatedButtonTheme.style!,
        theme.filledButtonTheme.style!,
      ]) {
        expect(
          contrast(style.backgroundColor!.resolve({})!,
              style.foregroundColor!.resolve({})!),
          greaterThanOrEqualTo(4.5),
        );
      }
    });

    test('$name: error text is readable on the canvas', () {
      expect(
        contrast(theme.colorScheme.error, theme.scaffoldBackgroundColor),
        greaterThanOrEqualTo(4.5),
      );
      expect(contrast(theme.colorScheme.error, theme.colorScheme.onError),
          greaterThanOrEqualTo(4.5));
    });
  }

  test('white initials stand out from every avatar fill and the dark canvas',
      () {
    for (final fill in [
      ...AppTheme.avatarPalette,
      ...AppTheme.chatAvatarPalette,
    ]) {
      expect(contrast(fill, Colors.white), greaterThanOrEqualTo(3),
          reason: '$fill');
      expect(contrast(fill, AppTheme.darkBackground), greaterThanOrEqualTo(2),
          reason: '$fill');
    }
  });
}
