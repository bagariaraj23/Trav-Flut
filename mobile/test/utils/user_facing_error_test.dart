import 'package:flutter_test/flutter_test.dart';
import 'package:tripthread/utils/user_facing_error.dart';

void main() {
  test('hides connection reset details from users', () {
    const raw =
        'The connection errored: Connection reset by peer. This indicates an error which most likely cannot be solved by the library.';
    expect(
      userFacingError(raw, fallback: 'Could not search places. Check your connection and try again.'),
      'Could not search places. Check your connection and try again.',
    );
  });

  test('keeps short validation messages', () {
    expect(userFacingError('Add a reason / title'), 'Add a reason / title');
  });
}
