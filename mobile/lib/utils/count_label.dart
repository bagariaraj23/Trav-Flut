/// "1 entry", "3 entries". [many] defaults to [one] with an "s".
String countLabel(int count, String one, [String? many]) =>
    '$count ${count == 1 ? one : many ?? '${one}s'}';
