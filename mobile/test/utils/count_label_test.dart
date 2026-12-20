import 'package:flutter_test/flutter_test.dart';
import 'package:tripthread/utils/count_label.dart';

void main() {
  test('uses the singular only for one', () {
    expect(countLabel(1, 'person', 'people'), '1 person');
    expect(countLabel(0, 'person', 'people'), '0 people');
    expect(countLabel(2, 'member'), '2 members');
  });
}
