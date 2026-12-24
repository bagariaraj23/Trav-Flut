import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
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
    // These screens have no app bar to set the status bar style, and they stay
    // cream in dark mode, so ask for dark clock and battery icons.
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.dark.copyWith(
        statusBarColor: Colors.transparent,
      ),
      child: Theme(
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
        child: kIsWeb
            ? MediaQuery(
                // Flutter web can keep the keyboard inset after the keyboard
                // closes, which shrinks the scaffold and leaves a blank band.
                data: MediaQuery.of(context).copyWith(
                  viewInsets: EdgeInsets.zero,
                ),
                child: child,
              )
            : child,
      ),
    );
  }
}
