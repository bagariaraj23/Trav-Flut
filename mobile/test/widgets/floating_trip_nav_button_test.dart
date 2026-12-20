import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';
import 'package:tripthread/models/trip.dart';
import 'package:tripthread/providers/trip_provider.dart';
import 'package:tripthread/widgets/floating_trip_nav_button.dart';

class _Trip implements Trip {
  @override
  String get id => 't1';
  @override
  dynamic noSuchMethod(Invocation invocation) => null;
}

class _Trips extends ChangeNotifier implements TripProvider {
  @override
  bool get hasOngoingTrip => true;
  @override
  Trip? get currentTrip => _Trip();
  @override
  dynamic noSuchMethod(Invocation invocation) => null;
}

Widget _page(String name) => Stack(
  children: [
    Scaffold(
      appBar: AppBar(
        title: Text('$name with a very long title that has to be cut off'),
        actions: const [
          IconButton(onPressed: null, icon: Icon(Icons.add)),
          TripNavSlot(),
        ],
      ),
    ),
    const FloatingTripNavButton(),
  ],
);

void main() {
  testWidgets('rests in its slot, toggles both ways and can be dragged', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(360, 800);
    tester.view.devicePixelRatio = 1;
    tester.view.padding = const FakeViewPadding(top: 24);
    addTearDown(tester.view.reset);
    FloatingTripNavButton.resetPosition();

    final router = GoRouter(
      initialLocation: '/home',
      routes: [
        GoRoute(path: '/home', builder: (_, __) => _page('Home')),
        GoRoute(path: '/trip/:id/thread', builder: (_, __) => _page('Thread')),
      ],
    );
    await tester.pumpWidget(
      ChangeNotifierProvider<TripProvider>(
        create: (_) => _Trips(),
        child: MaterialApp.router(routerConfig: router),
      ),
    );
    await tester.pumpAndSettle();

    Rect around(IconData icon) => tester.getRect(
      find
          .ancestor(of: find.byIcon(icon), matching: find.byType(InkWell))
          .first,
    );

    final button = around(Icons.timeline_rounded);
    expect(button, const Rect.fromLTWH(308, 28, 48, 48));
    expect(button.overlaps(around(Icons.add)), isFalse);
    expect(
      button.overlaps(tester.getRect(find.textContaining('Home'))),
      isFalse,
    );

    await tester.tap(find.byIcon(Icons.timeline_rounded));
    await tester.pumpAndSettle();
    expect(find.textContaining('Thread'), findsOneWidget);

    await tester.tap(find.byIcon(Icons.home_rounded));
    await tester.pumpAndSettle();
    expect(find.textContaining('Home'), findsOneWidget);

    await tester.drag(
      find.byIcon(Icons.timeline_rounded),
      const Offset(-200, 300),
    );
    await tester.pumpAndSettle();
    final moved = around(Icons.timeline_rounded);
    expect(moved.left, lessThan(150));
    expect(moved.top, greaterThan(250));
  });
}
