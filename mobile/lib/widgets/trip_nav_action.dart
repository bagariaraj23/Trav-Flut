import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';
import 'package:tripthread/providers/trip_provider.dart';

/// App-bar shortcut between Home and the ongoing trip's thread.
///
/// It takes no space without an ongoing trip. It lives in the app bar so it
/// never covers posts, totals or buttons.
class TripNavAction extends StatelessWidget {
  /// True on the thread screen, where the shortcut leads back to Home.
  final bool toHome;

  const TripNavAction({super.key, this.toHome = false});

  @override
  Widget build(BuildContext context) {
    final trip = context.select<TripProvider, String?>(
      (p) => p.hasOngoingTrip ? p.currentTrip?.id : null,
    );
    if (trip == null) return const SizedBox.shrink();
    return IconButton(
      icon: Icon(toHome ? Icons.home_outlined : Icons.timeline),
      tooltip: toHome ? 'Home' : 'Ongoing trip',
      onPressed: () => toHome
          ? context.go('/home', extra: {'explicitHome': true})
          : context.go('/trip/$trip/thread'),
    );
  }
}
