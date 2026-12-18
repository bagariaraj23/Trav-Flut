import 'dart:async';

import 'package:flutter/material.dart';
import 'package:google_sign_in/google_sign_in.dart';
import 'package:google_sign_in_web/web_only.dart' as web;
import 'package:provider/provider.dart';
import 'package:tripthread/services/google_sign_in_service.dart';

/// Google's own button. On the web it is the flow that returns an ID token.
class GoogleWebSignInButton extends StatefulWidget {
  const GoogleWebSignInButton({
    super.key,
    required this.onIdToken,
    this.enabled = true,
  });

  final Future<void> Function(String idToken) onIdToken;
  final bool enabled;

  @override
  State<GoogleWebSignInButton> createState() => _GoogleWebSignInButtonState();
}

class _GoogleWebSignInButtonState extends State<GoogleWebSignInButton> {
  StreamSubscription<GoogleSignInAccount?>? _subscription;
  bool _ready = false;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    _prepare();
  }

  Future<void> _prepare() async {
    final service = context.read<GoogleSignInService>();
    // Drop a previous Google session so opening the page does not sign in
    // again by itself. The credential arrives only after the button is used.
    await service.signOut();
    if (!mounted) return;
    final client = service.client;
    if (client == null) return;
    _subscription = client.onCurrentUserChanged.listen(_onAccount);
    setState(() => _ready = true);
  }

  Future<void> _onAccount(GoogleSignInAccount? account) async {
    if (account == null || _busy || !widget.enabled) return;
    final auth = await account.authentication;
    final idToken = auth.idToken;
    if (idToken == null || idToken.isEmpty) {
      debugPrint('[GoogleWebSignInButton] idToken not available');
      return;
    }
    _busy = true;
    try {
      await widget.onIdToken(idToken);
    } finally {
      _busy = false;
    }
  }

  @override
  void dispose() {
    _subscription?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (!_ready) {
      return const SizedBox(height: 44);
    }
    return Center(
      child: web.renderButton(
        configuration: web.GSIButtonConfiguration(
          type: web.GSIButtonType.standard,
          theme: web.GSIButtonTheme.outline,
          size: web.GSIButtonSize.large,
          text: web.GSIButtonText.continueWith,
          shape: web.GSIButtonShape.pill,
          logoAlignment: web.GSIButtonLogoAlignment.left,
        ),
      ),
    );
  }
}
