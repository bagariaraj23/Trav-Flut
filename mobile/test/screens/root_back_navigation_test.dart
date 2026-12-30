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
        builder: (context, state) => Scaffold(
          body: const Text('Home feed'),
          floatingActionButton: FloatingActionButton(
            onPressed: () => context.push(
              initialLocation == '/create-trip' ? '/create-trip' : '/compose',
            ),
            child: const Icon(Icons.add),
          ),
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
  testWidgets('new post opened as the first page still returns Home',
      (tester) async {
    await _pumpApp(tester, initialLocation: '/compose');

    expect(find.text('New post'), findsOneWidget);
    expect(find.byIcon(Icons.arrow_back), findsOneWidget);

    await tester.tap(find.byIcon(Icons.arrow_back));
    await tester.pumpAndSettle();

    expect(find.text('Home feed'), findsOneWidget);
  });

  testWidgets('plan a new trip opened as the first page still returns Home',
      (tester) async {
    await _pumpApp(tester, initialLocation: '/create-trip');

    expect(find.text('Plan a New Trip'), findsWidgets);
    expect(find.byIcon(Icons.arrow_back), findsOneWidget);

    await tester.tap(find.byIcon(Icons.arrow_back));
    await tester.pumpAndSettle();

    expect(find.text('Home feed'), findsOneWidget);
  });

  testWidgets('new post back pops to the page that opened it', (tester) async {
    await _pumpApp(tester, initialLocation: '/home');

    await tester.tap(find.byType(FloatingActionButton));
    await tester.pumpAndSettle();
    expect(find.text('New post'), findsOneWidget);

    await tester.tap(find.byIcon(Icons.arrow_back));
    await tester.pumpAndSettle();

    expect(find.text('Home feed'), findsOneWidget);
    expect(find.text('New post'), findsNothing);
  });

  testWidgets('plan a new trip back pops to the page that opened it',
      (tester) async {
    await _pumpApp(tester, initialLocation: '/home');

    // Home FAB in this test opens compose unless the initial route is create-trip.
    // Push create-trip from a dedicated home button by navigating after pump.
    final router = GoRouter.of(tester.element(find.text('Home feed')));
    router.push('/create-trip');
    await tester.pumpAndSettle();
    expect(find.text('Plan a New Trip'), findsWidgets);

    await tester.tap(find.byIcon(Icons.arrow_back));
    await tester.pumpAndSettle();

    expect(find.text('Home feed'), findsOneWidget);
    expect(find.text('Plan a New Trip'), findsNothing);
  });
}
