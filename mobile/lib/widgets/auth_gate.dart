import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:tripthread/providers/auth_provider.dart';
import 'package:go_router/go_router.dart';

class AuthGate extends StatelessWidget {
  final Widget child;
  const AuthGate({required this.child, super.key});

  @override
  Widget build(BuildContext context) {
    final auth = context.watch<AuthProvider>();
    // Keep deep-linked screens from fetching before session restore finishes.
    // Check loading before looking up the router: MaterialApp.builder may not
    // expose GoRouter yet, and returning child in that case mounted the route.
    if (auth.isLoading) {
      return const SizedBox.shrink();
    }

    GoRouter? router;
    try {
      router = GoRouter.of(context);
    } catch (_) {
      // Router not found yet (e.g., splash root/etc). Don't crash.
      return child;
    }
    final location = router.routerDelegate.currentConfiguration.uri.toString();

    if (!auth.isAuthenticated &&
        location != '/login' &&
        location != '/signup' &&
        location != '/forgot-password' &&
        !location.startsWith('/reset-password')) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        final redirectLoc =
            router?.routerDelegate.currentConfiguration.uri.toString();
        if (redirectLoc != '/login') {
          router?.go('/login');
        }
      });
      return const SizedBox.shrink();
    }
    return child;
  }
}
