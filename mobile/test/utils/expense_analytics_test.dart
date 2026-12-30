import 'package:flutter_test/flutter_test.dart';
import 'package:tripthread/models/expense.dart';
import 'package:tripthread/utils/expense_analytics.dart';

TripExpense _expense({
  required String id,
  required String category,
  required int amountMinor,
  required String payerId,
  required DateTime createdAt,
}) {
  return TripExpense(
    id: id,
    tripId: 'trip-1',
    createdById: payerId,
    payerId: payerId,
    title: id,
    category: category,
    amountMinor: amountMinor,
    currency: 'INR',
    splitMethod: 'EQUAL',
    createdAt: createdAt,
  );
}

void main() {
  final expenses = [
    _expense(
      id: 'dinner',
      category: 'FOOD',
      amountMinor: 3000,
      payerId: 'alice',
      createdAt: DateTime.utc(2026, 12, 28, 18),
    ),
    _expense(
      id: 'cab',
      category: 'TRANSPORT',
      amountMinor: 1000,
      payerId: 'bob',
      createdAt: DateTime.utc(2026, 12, 29, 9),
    ),
    _expense(
      id: 'lunch',
      category: 'FOOD',
      amountMinor: 2000,
      payerId: 'alice',
      createdAt: DateTime.utc(2026, 12, 29, 13),
    ),
  ];

  test('spendByCategory totals and sorts by amount', () {
    final rows = spendByCategory(expenses);
    expect(rows.map((row) => row.category), ['FOOD', 'TRANSPORT']);
    expect(rows.first.amountMinor, 5000);
    expect(rows.first.count, 2);
    expect(rows.first.shareOf(6000), closeTo(5000 / 6000, 0.0001));
  });

  test('spendByPayer groups bills by who paid', () {
    final rows = spendByPayer(expenses);
    expect(rows.first.userId, 'alice');
    expect(rows.first.amountMinor, 5000);
    expect(rows.last.userId, 'bob');
  });

  test('expensesInCategory keeps the ledger order', () {
    final food = expensesInCategory(expenses, 'FOOD');
    expect(food.map((expense) => expense.id), ['dinner', 'lunch']);
    expect(expensesInCategory(expenses, null), expenses);
  });

  test('expensesForUser keeps bills the person paid or split', () {
    final shared = [
      expenses.first,
      TripExpense(
        id: 'hotel',
        tripId: 'trip-1',
        createdById: 'bob',
        payerId: 'bob',
        title: 'hotel',
        category: 'STAY',
        amountMinor: 4000,
        currency: 'INR',
        splitMethod: 'EQUAL',
        createdAt: DateTime.utc(2026, 12, 30),
        shares: const [
          ExpenseShare(userId: 'alice', shareMinor: 2000),
          ExpenseShare(userId: 'bob', shareMinor: 2000),
        ],
      ),
    ];
    expect(
      expensesForUser(shared, 'alice').map((expense) => expense.id),
      ['dinner', 'hotel'],
    );
    expect(userShareMinor(shared.last, 'alice'), 2000);
    expect(userShareTotalMinor(shared, 'alice'), 2000);
  });
}
