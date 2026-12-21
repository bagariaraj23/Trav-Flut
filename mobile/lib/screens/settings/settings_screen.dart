import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:go_router/go_router.dart';
import 'package:tripthread/providers/auth_provider.dart';
import 'package:tripthread/services/google_sign_in_service.dart';
import 'package:tripthread/utils/app_feedback.dart';
import 'package:tripthread/utils/app_layout.dart';
import 'package:tripthread/utils/app_theme.dart';
import 'package:tripthread/widgets/logout_dialog.dart';

class SettingsScreen extends StatelessWidget {
  const SettingsScreen({super.key});

  Widget _buildSettingsTile({
    required BuildContext context,
    required IconData icon,
    required String title,
    required VoidCallback onTap,
    Color? iconColor,
    Color? textColor,
  }) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;

    return InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 16),
        child: Row(
          children: [
            Icon(icon, color: iconColor ?? colorScheme.onSurface),
            const SizedBox(width: 16),
            Expanded(
              child: Text(
                title,
                style: TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.normal,
                  color: textColor ?? colorScheme.onSurface,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Consumer<AuthProvider>(
      builder: (context, authProvider, child) {
        final theme = Theme.of(context);
        final colorScheme = theme.colorScheme;

        if (authProvider.isLoading) {
          return Scaffold(
            body: Center(
              child: CircularProgressIndicator(color: colorScheme.primary),
            ),
          );
        }

        if (!authProvider.isAuthenticated) {
          WidgetsBinding.instance.addPostFrameCallback((_) {
            if (context.mounted) {
              context.go('/login');
            }
          });
          return Scaffold(
            body: Center(
              child: CircularProgressIndicator(color: colorScheme.primary),
            ),
          );
        }

        return PopScope(
          canPop: true,
          onPopInvokedWithResult: (didPop, result) {
            if (!didPop) {
              if (context.canPop()) {
                context.pop();
              } else {
                context.go('/home');
              }
            }
          },
          child: Scaffold(
            appBar: AppBar(
              title: const Text('Settings'),
              leading: IconButton(
                icon: const Icon(Icons.arrow_back),
                onPressed: () {
                  if (context.canPop()) {
                    context.pop();
                  } else {
                    context.go('/home');
                  }
                },
              ),
            ),
            body: AppLayout.reading(
              context: context,
              child: ListView(
              children: [
                const SizedBox(height: 16),
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                  child: Text(
                    'LINKED ACCOUNTS',
                    style: Theme.of(context).textTheme.labelLarge?.copyWith(
                          letterSpacing: 1.1,
                          fontSize: 11,
                          color: Theme.of(context).colorScheme.onSurfaceVariant,
                        ),
                  ),
                ),
                _buildSettingsTile(
                  context: context,
                  icon: authProvider.currentUser?.hasGoogleLinked == true
                      ? Icons.check_circle
                      : Icons.link,
                  title: authProvider.currentUser?.hasGoogleLinked == true
                      ? 'Google account linked'
                      : 'Link Google account',
                  iconColor: authProvider.currentUser?.hasGoogleLinked == true
                      ? AppTheme.live
                      : null,
                  onTap: () async {
                    final googleSignIn = context.read<GoogleSignInService>();
                    final result = await googleSignIn.signInWithAccountPicker();
                    if (!context.mounted) return;
                    final idToken = result is GoogleSignInNativeSuccess
                        ? result.idToken
                        : null;
                    if (idToken == null) {
                      if (result is GoogleSignInNativeCancelled) return;
                      if (result is GoogleSignInNativeDeveloperError) {
                        // Log technical details for developers, show user-friendly message
                        debugPrint(
                          '[SettingsScreen] Google Sign-In configuration error (SHA-1 not configured)',
                        );
                        AppFeedback.showError(
                          context,
                          'Google Sign-In is not properly configured. Please contact support.',
                          duration: const Duration(seconds: 5),
                        );
                        return;
                      }
                      if (result is GoogleSignInNativeFailure) {
                        AppFeedback.showError(context, result.message);
                        return;
                      }
                      return;
                    }
                    final authProvider = context.read<AuthProvider>();
                    final message = await authProvider.linkGoogle(idToken);
                    if (!context.mounted) return;
                    if (message != null) {
                      AppFeedback.showSuccess(context, message);
                    } else {
                      final errorText =
                          authProvider.error ??
                          'Failed to link Google account.';
                      AppFeedback.showError(context, errorText);
                      // So next tap shows account picker instead of reusing the same account
                      if (errorText.toLowerCase().contains(
                        'already linked to another account',
                      )) {
                        await googleSignIn.signOut();
                      }
                    }
                  },
                ),
                const Divider(),
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                  child: Text(
                    'ACCOUNT',
                    style: Theme.of(context).textTheme.labelLarge?.copyWith(
                          letterSpacing: 1.1,
                          fontSize: 11,
                          color: Theme.of(context).colorScheme.onSurfaceVariant,
                        ),
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                  child: Row(
                    children: [
                      Icon(Icons.lock_outline, color: colorScheme.onSurface),
                      const SizedBox(width: 16),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'Private account',
                              style: TextStyle(
                                fontSize: 16,
                                color: colorScheme.onSurface,
                              ),
                            ),
                            Text(
                              authProvider.currentUser?.isPrivate == true
                                  ? 'Only approved followers can see your trips'
                                  : 'Anyone can see your profile and follow you',
                              style: TextStyle(
                                fontSize: 12,
                                color: colorScheme.onSurfaceVariant,
                              ),
                            ),
                          ],
                        ),
                      ),
                      Switch(
                        value: authProvider.currentUser?.isPrivate ?? false,
                        onChanged: (bool value) async {
                          final auth = context.read<AuthProvider>();
                          final previous = auth.currentUser?.isPrivate ?? false;
                          if (previous == value) return;
                          final success = await auth.togglePrivacy();
                          if (!context.mounted) return;
                          if (success) {
                            AppFeedback.showSuccess(
                              context,
                              value
                                  ? 'Account is now private'
                                  : 'Account is now public',
                            );
                          } else {
                            AppFeedback.showError(
                              context,
                              auth.error ?? 'Failed to update privacy',
                            );
                          }
                        },
                      ),
                    ],
                  ),
                ),
                const Divider(),
                _buildSettingsTile(
                  context: context,
                  icon: Icons.block,
                  title: 'Blocked and restricted',
                  onTap: () => context.push('/settings/safety'),
                ),
                const Divider(),
                _buildSettingsTile(
                  context: context,
                  icon: Icons.privacy_tip_outlined,
                  title: 'Permissions and data',
                  onTap: () => context.push('/settings/permissions'),
                ),
                const Divider(),
                _buildSettingsTile(
                  context: context,
                  icon: Icons.help_outline,
                  title: 'Help and FAQ',
                  onTap: () => context.push('/settings/help'),
                ),
                const Divider(),
                _buildSettingsTile(
                  context: context,
                  icon: Icons.policy_outlined,
                  title: 'Terms and policy',
                  onTap: () => context.push('/legal'),
                ),
                const Divider(),
                _buildSettingsTile(
                  context: context,
                  icon: Icons.lock_outline,
                  title: 'Change Password',
                  onTap: () {
                    showDialog(
                      context: context,
                      builder: (BuildContext dialogContext) {
                        return AlertDialog(
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(16),
                          ),
                          title: const Text('Change Password'),
                          content: const Text(
                            'Are you sure you want to change your password? '
                            'A reset link will be sent to your email.',
                          ),
                          actions: [
                            TextButton(
                              onPressed: () =>
                                  Navigator.of(dialogContext).pop(),
                              child: const Text('Cancel'),
                            ),
                            TextButton(
                              onPressed: () async {
                                Navigator.of(dialogContext).pop();
                                final authProvider = context
                                    .read<AuthProvider>();
                                final user = authProvider.currentUser;

                                if (user != null && user.email.isNotEmpty) {
                                  final success = await authProvider
                                      .forgotPassword(email: user.email);

                                  if (context.mounted) {
                                    if (success) {
                                      AppFeedback.showSuccess(
                                        context,
                                        'Password reset link has been sent to your email.',
                                      );
                                    } else {
                                      AppFeedback.showError(
                                        context,
                                        authProvider.error ??
                                            'Failed to send reset link. Please try again.',
                                      );
                                    }
                                  }
                                } else {
                                  if (context.mounted) {
                                    AppFeedback.showError(
                                      context,
                                      'Unable to retrieve user email. Please try again.',
                                    );
                                  }
                                }
                              },
                              style: TextButton.styleFrom(
                                foregroundColor: colorScheme.primary,
                              ),
                              child: const Text('Change Password'),
                            ),
                          ],
                        );
                      },
                    );
                  },
                ),
                const Divider(),
                _buildSettingsTile(
                  context: context,
                  icon: Icons.logout,
                  title: 'Logout',
                  onTap: () => showLogoutDialog(context),
                ),
                const Divider(),
                _buildSettingsTile(
                  context: context,
                  icon: Icons.delete_outline,
                  title: 'Delete Account',
                  iconColor: Theme.of(context).colorScheme.error,
                  textColor: Theme.of(context).colorScheme.error,
                  onTap: () {
                    showDialog(
                      context: context,
                      builder: (BuildContext dialogContext) {
                        return AlertDialog(
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(16),
                          ),
                          title: Text(
                            'Delete Account',
                            style: TextStyle(color: Theme.of(context).colorScheme.error),
                          ),
                          content: const Text(
                            'Are you sure you want to delete your account? '
                            'This action cannot be undone. All your data will be permanently deleted.',
                          ),
                          actions: [
                            TextButton(
                              onPressed: () =>
                                  Navigator.of(dialogContext).pop(),
                              child: const Text('Cancel'),
                            ),
                            TextButton(
                              onPressed: () async {
                                Navigator.of(dialogContext).pop();

                                showDialog(
                                  context: context,
                                  barrierDismissible: false,
                                  builder: (BuildContext loadingContext) {
                                    return const Center(
                                      child: CircularProgressIndicator(),
                                    );
                                  },
                                );

                                final authProvider = context
                                    .read<AuthProvider>();
                                final success = await authProvider
                                    .deleteAccount();

                                if (context.mounted) {
                                  Navigator.of(context).pop();

                                  if (success) {
                                    if (context.mounted) {
                                      context.go('/login');
                                      AppFeedback.showSuccess(
                                        context,
                                        'Your account has been deleted successfully.',
                                      );
                                    }
                                  } else {
                                    AppFeedback.showError(
                                      context,
                                      authProvider.error ??
                                          'Failed to delete account. Please try again.',
                                    );
                                  }
                                }
                              },
                              style: TextButton.styleFrom(
                                foregroundColor: Theme.of(context).colorScheme.error,
                              ),
                              child: const Text('Delete Account'),
                            ),
                          ],
                        );
                      },
                    );
                  },
                ),
              ],
            ),
            ),
          ),
        );
      },
    );
  }
}
