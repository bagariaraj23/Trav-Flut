import 'package:flutter/material.dart';
import 'package:flutter_spinkit/flutter_spinkit.dart';
import 'package:tripthread/utils/app_theme.dart';
import 'package:tripthread/widgets/tripthread_logo.dart';

class SplashScreen extends StatelessWidget {
  const SplashScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Theme.of(context).brightness == Brightness.dark
          ? AppTheme.darkBackground
          : AppTheme.ink,
      // The mark sits at the exact screen centre, where the native splash draws
      // it, so the hand-off to Flutter does not jump. Text hangs below it.
      body: LayoutBuilder(
        builder: (context, box) => Stack(
          children: [
            const Center(child: TripThreadLogo(size: 96)),
            Positioned(
              top: box.maxHeight / 2 + 72,
              left: 24,
              right: 24,
              child: Column(
                children: [
                  Text(
                    'TripThrd',
                    style: Theme.of(context)
                        .textTheme
                        .displayMedium
                        ?.copyWith(color: AppTheme.cream),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    'Capture journeys. Share stories.',
                    textAlign: TextAlign.center,
                    style: Theme.of(context).textTheme.bodyLarge?.copyWith(
                          color: AppTheme.cream.withValues(alpha: 0.8),
                        ),
                  ),
                  const SizedBox(height: 32),
                  const SizedBox(
                    width: 60,
                    height: 24,
                    child: SpinKitThreeBounce(color: AppTheme.accent, size: 16),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
