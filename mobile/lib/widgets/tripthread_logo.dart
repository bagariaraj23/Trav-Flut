import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:tripthread/utils/app_theme.dart';

/// Reusable TripThrd logo widget that renders the branded SVG icon.
///
/// Use [size] to control the icon dimensions.
/// Set [showText] to display the "TripThrd" wordmark beside the icon.
/// Set [useDarkVariant] when placing the logo on a dark background.
class TripThreadLogo extends StatelessWidget {
  final double size;
  final bool showText;
  final bool useDarkVariant;

  const TripThreadLogo({
    super.key,
    this.size = 64,
    this.showText = false,
    this.useDarkVariant = false,
  });

  @override
  Widget build(BuildContext context) {
    // The same artwork as the launcher icon and the native splash.
    final mark = SvgPicture.asset(
      'assets/images/tripthread-icon.svg',
      width: size,
      height: size,
      semanticsLabel: 'TripThrd',
    );

    if (!showText) return mark;

    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        mark,
        const SizedBox(width: 10),
        Text(
          'TripThrd',
          style: TextStyle(
            fontFamily: AppTheme.displayFont,
            fontSize: size * 0.42,
            fontWeight: FontWeight.w600,
            color: useDarkVariant ? AppTheme.darkText : AppTheme.ink,
          ),
        ),
      ],
    );
  }
}
