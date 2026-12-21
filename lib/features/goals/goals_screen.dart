import 'package:flutter/material.dart';

import '../../core/format.dart';
import '../../core/localization.dart';
import '../../core/widgets.dart';
import '../../data/database.dart';
import 'goal_math.dart';

/// Savings goals: a target, how much is saved, and an optional deadline with
/// the monthly amount needed to reach it.
class GoalsScreen extends StatefulWidget {
  final AppDb db;
  const GoalsScreen({super.key, required this.db});

  @override
  State<GoalsScreen> createState() => _GoalsScreenState();
}

class _GoalsScreenState extends State<GoalsScreen> {
  late Future<List<SavingsGoal>> _future = widget.db.goals();

  void _reload() {
    final f = widget.db.goals();
    setState(() {
      _future = f;
    });
  }

  double? _num(String v) => double.tryParse(v.trim().replaceAll(',', ''));

  Future<void> _edit([SavingsGoal? goal]) async {
    final s = AppStrings.of(context);
    final name = TextEditingController(text: goal?.name ?? '');
    final target = TextEditingController(
        text: goal == null ? '' : goal.targetAmount.toStringAsFixed(0));
    DateTime? deadline = goal?.deadline;
    String? error;
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setLocal) => AlertDialog(
          title: Text(s.t(goal == null ? 'goals.add' : 'goals.edit')),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(
                key: const ValueKey('goal-name'),
                controller: name,
                decoration: InputDecoration(labelText: s.t('goals.name')),
              ),
              const SizedBox(height: 8),
              TextField(
                key: const ValueKey('goal-target'),
                controller: target,
                keyboardType:
                    const TextInputType.numberWithOptions(decimal: true),
                decoration: InputDecoration(labelText: s.t('goals.target')),
              ),
              const SizedBox(height: 8),
              Row(children: [
                Expanded(
                  child: Text(deadline == null
                      ? s.t('goals.noDeadline')
                      : '${deadline!.day}/${deadline!.month}/${deadline!.year}'),
                ),
                TextButton(
                  onPressed: () async {
                    final now = DateTime.now();
                    final d = await showDatePicker(
                      context: ctx,
                      initialDate:
                          deadline ?? now.add(const Duration(days: 90)),
                      firstDate: now,
                      lastDate: DateTime(now.year + 30),
                    );
                    if (d != null) setLocal(() => deadline = d);
                  },
                  child: Text(s.t('goals.setDeadline')),
                ),
                if (deadline != null)
                  IconButton(
                    tooltip: s.t('goals.clearDeadline'),
                    icon: const Icon(Icons.close_rounded),
                    onPressed: () => setLocal(() => deadline = null),
                  ),
              ]),
              if (error != null)
                Padding(
                  padding: const EdgeInsets.only(top: 8),
                  child: Text(error!,
                      style: TextStyle(color: Theme.of(ctx).colorScheme.error)),
                ),
            ],
          ),
          actions: [
            TextButton(
                onPressed: () => Navigator.pop(ctx, false),
                child: Text(s.t('goals.cancel'))),
            FilledButton(
              onPressed: () {
                final t = _num(target.text);
                if (name.text.trim().isEmpty || t == null || t <= 0) {
                  setLocal(() => error = s.t('goals.invalid'));
                  return;
                }
                Navigator.pop(ctx, true);
              },
              child: Text(s.t('goals.save')),
            ),
          ],
        ),
      ),
    );
    if (ok != true) return;
    final t = _num(target.text)!;
    if (goal == null) {
      final added = await widget.db.addGoal(name.text, t, deadline: deadline);
      if (!added && mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(s.t('goals.duplicate'))));
      }
    } else {
      try {
        await widget.db.updateGoal(goal.id,
            name: name.text, target: t, deadline: deadline);
      } catch (_) {
        // The name column is unique: renaming onto another goal fails.
        if (mounted) {
          ScaffoldMessenger.of(context)
              .showSnackBar(SnackBar(content: Text(s.t('goals.duplicate'))));
        }
      }
    }
    if (mounted) _reload();
  }

  Future<void> _contribute(SavingsGoal goal, {required bool add}) async {
    final s = AppStrings.of(context);
    final c = TextEditingController();
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(s.t(add ? 'goals.addMoney' : 'goals.withdrawMoney')),
        content: TextField(
          key: const ValueKey('goal-amount'),
          controller: c,
          autofocus: true,
          keyboardType: const TextInputType.numberWithOptions(decimal: true),
          decoration: InputDecoration(labelText: s.t('goals.amount')),
        ),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: Text(s.t('goals.cancel'))),
          FilledButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: Text(s.t('goals.save'))),
        ],
      ),
    );
    final v = _num(c.text);
    if (ok != true || v == null || v <= 0) return;
    await widget.db.adjustGoalSaved(goal.id, add ? v : -v);
    if (mounted) _reload();
  }

  Future<void> _delete(SavingsGoal goal) async {
    final s = AppStrings.of(context);
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(s.t('goals.deleteTitle')),
        content: Text(s.f('goals.deleteBody', {'name': goal.name})),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: Text(s.t('goals.cancel'))),
          FilledButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: Text(s.t('goals.delete'))),
        ],
      ),
    );
    if (ok != true) return;
    await widget.db.deleteGoal(goal.id);
    if (mounted) _reload();
  }

  @override
  Widget build(BuildContext context) {
    final s = AppStrings.of(context);
    return Scaffold(
      appBar: AppBar(title: Text(s.t('goals.title'))),
      floatingActionButton: FloatingActionButton.extended(
        key: const ValueKey('goal-add'),
        onPressed: () => _edit(),
        icon: const Icon(Icons.add_rounded),
        label: Text(s.t('goals.add')),
      ),
      body: ContentWidth(
        child: FutureBuilder<List<SavingsGoal>>(
          future: _future,
          builder: (context, snap) {
            if (snap.connectionState != ConnectionState.done) {
              return const Center(child: CircularProgressIndicator());
            }
            if (snap.hasError) {
              return ScreenError(
                  message: s.t('goals.loadError'), onRetry: _reload);
            }
            final goals = snap.data!;
            if (goals.isEmpty) {
              return EmptyState(
                icon: Icons.savings_rounded,
                title: s.t('goals.emptyTitle'),
                message: s.t('goals.emptyBody'),
                actionLabel: s.t('goals.add'),
                onAction: () => _edit(),
              );
            }
            return ListView(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 96),
              children: [
                for (final g in goals)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 12),
                    child: _card(context, s, g),
                  ),
              ],
            );
          },
        ),
      ),
    );
  }

  Widget _card(BuildContext context, AppStrings s, SavingsGoal g) {
    final cs = Theme.of(context).colorScheme;
    final p = goalProgress(g.savedAmount, g.targetAmount);
    final done = g.savedAmount >= g.targetAmount;
    final now = DateTime.now();
    final days = goalDaysLeft(g.deadline, now);
    final monthly =
        goalMonthlyNeeded(g.savedAmount, g.targetAmount, g.deadline, now);
    return SoftCard(
      onTap: () => _edit(g),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(children: [
            Expanded(
              child: Text(g.name,
                  style: const TextStyle(
                      fontWeight: FontWeight.w700, fontSize: 16)),
            ),
            IconButton(
              tooltip: s.t('goals.delete'),
              icon: const Icon(Icons.delete_outline_rounded),
              onPressed: () => _delete(g),
            ),
          ]),
          const SizedBox(height: 4),
          ClipRRect(
            borderRadius: BorderRadius.circular(6),
            child: LinearProgressIndicator(value: p, minHeight: 10),
          ),
          const SizedBox(height: 8),
          Text('${ksh(g.savedAmount)} / ${ksh(g.targetAmount)} '
              '(${(p * 100).round()}%)'),
          if (done)
            Text(s.t('goals.reached'),
                style:
                    TextStyle(color: cs.primary, fontWeight: FontWeight.w600))
          else ...[
            if (days != null)
              Text(
                days >= 0
                    ? s.f('goals.daysLeft', {'n': '$days'})
                    : s.f('goals.pastDeadline', {'n': '${-days}'}),
                style: TextStyle(
                    color: days >= 0 ? cs.onSurfaceVariant : cs.error,
                    fontSize: 13),
              ),
            if (monthly != null)
              Text(s.f('goals.perMonth', {'amount': ksh(monthly)}),
                  style: TextStyle(color: cs.onSurfaceVariant, fontSize: 13)),
          ],
          const SizedBox(height: 8),
          Row(children: [
            FilledButton.tonalIcon(
              key: ValueKey('goal-plus-${g.id}'),
              onPressed: () => _contribute(g, add: true),
              icon: const Icon(Icons.add_rounded),
              label: Text(s.t('goals.addMoney')),
            ),
            const SizedBox(width: 8),
            TextButton(
              onPressed:
                  g.savedAmount > 0 ? () => _contribute(g, add: false) : null,
              child: Text(s.t('goals.withdrawMoney')),
            ),
          ]),
        ],
      ),
    );
  }
}
