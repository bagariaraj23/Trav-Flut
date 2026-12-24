import 'package:tripthread/utils/app_permissions.dart';
import 'package:tripthread/utils/error_handler.dart';

/// Turns thrown errors and API strings into short copy a person can act on.
String userFacingError(
  Object? error, {
  String fallback = 'Something went wrong. Please try again.',
}) {
  if (error == null) return fallback;
  if (error is AppPermissionException) return error.message;
  if (error is AppException) {
    return _looksTechnical(error.message) ? fallback : error.message;
  }

  final raw = error.toString().trim();
  if (raw.isEmpty) return fallback;

  final cleaned = raw
      .replaceFirst(RegExp(r'^Exception:\s*'), '')
      .replaceFirst(RegExp(r'^Error:\s*'), '')
      .trim();

  if (_looksTechnical(cleaned) || _looksTechnical(raw)) {
    final handled = ErrorHandler.handleError(error);
    if (!_looksTechnical(handled.message) &&
        handled.message != 'An unexpected error occurred' &&
        handled.message != 'An error occurred') {
      return handled.message;
    }
    return fallback;
  }

  return cleaned;
}

bool _looksTechnical(String message) {
  final lower = message.toLowerCase();
  const markers = [
    'connection reset',
    'connection errored',
    'socketexception',
    'clientexception',
    'dioexception',
    'httpexception',
    'handshakeexception',
    'failed host lookup',
    'network is unreachable',
    'os error',
    'errno',
    'stack trace',
    'xmlhttprequest',
    'prismaclient',
    'econnrefused',
    'timed out',
    'timeout',
    'cannot be solved by the library',
  ];
  return markers.any(lower.contains);
}
