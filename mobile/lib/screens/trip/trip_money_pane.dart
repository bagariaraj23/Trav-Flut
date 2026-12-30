import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:tripthread/models/expense.dart';
import 'package:tripthread/providers/auth_provider.dart';
import 'package:tripthread/providers/expense_provider.dart';
import 'package:tripthread/screens/trip/add_expense_sheet.dart';
import 'package:tripthread/utils/app_layout.dart';
import 'package:tripthread/utils/app_theme.dart';
import 'package:tripthread/utils/expense_analytics.dart';
import 'package:tripthread/utils/expense_category_style.dart';
import 'package:tripthread/utils/locale_dates.dart';
import 'package:tripthread/utils/money.dart';
import 'package:tripthread/utils/user_display_labels.dart';
import 'package:tripthread/widgets/chat/chat_avatar.dart';
import 'package:tripthread/widgets/expense/spend_breakdown.dart';

class TripMoneyPane extends StatefulWidget {
  final String tripId;

  const TripMoneyPane({super.key, required this.tripId});

  @override
  State<TripMoneyPane> createState() => _TripMoneyPaneState();
}

class _TripMoneyPaneState extends State<TripMoneyPane> {
  String? _categoryFilter;
  bool _showMineOnly = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _reload();
    });
  }

  Future<void> _reload() async {
    final provider = context.read<ExpenseProvider>();
    final ok = await provider.load(widget.tripId);
    if (!mounted || ok || provider.summary == null) return;
    _showError(provider.error);
  }

  Future<void> _runAction(Future<bool> Function() action) async {
    final ok = await action();
    if (!mounted || ok) return;
    _showError(context.read<ExpenseProvider>().error);
  }

  void _showError(String? message) {
    final text = (message == null || message.isEmpty) ? 'Something went wrong' : message;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(text)));
  }

  String _name(ExpenseSummary summary, String userId) {
    final m = _member(summary, userId);
    if (m == null) return userId;
    return userPersonName(id: m.userId, username: m.username, name: m.name);
  }

  Widget _avatar(ExpenseMemberBalance? member) {
    return ChatAvatar(
      radius: 16,
      avatarUrl: member?.avatarUrl,
      username: member?.username,
      name: member?.name,
    );
  }

  Color _warmSurfaceHighlight(BuildContext context) {
    return Theme.of(context).brightness == Brightness.dark
        ? AppTheme.darkMuted
        : AppTheme.accentSoft;
  }

  ExpenseMemberBalance? _member(ExpenseSummary summary, String id) {
    for (final m in summary.members) {
      if (m.userId == id) return m;
    }
    return null;
  }

  /// Share of the trip after splits. Settlements move cash; they do not change this.
  int _projectedExpenseMinor(ExpenseSummary summary, String? userId) {
    if (userId == null) return 0;
    return _member(summary, userId)?.owedMinor ?? 0;
  }

  String _remainingLabel(int netMinor, String currency) {
    if (netMinor > 0) {
      return 'Gets back ${formatMoneyMinor(netMinor, currency: currency)}';
    }
    if (netMinor < 0) {
      return 'Still owes ${formatMoneyMinor(-netMinor, currency: currency)}';
    }
    return 'Settled';
  }

  List<ExpenseMemberBalance> _membersForViewer(
    ExpenseSummary summary,
    String? currentUserId,
  ) {
    final members = [...summary.members];
    members.sort((a, b) {
      if (a.userId == currentUserId) return -1;
      if (b.userId == currentUserId) return 1;
      return _name(summary, a.userId)
          .toLowerCase()
          .compareTo(_name(summary, b.userId).toLowerCase());
    });
    return members;
  }

  Future<void> _openAdd(ExpenseSummary summary) async {
    await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      builder: (_) => ChangeNotifierProvider.value(
        value: context.read<ExpenseProvider>(),
        child: AddExpenseSheet(summary: summary),
      ),
    );
  }

  String _shareLabel(ExpenseSummary summary, ExpenseShare share) {
    final fromSummary = _member(summary, share.userId);
    if (fromSummary != null) {
      return userPersonName(
        id: fromSummary.userId,
        username: fromSummary.username,
        name: fromSummary.name,
      );
    }
    final u = share.user;
    return userPersonName(
      id: share.userId,
      username: u?.username,
      name: u?.name,
    );
  }

  Future<void> _openExpenseDetail(
    ExpenseSummary summary,
    TripExpense expense,
  ) async {
    final currency = expense.currency;
    final style = expenseCategoryStyle(expense.category);
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      builder: (ctx) {
        final maxHeight = MediaQuery.of(ctx).size.height * 0.75;
        return SafeArea(
          child: ConstrainedBox(
            constraints: BoxConstraints(maxHeight: maxHeight),
            child: SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Center(
                    child: Container(
                      width: 40,
                      height: 4,
                      margin: const EdgeInsets.only(bottom: 12),
                      decoration: BoxDecoration(
                        color: Theme.of(ctx).colorScheme.outlineVariant,
                        borderRadius: BorderRadius.circular(99),
                      ),
                    ),
                  ),
                  Row(
                    children: [
                      CircleAvatar(
                        backgroundColor: style.color.withValues(alpha: 0.16),
                        foregroundColor: style.color,
                        child: Icon(style.icon),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Text(
                          expense.title,
                          style: Theme.of(ctx).textTheme.titleLarge,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  Text(
                    '${style.label} · '
                    '${formatMoneyMinor(expense.amountMinor, currency: currency)} · '
                    '${expense.splitMethod == 'EQUAL' ? 'Equal split' : expense.splitMethod.toLowerCase()}',
                    style: Theme.of(ctx).textTheme.bodyMedium?.copyWith(
                          color: Theme.of(ctx).colorScheme.onSurfaceVariant,
                        ),
                  ),
                  if (expense.payer != null) ...[
                    const SizedBox(height: 4),
                    Text(
                      'Paid by ${userPersonName(id: expense.payer!.id, username: expense.payer!.username, name: expense.payer!.name)}',
                      style: Theme.of(ctx).textTheme.bodySmall,
                    ),
                  ],
                  const SizedBox(height: 4),
                  Text(
                    LocaleDates.mediumDateTime(expense.createdAt.toLocal()),
                    style: Theme.of(ctx).textTheme.bodySmall,
                  ),
                  if (expense.note != null && expense.note!.isNotEmpty) ...[
                    const SizedBox(height: 8),
                    Text(expense.note!),
                  ],
                  const SizedBox(height: 16),
                  Text(
                    'Each person\'s share',
                    style: Theme.of(ctx).textTheme.titleSmall,
                  ),
                  const SizedBox(height: 8),
                  if (expense.shares.isEmpty)
                    const Text('No share details available.')
                  else
                    ...expense.shares.map((share) {
                      final name = _shareLabel(summary, share);
                      final pct = expense.amountMinor > 0
                          ? (share.shareMinor * 100 / expense.amountMinor)
                          : 0.0;
                      final weightNote = share.weight != null
                          ? ' · ${share.weight} share${share.weight == 1 ? '' : 's'}'
                          : '';
                      return ListTile(
                        contentPadding: EdgeInsets.zero,
                        leading: ChatAvatar(
                          radius: 16,
                          avatarUrl: share.user?.avatarUrl,
                          username: share.user?.username,
                          name: share.user?.name ?? name,
                        ),
                        title: Text(name),
                        subtitle: Text(
                          '${pct.toStringAsFixed(pct % 1 == 0 ? 0 : 1)}%$weightNote',
                        ),
                        trailing: Text(
                          formatMoneyMinor(share.shareMinor, currency: currency),
                          style: const TextStyle(fontWeight: FontWeight.w700),
                        ),
                      );
                    }),
                ],
              ),
            ),
          ),
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final currentUserId = context.read<AuthProvider>().currentUser?.id;
    return AppLayout.reading(
      context: context,
      child: Consumer<ExpenseProvider>(
      builder: (context, provider, _) {
        if (provider.isLoading && provider.summary == null) {
          return const Center(child: CircularProgressIndicator());
        }
        if (provider.error != null && provider.summary == null) {
          return Center(
            child: Padding(
              padding: const EdgeInsets.all(24),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(provider.error!),
                  const SizedBox(height: 12),
                  FilledButton(
                    onPressed: () => provider.load(widget.tripId),
                    child: const Text('Retry'),
                  ),
                ],
              ),
            ),
          );
        }
        final summary = provider.summary;
        if (summary == null) {
          return const Center(child: Text('No money data yet'));
        }
        final currency = summary.currency;
        final projectedExpense = _projectedExpenseMinor(summary, currentUserId);
        final scopedExpenses = _showMineOnly
            ? expensesForUser(provider.expenses, currentUserId)
            : provider.expenses;
        final visibleExpenses = expensesInCategory(scopedExpenses, _categoryFilter);
        final myShareTotal = userShareTotalMinor(scopedExpenses, currentUserId);
        String headline;
        if (summary.myNetMinor > 0) {
          headline = 'You are owed ${formatMoneyMinor(summary.myNetMinor, currency: currency)}';
        } else if (summary.myNetMinor < 0) {
          headline = 'You owe ${formatMoneyMinor(-summary.myNetMinor, currency: currency)}';
        } else {
          headline = 'All settled';
        }

        return Stack(
          children: [
            RefreshIndicator(
              onRefresh: _reload,
              child: ListView(
                key: const Key('trip-money-list'),
                padding: const EdgeInsets.fromLTRB(16, 16, 16, 112),
                children: [
                  Card(
                    color: _warmSurfaceHighlight(context),
                    child: Padding(
                      padding: const EdgeInsets.all(16),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            headline,
                            style: Theme.of(context).textTheme.titleMedium?.copyWith(
                                  fontWeight: FontWeight.w700,
                                ),
                          ),
                          const SizedBox(height: 4),
                          Text(
                            'Trip total ${formatMoneyMinor(summary.totalSpendMinor, currency: currency)} · $currency',
                            style: Theme.of(context).textTheme.bodySmall,
                          ),
                          const SizedBox(height: 12),
                          Text(
                            'Your projected expense',
                            style: Theme.of(context).textTheme.bodySmall?.copyWith(
                                  color: Theme.of(context).colorScheme.onSurfaceVariant,
                                ),
                          ),
                          Text(
                            formatMoneyMinor(projectedExpense, currency: currency),
                            style: Theme.of(context).textTheme.headlineSmall?.copyWith(
                                  fontWeight: FontWeight.w700,
                                ),
                          ),
                        ],
                      ),
                    ),
                  ),
                  if (provider.expenses.isNotEmpty) ...[
                    const SizedBox(height: 16),
                    SpendBreakdown(
                      expenses: provider.expenses,
                      currency: currency,
                      selectedCategory: _categoryFilter,
                      onSelectCategory: (category) {
                        setState(() => _categoryFilter = category);
                      },
                      nameFor: (userId) => _name(summary, userId),
                    ),
                  ],
                  if (summary.members.isNotEmpty) ...[
                    const SizedBox(height: 16),
                    Text(
                      'Everyone\'s projected expense',
                      style: Theme.of(context).textTheme.titleSmall,
                    ),
                    const SizedBox(height: 4),
                    Text(
                      'Live share of the trip for each person. Only people on this trip can see this.',
                      style: Theme.of(context).textTheme.bodySmall?.copyWith(
                            color: Theme.of(context).colorScheme.onSurfaceVariant,
                          ),
                    ),
                    const SizedBox(height: 8),
                    ..._membersForViewer(summary, currentUserId).map((member) {
                      final isSelf = member.userId == currentUserId;
                      final share = summary.totalSpendMinor <= 0
                          ? 0.0
                          : member.owedMinor / summary.totalSpendMinor;
                      return Card(
                        child: Padding(
                          padding: const EdgeInsets.fromLTRB(12, 10, 12, 12),
                          child: Column(
                            children: [
                              Row(
                                children: [
                                  _avatar(member),
                                  const SizedBox(width: 12),
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment: CrossAxisAlignment.start,
                                      children: [
                                        Text(
                                          isSelf
                                              ? '${_name(summary, member.userId)} (You)'
                                              : _name(summary, member.userId),
                                          style: const TextStyle(fontWeight: FontWeight.w600),
                                        ),
                                        Text(
                                          'Paid ${formatMoneyMinor(member.paidMinor, currency: currency)} · ${_remainingLabel(member.netMinor, currency)}',
                                          style: Theme.of(context).textTheme.bodySmall?.copyWith(
                                                color: Theme.of(context)
                                                    .colorScheme
                                                    .onSurfaceVariant,
                                              ),
                                        ),
                                      ],
                                    ),
                                  ),
                                  Text(
                                    formatMoneyMinor(member.owedMinor, currency: currency),
                                    style: const TextStyle(fontWeight: FontWeight.w700),
                                  ),
                                ],
                              ),
                              const SizedBox(height: 8),
                              ClipRRect(
                                borderRadius: BorderRadius.circular(99),
                                child: LinearProgressIndicator(
                                  value: share.clamp(0, 1),
                                  minHeight: 6,
                                  backgroundColor: Theme.of(context)
                                      .colorScheme
                                      .outlineVariant
                                      .withValues(alpha: 0.4),
                                ),
                              ),
                            ],
                          ),
                        ),
                      );
                    }),
                  ],
                  const SizedBox(height: 16),
                  Text('Who pays whom', style: Theme.of(context).textTheme.titleSmall),
                  const SizedBox(height: 8),
                  if (summary.openTransfers.isEmpty)
                    const Padding(
                      padding: EdgeInsets.only(bottom: 12),
                      child: Text('No open payments.'),
                    )
                  else
                    ...summary.openTransfers.map((t) {
                      return Card(
                        child: Padding(
                          padding: const EdgeInsets.fromLTRB(12, 10, 4, 10),
                          child: Row(
                            children: [
                              _avatar(_member(summary, t.fromUserId)),
                              const SizedBox(width: 8),
                              Icon(
                                Icons.arrow_forward,
                                size: 16,
                                color: Theme.of(context).colorScheme.onSurfaceVariant,
                              ),
                              const SizedBox(width: 8),
                              _avatar(_member(summary, t.toUserId)),
                              const SizedBox(width: 12),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      '${_name(summary, t.fromUserId)} pays ${_name(summary, t.toUserId)}',
                                      maxLines: 2,
                                      overflow: TextOverflow.ellipsis,
                                      style: const TextStyle(fontWeight: FontWeight.w600),
                                    ),
                                    Text(
                                      formatMoneyMinor(t.amountMinor, currency: currency),
                                      style: Theme.of(context).textTheme.bodySmall,
                                    ),
                                  ],
                                ),
                              ),
                              if (t.canMarkPaid)
                                PopupMenuButton<String>(
                                  tooltip: 'Settlement actions',
                                  icon: Icon(
                                    Icons.more_vert,
                                    color: Theme.of(context)
                                        .colorScheme
                                        .onSurfaceVariant,
                                  ),
                                  onSelected: (value) {
                                    if (value == 'mark_paid') {
                                      _runAction(() => provider.markPaid(t));
                                    }
                                  },
                                  itemBuilder: (ctx) => const [
                                    PopupMenuItem(
                                      value: 'mark_paid',
                                      child: Text('Mark as paid'),
                                    ),
                                  ],
                                ),
                            ],
                          ),
                        ),
                      );
                    }),
                  if (summary.recordedSettlements.isNotEmpty) ...[
                    const SizedBox(height: 16),
                    Text('Already paid', style: Theme.of(context).textTheme.titleSmall),
                    ...summary.recordedSettlements.map((s) {
                      return ListTile(
                        dense: true,
                        contentPadding: EdgeInsets.zero,
                        title: Text(
                          '${_name(summary, s.fromUserId)} paid ${_name(summary, s.toUserId)} ${formatMoneyMinor(s.amountMinor, currency: currency)}',
                        ),
                      );
                    }),
                  ],
                  const SizedBox(height: 16),
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          'Expenses',
                          style: Theme.of(context).textTheme.titleSmall,
                        ),
                      ),
                      if (_categoryFilter != null)
                        TextButton(
                          onPressed: () => setState(() => _categoryFilter = null),
                          child: const Text('Show all'),
                        ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  SegmentedButton<bool>(
                    segments: const [
                      ButtonSegment<bool>(
                        value: false,
                        label: Text('All'),
                        icon: Icon(Icons.receipt_long_outlined),
                      ),
                      ButtonSegment<bool>(
                        value: true,
                        label: Text('Mine'),
                        icon: Icon(Icons.person_outline),
                      ),
                    ],
                    selected: {_showMineOnly},
                    onSelectionChanged: (value) {
                      setState(() => _showMineOnly = value.first);
                    },
                  ),
                  if (_showMineOnly) ...[
                    const SizedBox(height: 12),
                    Card(
                      color: _warmSurfaceHighlight(context),
                      child: Padding(
                        padding: const EdgeInsets.all(16),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'Your share',
                              style: Theme.of(context).textTheme.bodySmall?.copyWith(
                                    color: Theme.of(context).colorScheme.onSurfaceVariant,
                                  ),
                            ),
                            Text(
                              formatMoneyMinor(myShareTotal, currency: currency),
                              style: Theme.of(context).textTheme.headlineSmall?.copyWith(
                                    fontWeight: FontWeight.w700,
                                  ),
                            ),
                            const SizedBox(height: 4),
                            Text(
                              '${scopedExpenses.length} ${scopedExpenses.length == 1 ? 'expense' : 'expenses'} you paid, added, or split',
                              style: Theme.of(context).textTheme.bodySmall,
                            ),
                          ],
                        ),
                      ),
                    ),
                  ],
                  const SizedBox(height: 12),
                  if (scopedExpenses.isNotEmpty)
                    SingleChildScrollView(
                      scrollDirection: Axis.horizontal,
                      child: Row(
                        children: [
                          Padding(
                            padding: const EdgeInsets.only(right: 8),
                            child: FilterChip(
                              label: const Text('All'),
                              selected: _categoryFilter == null,
                              onSelected: (_) => setState(() => _categoryFilter = null),
                            ),
                          ),
                          for (final row in spendByCategory(scopedExpenses))
                            Padding(
                              padding: const EdgeInsets.only(right: 8),
                              child: FilterChip(
                                avatar: Icon(
                                  expenseCategoryStyle(row.category).icon,
                                  size: 16,
                                  color: expenseCategoryStyle(row.category).color,
                                ),
                                label: Text(expenseCategoryStyle(row.category).label),
                                selected: _categoryFilter == row.category,
                                onSelected: (_) => setState(() {
                                  _categoryFilter = _categoryFilter == row.category
                                      ? null
                                      : row.category;
                                }),
                              ),
                            ),
                        ],
                      ),
                    ),
                  const SizedBox(height: 12),
                  if (summary.recordedSettlements.isNotEmpty)
                    Padding(
                      padding: const EdgeInsets.only(top: 8, bottom: 8),
                      child: Material(
                        color: _warmSurfaceHighlight(context),
                        borderRadius: BorderRadius.circular(12),
                        child: Padding(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 12,
                            vertical: 10,
                          ),
                          child: Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Icon(
                                Icons.lock_outline,
                                size: 18,
                                color: Theme.of(context).colorScheme.secondary,
                              ),
                              const SizedBox(width: 8),
                              Expanded(
                                child: Text(
                                  'Splits are locked after a settlement is recorded.',
                                  style: Theme.of(context)
                                      .textTheme
                                      .bodySmall
                                      ?.copyWith(
                                        fontWeight: FontWeight.w500,
                                      ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  if (provider.expenses.isEmpty)
                    const Text('No expenses yet. Log what you spent.')
                  else if (_showMineOnly && scopedExpenses.isEmpty)
                    const Text('You have no expenses on this trip yet.')
                  else if (visibleExpenses.isEmpty)
                    const Text('No expenses in this category.')
                  else
                    ...visibleExpenses.map((e) {
                      final payer = e.payer;
                      final splitsLocked = summary.recordedSettlements.isNotEmpty;
                      final canDelete =
                          !splitsLocked && e.createdById == currentUserId;
                      final style = expenseCategoryStyle(e.category);
                      final myShare = userShareMinor(e, currentUserId);
                      return Card(
                        margin: const EdgeInsets.only(bottom: 10),
                        child: ListTile(
                          onTap: () => _openExpenseDetail(summary, e),
                          leading: CircleAvatar(
                            backgroundColor: style.color.withValues(alpha: 0.16),
                            foregroundColor: style.color,
                            child: Icon(style.icon, size: 20),
                          ),
                          title: Text(e.title),
                          subtitle: Text(
                            _showMineOnly
                                ? '${style.label} · ${LocaleDates.monthDay(e.createdAt.toLocal())}'
                                : '${style.label} · ${payer != null ? userPersonName(id: payer.id, username: payer.username, name: payer.name) : 'Someone'} paid · ${LocaleDates.monthDay(e.createdAt.toLocal())}',
                          ),
                          trailing: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Text(
                                formatMoneyMinor(
                                  _showMineOnly && myShare != null ? myShare : e.amountMinor,
                                  currency: e.currency,
                                ),
                                style: const TextStyle(fontWeight: FontWeight.w600),
                              ),
                              if (canDelete)
                                IconButton(
                                  tooltip: 'Delete expense',
                                  icon: const Icon(Icons.delete_outline),
                                  onPressed: () async {
                                    final confirm = await showDialog<bool>(
                                      context: context,
                                      builder: (ctx) => AlertDialog(
                                        title: const Text('Delete expense?'),
                                        content: const Text(
                                          'This removes the split. You can add a new one after.',
                                        ),
                                        actions: [
                                          TextButton(
                                            onPressed: () => Navigator.pop(ctx, false),
                                            child: const Text('Cancel'),
                                          ),
                                          FilledButton(
                                            onPressed: () => Navigator.pop(ctx, true),
                                            child: const Text('Delete'),
                                          ),
                                        ],
                                      ),
                                    );
                                    if (confirm == true && context.mounted) {
                                      await _runAction(() => provider.deleteExpense(e.id));
                                    }
                                  },
                                ),
                            ],
                          ),
                        ),
                      );
                    }),
                ],
              ),
            ),
            Positioned(
              right: 16,
              bottom: 16,
              child: FloatingActionButton.extended(
                onPressed: () => _openAdd(summary),
                icon: const Icon(Icons.add),
                label: const Text('Add expense'),
              ),
            ),
          ],
        );
      },
      ),
    );
  }
}
