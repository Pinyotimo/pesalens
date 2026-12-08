import 'package:flutter/material.dart';
import '../../core/categories.dart';
import '../../core/widgets.dart';
import '../../data/database.dart';

/// Every payee -> category override learned from a correction, so users can
/// inspect and undo it instead of finding an old transaction.
class RulesScreen extends StatefulWidget {
  final AppDb db;
  const RulesScreen({super.key, required this.db});

  @override
  State<RulesScreen> createState() => _RulesScreenState();
}

class _RulesScreenState extends State<RulesScreen> {
  late Future<List<RuleSummary>> _future = _load();

  Future<List<RuleSummary>> _load() => widget.db.ruleList();

  void _reload() => setState(() {
        _future = _load();
      });

  Future<void> _edit(RuleSummary rule) async {
    final cats = await widget.db.allCategories();
    if (!mounted) return;
    final cs = Theme.of(context).colorScheme;
    final picked = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Edit rule'),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('Payee',
                  style: TextStyle(fontSize: 12, color: cs.onSurfaceVariant)),
              Text(rule.pattern,
                  style: const TextStyle(fontWeight: FontWeight.w700)),
              const SizedBox(height: 8),
              const Divider(height: 16),
              for (final c in cats)
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  dense: true,
                  leading: Icon(categoryIcon(c),
                      color:
                          c == rule.category ? categoryColor(c) : cs.outline),
                  title: Text(c),
                  trailing: c == rule.category
                      ? Icon(Icons.check_circle_rounded, color: cs.primary)
                      : null,
                  onTap: () => Navigator.pop(ctx, c),
                ),
            ],
          ),
        ),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
        ],
      ),
    );
    if (picked == null || picked == rule.category) return;
    final moved = await widget.db.updateRule(rule.pattern, picked);
    if (!mounted) return;
    _reload();
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
          content: Text('Rule updated · $moved transaction(s) re-categorised')),
    );
  }

  Future<void> _delete(RuleSummary rule) async {
    final ok = await confirm(
      context,
      title: 'Delete rule?',
      message: '"${rule.pattern}" will no longer be auto-categorised. '
          'Transactions that already use a category keep it.',
      action: 'Delete',
    );
    if (!ok) return;
    await widget.db.deleteRule(rule.pattern);
    _reload();
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Scaffold(
      appBar: AppBar(title: const Text('Saved rules')),
      body: ContentWidth(
        child: FutureBuilder<List<RuleSummary>>(
          future: _future,
          builder: (context, snap) {
            if (snap.connectionState != ConnectionState.done) {
              return const Center(child: CircularProgressIndicator());
            }
            if (snap.hasError) {
              return Center(child: Text('${snap.error}'));
            }
            final rules = snap.data!;
            if (rules.isEmpty) {
              return EmptyState(
                icon: Icons.auto_fix_normal_rounded,
                title: 'No saved rules',
                message:
                    'When you apply a category to a payee, the rule is saved '
                    'here. Edit or delete it from now on instead of hunting '
                    'down an old transaction.',
              );
            }
            return ListView(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
              children: [
                SoftCard(
                  color: cs.surfaceContainerHighest,
                  child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Icon(Icons.info_outline_rounded,
                            size: 20, color: cs.onSurfaceVariant),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Text(
                            'Rules apply when new messages are imported. Deleting one '
                            'does not change transactions already stored.',
                            style: TextStyle(
                                fontSize: 12.5, color: cs.onSurfaceVariant),
                          ),
                        ),
                      ]),
                ),
                const SizedBox(height: 12),
                for (final r in rules)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 8),
                    child: FadeSlideIn(
                      index: rules.indexOf(r),
                      child: SoftCard(
                        onTap: () => _edit(r),
                        child: Row(children: [
                          IconBadge(
                            icon: Icons.contact_page_outlined,
                            color: categoryColor(r.category),
                            size: 42,
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(r.pattern,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: const TextStyle(
                                          fontWeight: FontWeight.w700,
                                          fontSize: 15)),
                                  const SizedBox(height: 2),
                                  Text(
                                      '→ ${r.category} · used in ${r.uses} '
                                      '${r.uses == 1 ? 'transaction' : 'transactions'}',
                                      style: TextStyle(
                                          fontSize: 12.5,
                                          color: cs.onSurfaceVariant)),
                                ]),
                          ),
                          PopupMenuButton<String>(
                            onSelected: (v) =>
                                v == 'edit' ? _edit(r) : _delete(r),
                            itemBuilder: (_) => const [
                              PopupMenuItem(value: 'edit', child: Text('Edit')),
                              PopupMenuItem(
                                  value: 'del', child: Text('Delete')),
                            ],
                          ),
                        ]),
                      ),
                    ),
                  ),
              ],
            );
          },
        ),
      ),
    );
  }
}
