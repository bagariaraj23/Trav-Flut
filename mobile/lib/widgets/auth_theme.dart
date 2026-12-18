import 'package:flutter/material.dart';
import 'package:tripthread/utils/app_theme.dart';

/// Login and signup stay on the landing page's cream theme.
/// The rest of the app still follows the system light or dark theme.
class AuthTheme extends StatelessWidget {
  final Widget child;

  const AuthTheme({super.key, required this.child});

  @override
  Widget build(BuildContext context) {
    final light = AppTheme.lightTheme;
    const pill = RoundedRectangleBorder(
      borderRadius: BorderRadius.all(Radius.circular(999)),
    );
    return Theme(
      data: light.copyWith(
        elevatedButtonTheme: ElevatedButtonThemeData(
          style: light.elevatedButtonTheme.style?.copyWith(
            shape: const WidgetStatePropertyAll(pill),
          ),
        ),
        filledButtonTheme: FilledButtonThemeData(
          style: light.filledButtonTheme.style?.copyWith(
            shape: const WidgetStatePropertyAll(pill),
          ),
        ),
        outlinedButtonTheme: OutlinedButtonThemeData(
          style: light.outlinedButtonTheme.style?.copyWith(
            shape: const WidgetStatePropertyAll(pill),
          ),
        ),
      ),
      child: child,
    );
  }
}
