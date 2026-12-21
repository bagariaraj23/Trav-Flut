import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

/// Flutter web can keep a keyboard inset after the keyboard closes.
/// While a text field is focused the inset stays, so composers still rise.
/// After focus leaves, a leftover inset is cleared so the page fills again.
class WebKeyboardInsetGuard extends StatefulWidget {
  final Widget child;

  const WebKeyboardInsetGuard({super.key, required this.child});

  @override
  State<WebKeyboardInsetGuard> createState() => _WebKeyboardInsetGuardState();
}

class _WebKeyboardInsetGuardState extends State<WebKeyboardInsetGuard> {
  @override
  void initState() {
    super.initState();
    if (kIsWeb) {
      FocusManager.instance.addListener(_onFocusChange);
    }
  }

  @override
  void dispose() {
    if (kIsWeb) {
      FocusManager.instance.removeListener(_onFocusChange);
    }
    super.dispose();
  }

  void _onFocusChange() {
    if (mounted) setState(() {});
  }

  bool get _editingText {
    final focusContext = FocusManager.instance.primaryFocus?.context;
    if (focusContext == null) return false;
    return focusContext.widget is EditableText ||
        focusContext.findAncestorWidgetOfExactType<EditableText>() != null;
  }

  @override
  Widget build(BuildContext context) {
    if (!kIsWeb) return widget.child;
    final media = MediaQuery.of(context);
    if (_editingText || media.viewInsets.bottom == 0) {
      return widget.child;
    }
    return MediaQuery(
      data: media.copyWith(viewInsets: EdgeInsets.zero),
      child: widget.child,
    );
  }
}
