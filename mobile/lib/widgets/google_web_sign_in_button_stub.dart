import 'package:flutter/widgets.dart';

/// Phones use the normal Google button. This widget is web-only.
class GoogleWebSignInButton extends StatelessWidget {
  const GoogleWebSignInButton({
    super.key,
    required this.onIdToken,
    this.enabled = true,
  });

  final Future<void> Function(String idToken) onIdToken;
  final bool enabled;

  @override
  Widget build(BuildContext context) => const SizedBox.shrink();
}
