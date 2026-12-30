import 'package:flutter/widgets.dart';
import 'package:go_router/go_router.dart';

/// Home fallback that keeps an ongoing trip from bouncing straight into the thread.
const Map<String, bool> kExplicitHomeExtra = {'explicitHome': true};

/// Leaves a pushed page with the same reverse slide as the rest of the app.
/// Deep links with nothing to pop use [fallback] instead.
void leaveRoute(
  BuildContext context, {
  String fallback = '/home',
  Object? fallbackExtra = kExplicitHomeExtra,
}) {
  if (context.canPop()) {
    context.pop();
    return;
  }
  context.go(fallback, extra: fallbackExtra);
}
