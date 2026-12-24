import 'package:flutter/widgets.dart';
import 'package:go_router/go_router.dart';

/// GoRouter `extra` that tells a chat screen where its back button should go.
Map<String, String> chatReturnExtra(String from) => {'from': from};

/// The screen that opened this chat, when the caller recorded one.
String? chatReturnLocation(BuildContext context) {
  final extra = GoRouterState.of(context).extra;
  if (extra is! Map) return null;
  final from = extra['from'];
  if (from is! String) return null;
  if (!from.startsWith('/') || from.startsWith('//') || from.contains('://')) {
    return null;
  }
  return from;
}

/// Leaves a pushed chat route with the same reverse animation as other pages.
void leaveChatRoute(BuildContext context, {required String fallback}) {
  if (context.canPop()) {
    context.pop();
    return;
  }
  context.go(chatReturnLocation(context) ?? fallback);
}

/// Back from chat details returns to that chat and keeps its return location.
void leaveChatSettings(BuildContext context, String conversationId) {
  if (context.canPop()) {
    context.pop();
    return;
  }
  context.go(
    '/chat/$conversationId',
    extra: GoRouterState.of(context).extra,
  );
}
