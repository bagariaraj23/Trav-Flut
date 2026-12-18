import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:google_sign_in/google_sign_in.dart';
import 'package:tripthread/config/app_config.dart';

/// Result of calling Google Sign-In (native flow).
sealed class GoogleSignInNativeResult {}

class GoogleSignInNativeSuccess extends GoogleSignInNativeResult {
  final String idToken;
  GoogleSignInNativeSuccess(this.idToken);
}

class GoogleSignInNativeCancelled extends GoogleSignInNativeResult {}

/// ApiException 10 = DEVELOPER_ERROR (SHA-1 / OAuth client not configured).
class GoogleSignInNativeDeveloperError extends GoogleSignInNativeResult {}

class GoogleSignInNativeFailure extends GoogleSignInNativeResult {
  final String message;
  GoogleSignInNativeFailure(this.message);
}

class GoogleSignInService {
  GoogleSignIn? _googleSignIn;

  GoogleSignIn? get client => _client;

  GoogleSignIn? get _client {
    if (_googleSignIn != null) return _googleSignIn;
    final clientId = AppConfig.googleClientId;
    if (kDebugMode && clientId.isNotEmpty) {
      debugPrint(
        '[GoogleSignInService] using clientId: ${clientId.substring(0, clientId.length > 20 ? 20 : clientId.length)}...',
      );
    }
    // Web reads clientId. serverClientId is ignored there and leaves the
    // button with no client, which the login screen reports as unavailable.
    // Phones keep serverClientId so the backend can verify the id token.
    final onWeb = kIsWeb && clientId.isNotEmpty;
    _googleSignIn = GoogleSignIn(
      scopes: ['email', 'profile'],
      clientId: onWeb ? clientId : null,
      serverClientId: !kIsWeb && clientId.isNotEmpty ? clientId : null,
    );
    return _googleSignIn;
  }

  /// Signs out any cached Google account then triggers sign-in so the account picker
  /// is always shown. Use this for login, signup, and "Link Google account" so the user
  /// can choose which account to use every time.
  Future<GoogleSignInNativeResult> signInWithAccountPicker() async {
    await signOut();
    return signIn();
  }

  /// Triggers Google Sign-In. May reuse the last account (no picker). Prefer
  /// [signInWithAccountPicker] for login/signup/link so the picker is always shown.
  Future<GoogleSignInNativeResult> signIn() async {
    try {
      // On the web, signIn() opens the account list and then reads the People
      // API. That response has no id token. signInSilently uses the Google
      // credential prompt, which does.
      final account = kIsWeb
          ? await _client?.signInSilently()
          : await _client?.signIn();
      if (account == null) {
        return GoogleSignInNativeCancelled();
      }
      final auth = await account.authentication;
      final idToken = auth.idToken;
      if (idToken == null || idToken.isEmpty) {
        debugPrint('[GoogleSignInService] idToken not available');
        return GoogleSignInNativeFailure('ID token not returned');
      }
      return GoogleSignInNativeSuccess(idToken);
    } on PlatformException catch (e, st) {
      debugPrint('[GoogleSignInService] signIn error: $e\n$st');
      final code = e.code;
      final message = e.message ?? '';
      if (code == 'sign_in_failed' && message.contains('ApiException: 10')) {
        return GoogleSignInNativeDeveloperError();
      }
      return GoogleSignInNativeFailure(
        message.isNotEmpty ? message : 'Sign-in failed',
      );
    } catch (e, st) {
      debugPrint('[GoogleSignInService] signIn error: $e\n$st');
      return GoogleSignInNativeFailure(e.toString());
    }
  }

  /// Signs out and revokes OAuth consent so the next sign-in shows the account picker.
  Future<void> signOut() async {
    try {
      await _client?.signOut();
    } catch (e) {
      debugPrint('[GoogleSignInService] signOut error: $e');
    }
    try {
      await _client?.disconnect();
    } catch (e) {
      debugPrint('[GoogleSignInService] disconnect error: $e');
    }
  }
}
