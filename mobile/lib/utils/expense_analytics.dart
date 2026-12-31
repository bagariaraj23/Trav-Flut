import 'package:tripthread/models/expense.dart';

const kExpenseCategories = [
  'FOOD',
  'STAY',
  'TRANSPORT',
  'ACTIVITIES',
  'SHOPPING',
  'OTHER',
];

class CategorySpend {
  final String category;
  final int amountMinor;
  final int count;

  const CategorySpend({
    required this.category,
    required this.amountMinor,
    required this.count,
  });

  double shareOf(int totalMinor) {
    if (totalMinor <= 0) return 0;
    return amountMinor / totalMinor;
  }
}

class PayerSpend {
  final String userId;
  final int amountMinor;
  final int count;

  const PayerSpend({
    required this.userId,
    required this.amountMinor,
    required this.count,
  });
}

class DaySpend {
  final DateTime day;
  final int amountMinor;

  const DaySpend({required this.day, required this.amountMinor});
}

int expenseTotalMinor(List<TripExpense> expenses) {
  var total = 0;
  for (final expense in expenses) {
    total += expense.amountMinor;
  }
  return total;
}

List<CategorySpend> spendByCategory(List<TripExpense> expenses) {
  final amounts = <String, int>{};
  final counts = <String, int>{};
  for (final expense in expenses) {
    final category = kExpenseCategories.contains(expense.category)
        ? expense.category
        : 'OTHER';
    amounts[category] = (amounts[category] ?? 0) + expense.amountMinor;
    counts[category] = (counts[category] ?? 0) + 1;
  }
  final rows = amounts.entries
      .map(
        (entry) => CategorySpend(
          category: entry.key,
          amountMinor: entry.value,
          count: counts[entry.key] ?? 0,
        ),
      )
      .toList();
  rows.sort((a, b) {
    final byAmount = b.amountMinor.compareTo(a.amountMinor);
    if (byAmount != 0) return byAmount;
    return a.category.compareTo(b.category);
  });
  return rows;
}

List<PayerSpend> spendByPayer(List<TripExpense> expenses) {
  final amounts = <String, int>{};
  final counts = <String, int>{};
  for (final expense in expenses) {
    amounts[expense.payerId] = (amounts[expense.payerId] ?? 0) + expense.amountMinor;
    counts[expense.payerId] = (counts[expense.payerId] ?? 0) + 1;
  }
  final rows = amounts.entries
      .map(
        (entry) => PayerSpend(
          userId: entry.key,
          amountMinor: entry.value,
          count: counts[entry.key] ?? 0,
        ),
      )
      .toList();
  rows.sort((a, b) {
    final byAmount = b.amountMinor.compareTo(a.amountMinor);
    if (byAmount != 0) return byAmount;
    return a.userId.compareTo(b.userId);
  });
  return rows;
}

List<DaySpend> spendByDay(List<TripExpense> expenses) {
  final amounts = <DateTime, int>{};
  for (final expense in expenses) {
    final local = expense.createdAt.toLocal();
    final day = DateTime(local.year, local.month, local.day);
    amounts[day] = (amounts[day] ?? 0) + expense.amountMinor;
  }
  final rows = amounts.entries
      .map((entry) => DaySpend(day: entry.key, amountMinor: entry.value))
      .toList();
  rows.sort((a, b) => a.day.compareTo(b.day));
  return rows;
}

List<TripExpense> expensesInCategory(
  List<TripExpense> expenses,
  String? category,
) {
  if (category == null || category.isEmpty) return expenses;
  return expenses.where((expense) {
    final value = kExpenseCategories.contains(expense.category)
        ? expense.category
        : 'OTHER';
    return value == category;
  }).toList();
}

bool expenseInvolvesUser(TripExpense expense, String userId) {
  if (expense.createdById == userId || expense.payerId == userId) return true;
  return expense.shares.any((share) => share.userId == userId);
}

List<TripExpense> expensesForUser(List<TripExpense> expenses, String? userId) {
  if (userId == null || userId.isEmpty) return const [];
  return expenses.where((expense) => expenseInvolvesUser(expense, userId)).toList();
}

int? userShareMinor(TripExpense expense, String? userId) {
  if (userId == null) return null;
  for (final share in expense.shares) {
    if (share.userId == userId) return share.shareMinor;
  }
  return null;
}

int userShareTotalMinor(List<TripExpense> expenses, String? userId) {
  var total = 0;
  for (final expense in expenses) {
    total += userShareMinor(expense, userId) ?? 0;
  }
  return total;
}
