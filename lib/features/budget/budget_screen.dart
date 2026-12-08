import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../../core/categories.dart';
import '../../core/format.dart';
import '../../core/theme.dart';
import '../../core/widgets.dart';
import '../../data/database.dart';
import '../reports/report_service.dart';
import 'budget_math.dart';

class _BudgetData {
  final Map<String, double> limits;
  final Map<String, double> spent;
  final List<String> categories;
  _BudgetData(this.limits, this.spent, this.categories);
}

class BudgetScreen extends StatefulWidget {
  final AppDb db;
  const BudgetScreen({super.key, required this.db});

  @override
  State<BudgetScreen> createState() => _BudgetScreenState();
}

class _BudgetScreenState extends State<BudgetScreen> {
  DateTime _month = DateTime.now();
  late Future<_BudgetData> _future = _load();

  Future<_BudgetData> _load() async {
    final r = rangeFor(ReportPeriod.monthly, _month);
    final rows = await widget.db
        .between(r.start, r.end.subtract(const Duration(milliseconds: 1)));
    return _BudgetData(await widget.db.budgetMap(), summarize(rows).byCategory,
        await widget.db.allCategories());
  }

  void _reload() => setState(() {
        _future = _load();
      });

  void _go(int n) {
    _month = shift(ReportPeriod.monthly, _month, n);
    _reload();
  }

  Color _statusColor(BuildContext c, double ratio) {
    if (isOverBudget(ratio)) return AppColors.expense(c);
    if (isNearBudgetLimit(ratio)) return AppColors.warning(c);
    return Theme.of(c).colorScheme.primary;
  }

  Future<void> _edit(_BudgetData d, {String? category}) async {
    final taken = d.limits.keys.toSet();
    final options = d.categories
        .where((c) =>
            c != 'Income' &&
            c != 'Cash Deposit' &&
            (c == category || !taken.contains(c)))
        .toList();
    final res = await showDialog<(String, double)>(
      context: context,
      builder: (_) => _BudgetDialog(
        options: options,
        category: category,
        limit: category == null ? null : d.limits[category],
      ),
    );
    if (res == null) return;
    await widget.db.setBudget(res.$1, res.$2);
    _reload();
  }

  Future<void> _remove(String category) async {
    if (!await confirm(context,
        title: 'Remove budget?',
        message: 'Stop tracking a limit for $category.',
        action: 'Remove')) {
      return;
    }
    await widget.db.deleteBudget(category);
    _reload();
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Scaffold(
      appBar: AppBar(title: const Text('Budget')),
      floatingActionButton: FutureBuilder<_BudgetData>(
        future: _future,
        builder: (_, snap) => snap.hasData
            ? FloatingActionButton.extended(
                onPressed: () => _edit(snap.data!),
                icon: const Icon(Icons.add_rounded),
                label: const Text('Add budget'),
              )
            : const SizedBox.shrink(),
      ),
      body: ContentWidth(
        child: FutureBuilder<_BudgetData>(
          future: _future,
          builder: (context, snap) {
            if (!snap.hasData) {
              return const Center(child: CircularProgressIndicator());
            }
            final d = snap.data!;
            final entries = d.limits.entries.toList()
              ..sort((a, b) => ((d.spent[b.key] ?? 0) / b.value)
                  .compareTo((d.spent[a.key] ?? 0) / a.value));
            final totals = budgetTotals(d.limits, d.spent);
            final unbudgeted = d.spent.entries
                .where((e) => !d.limits.containsKey(e.key))
                .toList();

            final daysLeft = daysLeftInMonth(_month);
            var i = 0;
            Widget stagger(Widget w) => FadeSlideIn(index: i++, child: w);

            return ListView(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 112),
              children: [
                stagger(Row(children: [
                  IconButton.filledTonal(
                      icon: const Icon(Icons.chevron_left_rounded),
                      onPressed: () => _go(-1)),
                  Expanded(
                    child: Text(_monthLabel(_month),
                        textAlign: TextAlign.center,
                        style: Theme.of(context).textTheme.titleMedium),
                  ),
                  IconButton.filledTonal(
                      icon: const Icon(Icons.chevron_right_rounded),
                      onPressed: () => _go(1)),
                ])),
                const SizedBox(height: 12),
                if (entries.isEmpty)
                  stagger(EmptyState(
                    icon: Icons.pie_chart_rounded,
                    title: 'No budgets yet',
                    message:
                        'Set a monthly limit for categories like Groceries or '
                        'Eating Out and track progress here.',
                    actionLabel: 'Create first budget',
                    onAction: () => _edit(d),
                  ))
                else ...[
                  stagger(
                      _overall(context, totals.limit, totals.spent, daysLeft)),
                  stagger(const SectionHeader('Your budgets')),
                  for (final e in entries)
                    stagger(Padding(
                      padding: const EdgeInsets.only(bottom: 10),
                      child: _budgetTile(context, d, e.key, e.value),
                    )),
                ],
                if (unbudgeted.isNotEmpty) ...[
                  stagger(const SectionHeader('Spending without a budget')),
                  stagger(SoftCard(
                    padding:
                        const EdgeInsets.symmetric(vertical: 6, horizontal: 8),
                    child: Column(children: [
                      for (final e in unbudgeted)
                        ListTile(
                          dense: true,
                          contentPadding:
                              const EdgeInsets.symmetric(horizontal: 4),
                          leading: IconBadge(
                              icon: categoryIcon(e.key),
                              color: categoryColor(e.key),
                              size: 36),
                          title: Text(e.key),
                          subtitle: Text(ksh(e.value)),
                          trailing: TextButton(
                              onPressed: () => _editFor(d, e.key),
                              child: const Text('Set limit')),
                          onTap: () => _editFor(d, e.key),
                        ),
                    ]),
                  )),
                ],
                SizedBox(height: 1, child: ColoredBox(color: cs.surface)),
              ],
            );
          },
        ),
      ),
    );
  }

  /// Opens the editor pre-selecting a category that has no budget yet.
  Future<void> _editFor(_BudgetData d, String category) async {
    final res = await showDialog<(String, double)>(
      context: context,
      builder: (_) => _BudgetDialog(
        options: [category],
        category: category,
        limit: null,
        fixedCategory: true,
        suggestion: d.spent[category],
      ),
    );
    if (res == null) return;
    await widget.db.setBudget(res.$1, res.$2);
    _reload();
  }

  String _monthLabel(DateTime d) {
    const m = [
      'January',
      'February',
      'March',
      'April',
      'May',
      'June',
      'July',
      'August',
      'September',
      'October',
      'November',
      'December'
    ];
    return '${m[d.month - 1]} ${d.year}';
  }

  Widget _overall(
      BuildContext context, double limit, double spent, int daysLeft) {
    final ratio = budgetRatio(spent, limit);
    final left = limit - spent;
    return HeroCard(
      child: Row(children: [
        RingGauge(
          value: ratio,
          color: Colors.white,
          track: Colors.white.withValues(alpha: 0.22),
          size: 104,
          stroke: 11,
          child: Text('${(ratio * 100).round()}%',
              style:
                  const TextStyle(fontSize: 22, fontWeight: FontWeight.w800)),
        ),
        const SizedBox(width: 20),
        Expanded(
          child:
              Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(left >= 0 ? 'Left to spend' : 'Over budget by',
                style: TextStyle(color: Colors.white.withValues(alpha: 0.85))),
            FittedBox(
              fit: BoxFit.scaleDown,
              alignment: Alignment.centerLeft,
              child: AnimatedMoney(
                  value: left.abs(),
                  style: const TextStyle(
                      fontSize: 30, fontWeight: FontWeight.w800)),
            ),
            const SizedBox(height: 4),
            Text('${ksh(spent)} of ${ksh(limit)}',
                style: TextStyle(
                    color: Colors.white.withValues(alpha: 0.85), fontSize: 13)),
            if (daysLeft > 0 && left > 0)
              Text('About ${ksh(left / daysLeft)} per day for $daysLeft days',
                  style: TextStyle(
                      color: Colors.white.withValues(alpha: 0.85),
                      fontSize: 12)),
          ]),
        ),
      ]),
    );
  }

  Widget _budgetTile(
      BuildContext context, _BudgetData d, String cat, double limit) {
    final cs = Theme.of(context).colorScheme;
    final spent = d.spent[cat] ?? 0;
    final ratio = budgetRatio(spent, limit);
    final color = _statusColor(context, ratio);
    final left = limit - spent;
    return SoftCard(
      onTap: () => _edit(d, category: cat),
      child: Column(children: [
        Row(children: [
          IconBadge(
              icon: categoryIcon(cat), color: categoryColor(cat), size: 42),
          const SizedBox(width: 12),
          Expanded(
            child:
                Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(cat,
                  style: const TextStyle(
                      fontWeight: FontWeight.w700, fontSize: 15)),
              Text('${ksh(spent)} of ${ksh(limit)}',
                  style: TextStyle(color: cs.onSurfaceVariant, fontSize: 12.5)),
            ]),
          ),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
            decoration: BoxDecoration(
                color: color.withValues(alpha: 0.15),
                borderRadius: BorderRadius.circular(20)),
            child: Text(ratio >= 1 ? 'Over' : '${(ratio * 100).round()}%',
                style: TextStyle(
                    color: color, fontWeight: FontWeight.w800, fontSize: 12)),
          ),
          PopupMenuButton<String>(
            onSelected: (v) =>
                v == 'edit' ? _edit(d, category: cat) : _remove(cat),
            itemBuilder: (_) => const [
              PopupMenuItem(value: 'edit', child: Text('Edit limit')),
              PopupMenuItem(value: 'del', child: Text('Remove')),
            ],
          ),
        ]),
        const SizedBox(height: 10),
        AnimatedBar(value: ratio, color: color, height: 9),
        const SizedBox(height: 6),
        Align(
          alignment: Alignment.centerLeft,
          child: Text(
              left >= 0
                  ? '${ksh(left)} remaining'
                  : '${ksh(-left)} over the limit',
              style: TextStyle(
                  fontSize: 12,
                  color: left >= 0 ? cs.onSurfaceVariant : color,
                  fontWeight: left >= 0 ? FontWeight.w500 : FontWeight.w700)),
        ),
      ]),
    );
  }
}

class _BudgetDialog extends StatefulWidget {
  final List<String> options;
  final String? category;
  final double? limit;
  final bool fixedCategory;
  final double? suggestion;
  const _BudgetDialog({
    required this.options,
    this.category,
    this.limit,
    this.fixedCategory = false,
    this.suggestion,
  });

  @override
  State<_BudgetDialog> createState() => _BudgetDialogState();
}

class _BudgetDialogState extends State<_BudgetDialog> {
  late String? _cat =
      widget.category ?? (widget.options.isEmpty ? null : widget.options.first);
  late final _amount = TextEditingController(
      text: widget.limit != null
          ? widget.limit!.round().toString()
          : widget.suggestion != null
              ? ((widget.suggestion! / 100).ceil() * 100).toString()
              : '');
  String? _error;

  @override
  void dispose() {
    _amount.dispose();
    super.dispose();
  }

  void _save() {
    final v = double.tryParse(_amount.text.replaceAll(',', '').trim());
    if (_cat == null) return;
    if (v == null || v <= 0) {
      setState(() => _error = 'Enter an amount above 0');
      return;
    }
    Navigator.pop(context, (_cat!, v));
  }

  @override
  Widget build(BuildContext context) {
    final editing = widget.category != null && !widget.fixedCategory;
    return AlertDialog(
      title: Text(editing ? 'Edit budget' : 'New budget'),
      content: SingleChildScrollView(
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          if (widget.options.isEmpty)
            const Text('Every category already has a budget.')
          else if (editing || widget.fixedCategory)
            ListTile(
              contentPadding: EdgeInsets.zero,
              leading: IconBadge(
                  icon: categoryIcon(_cat!),
                  color: categoryColor(_cat!),
                  size: 40),
              title: Text(_cat!,
                  style: const TextStyle(fontWeight: FontWeight.w700)),
            )
          else
            DropdownButtonFormField<String>(
              initialValue: _cat,
              isExpanded: true,
              decoration: const InputDecoration(labelText: 'Category'),
              items: [
                for (final c in widget.options)
                  DropdownMenuItem(
                    value: c,
                    child: Row(children: [
                      Icon(categoryIcon(c), size: 18, color: categoryColor(c)),
                      const SizedBox(width: 10),
                      Flexible(child: Text(c, overflow: TextOverflow.ellipsis)),
                    ]),
                  ),
              ],
              onChanged: (v) => setState(() => _cat = v),
            ),
          const SizedBox(height: 16),
          TextField(
            controller: _amount,
            keyboardType: TextInputType.number,
            inputFormatters: [
              FilteringTextInputFormatter.allow(RegExp(r'[0-9.,]'))
            ],
            autofocus: widget.options.length == 1 || editing,
            decoration: InputDecoration(
              labelText: 'Monthly limit',
              prefixText: 'KSh ',
              errorText: _error,
            ),
            onSubmitted: (_) => _save(),
          ),
        ]),
      ),
      actions: [
        TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Cancel')),
        FilledButton(
            onPressed: widget.options.isEmpty ? null : _save,
            child: const Text('Save')),
      ],
    );
  }
}
