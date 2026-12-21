import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';
import 'package:tripthread/providers/place_provider.dart';
import 'package:tripthread/providers/trip_provider.dart';
import 'package:tripthread/screens/post/compose_post_screen.dart';
import 'package:tripthread/screens/trip/create_trip_screen.dart';
import 'package:tripthread/services/api_service.dart';
import 'package:tripthread/services/media_service.dart';
import 'package:tripthread/services/trip_service.dart';

GoRouter _router({required String initialLocation}) {
  return GoRouter(
    initialLocation: initialLocation,
    routes: [
      GoRoute(
        path: '/home',
        builder: (context, state) => const Scaffold(
          body: Text('Home feed'),
        ),
      ),
      GoRoute(
        path: '/compose',
        builder: (context, state) => const ComposePostScreen(),
      ),
      GoRoute(
        path: '/compose/:postId',
        builder: (context, state) => ComposePostScreen(
          postId: state.pathParameters['postId'],
        ),
      ),
      GoRoute(
        path: '/create-trip',
        builder: (context, state) => const CreateTripScreen(),
      ),
    ],
  );
}

Future<void> _pumpApp(
  WidgetTester tester, {
  required String initialLocation,
}) async {
  final api = ApiService();
  await tester.pumpWidget(
    MultiProvider(
      providers: [
        Provider<ApiService>.value(value: api),
        Provider<MediaService>(create: (_) => MediaService(api)),
        ChangeNotifierProvider<PlaceProvider>(
          create: (_) => PlaceProvider(apiService: api),
        ),
        ChangeNotifierProvider<TripProvider>(
          create: (_) => TripProvider(tripService: TripService()),
        ),
      ],
      child: MaterialApp.router(
        routerConfig: _router(initialLocation: initialLocation),
      ),
    ),
  );
  await tester.pump();
}

void main() {
  testWidgets('new post has no back button and system back goes Home',
      (tester) async {
    await _pumpApp(tester, initialLocation: '/compose');

    expect(find.text('New post'), findsOneWidget);
    expect(find.byType(BackButton), findsNothing);
    expect(find.byIcon(Icons.arrow_back), findsNothing);
    expect(find.byIcon(Icons.close), findsNothing);

    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();

    expect(find.text('Home feed'), findsOneWidget);
  });

  testWidgets('plan a new trip has no close button and system back goes Home',
      (tester) async {
    await _pumpApp(tester, initialLocation: '/create-trip');

    expect(find.text('Plan a New Trip'), findsWidgets);
    expect(find.byType(BackButton), findsNothing);
    expect(find.byIcon(Icons.arrow_back), findsNothing);
    expect(find.byIcon(Icons.close), findsNothing);

    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();

    expect(find.text('Home feed'), findsOneWidget);
  });
}
