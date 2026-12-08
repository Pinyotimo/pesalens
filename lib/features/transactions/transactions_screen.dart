import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import '../../core/categories.dart';
import '../../core/widgets.dart';
import '../../data/database.dart';
import '../categories/category_ui.dart';
import '../categorize/llm_categorizer.dart';
import '../import/import_ui.dart';
import 'transaction_details_screen.dart';
import 'tx_tile.dart';

class TransactionsScreen extends StatefulWidget {
  final AppDb db;
  const TransactionsScreen({super.key, required this.db});

  @override
  State<TransactionsScreen> createState() => _TransactionsScreenState();
}

class _TransactionsScreenState extends State<TransactionsScreen> {
  String _query = '';
  String? _cat; // active category filter
  bool _selecting = false;
  final Set<String> _selected = {};
  late Future<List<TxRow>> _future;

  @override
  void initState() {
    super.initState();
    _future = widget.db.all();
  }

  void _refresh() => setState(() {
        _future = widget.db.all();
      });

  Future<void> _aiCategorize() async {
    final m = ScaffoldMessenger.of(context);
    try {
      final n = await LlmCategorizer(widget.db).run();
      m.showSnackBar(SnackBar(content: Text('AI categorized $n payees')));
      _refresh();
    } catch (e) {
      m.showSnackBar(SnackBar(content: Text('AI failed: $e')));
    }
  }

  Future<void> _open(TxRow r) async {
    await Navigator.push<bool>(
      context,
      MaterialPageRoute(
          builder: (_) =>
              TransactionDetailsScreen(db: widget.db, transaction: r)),
    );
    if (mounted) _refresh();
  }

  void _clearSelection() => setState(() {
        _selected.clear();
        _selecting = false;
      });

  Future<void> _bulkCategorize() async {
    if (_selected.isEmpty) return;
    final messenger = ScaffoldMessenger.of(context);
    final choice = await pickCategory(
      context,
      widget.db,
      title: 'Categorize ${_selected.length}',
      current: null,
      canApplyToPayee: false,
    );
    if (choice == null || !mounted) return;
    final (updated, skipped) =
        await widget.db.setCategoriesBulk(_selected.toList(), choice.category);
    if (!mounted) return;
    setState(() {
      _selected.clear();
      _selecting = false;
      _future = widget.db.all();
    });
    messenger.showSnackBar(SnackBar(
      content: Text(skipped == 0
          ? '$updated updated'
          : '$updated updated · $skipped kept (locked to a category)'),
    ));
  }

  Widget _selectionBar(List<TxRow> all) {
    final cs = Theme.of(context).colorScheme;
    final locked = all.where((r) => r.categoryLocked).length;
    return SafeArea(
      top: false,
      child: Container(
        margin: const EdgeInsets.only(bottom: 8),
        padding: const EdgeInsets.fromLTRB(12, 4, 4, 4),
        decoration: BoxDecoration(
          color: cs.surfaceContainerHighest,
          borderRadius: BorderRadius.circular(16),
        ),
        child: Row(children: [
          Text('${_selected.length} selected',
              style: const TextStyle(fontWeight: FontWeight.w700)),
          if (locked > 0) ...[
            const SizedBox(width: 6),
            Text('· $locked locked',
                style: TextStyle(fontSize: 12, color: cs.onSurfaceVariant)),
          ],
          const Spacer(),
          TextButton(
            onPressed: _selected.isEmpty ? null : _bulkCategorize,
            child: const Text('Categorize'),
          ),
          IconButton(
            tooltip: 'Clear selection',
            icon: const Icon(Icons.close_rounded),
            onPressed: _clearSelection,
          ),
        ]),
      ),
    );
  }

  String _dayLabel(DateTime d) {
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final day = DateTime(d.year, d.month, d.day);
    final diff = today.difference(day).inDays;
    if (diff == 0) return 'Today';
    if (diff == 1) return 'Yesterday';
    return DateFormat(d.year == now.year ? 'EEEE, d MMM' : 'd MMM y').format(d);
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Scaffold(
      appBar: AppBar(
        title:
            Text(_selecting ? '${_selected.length} selected' : 'Transactions'),
        actions: _selecting
            ? [
                IconButton(
                  icon: const Icon(Icons.close_rounded),
                  tooltip: 'Cancel selection',
                  onPressed: _clearSelection,
                ),
              ]
            : [
                IconButton(
                    icon: const Icon(Icons.auto_awesome_rounded),
                    tooltip: 'AI categorize unknowns',
                    onPressed: _aiCategorize),
                IconButton(
                  icon: const Icon(Icons.checklist_rounded),
                  tooltip: 'Select multiple',
                  onPressed: () => setState(() {
                    _selected.clear();
                    _selecting = true;
                  }),
                ),
                PopupMenuButton<String>(
                  onSelected: (v) async {
                    if (v == 'cats') {
                      await Navigator.push(
                          context,
                          MaterialPageRoute(
                              builder: (_) => CategoriesScreen(db: widget.db)));
                      _refresh();
                    } else if (v == 'import') {
                      await runImport(context, widget.db);
                      _refresh();
                    }
                  },
                  itemBuilder: (_) => const [
                    PopupMenuItem(
                        value: 'cats', child: Text('Manage categories')),
                    PopupMenuItem(
                        value: 'import', child: Text('Import M-Pesa messages')),
                  ],
                ),
              ],
        bottom: PreferredSize(
          preferredSize: const Size.fromHeight(64),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 10),
            child: TextField(
              decoration: InputDecoration(
                hintText: 'Search payee or category',
                prefixIcon: const Icon(Icons.search_rounded),
                isDense: true,
                border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(28),
                    borderSide: BorderSide.none),
                focusedBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(28),
                    borderSide: BorderSide(color: cs.primary, width: 1.5)),
              ),
              onChanged: (v) => setState(() => _query = v.toLowerCase()),
            ),
          ),
        ),
      ),
      body: ContentWidth(
        child: FutureBuilder<List<TxRow>>(
          future: _future,
          builder: (context, snap) {
            if (snap.connectionState != ConnectionState.done) {
              return const Center(child: CircularProgressIndicator());
            }
            if (snap.hasError) return Center(child: Text('${snap.error}'));
            final all = snap.data!;
            if (all.isEmpty) {
              return EmptyState(
                icon: Icons.receipt_long_rounded,
                title: 'No transactions yet',
                message:
                    'Import your M-Pesa messages to see every payment here.',
                actionLabel: 'Import M-Pesa messages',
                onAction: () async {
                  await runImport(context, widget.db);
                  _refresh();
                },
              );
            }

            // Category chips ordered by how many transactions they hold.
            final counts = <String, int>{};
            for (final r in all) {
              counts[r.category] = (counts[r.category] ?? 0) + 1;
            }
            final chips = counts.keys.toList()
              ..sort((a, b) => counts[b]!.compareTo(counts[a]!));
            if (_cat != null && !counts.containsKey(_cat)) _cat = null;

            final rows = all
                .where((r) =>
                    (_cat == null || r.category == _cat) &&
                    (_query.isEmpty ||
                        (r.counterparty ?? '').toLowerCase().contains(_query) ||
                        r.category.toLowerCase().contains(_query)))
                .toList();

            // Flatten into day headers + rows.
            final items = <Object>[];
            String? last;
            for (final r in rows) {
              final label = _dayLabel(r.timestamp);
              if (label != last) {
                items.add(label);
                last = label;
              }
              items.add(r);
            }

            return Column(children: [
              SizedBox(
                height: 48,
                child: ListView(
                  scrollDirection: Axis.horizontal,
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                  children: [
                    Padding(
                      padding: const EdgeInsets.only(right: 8),
                      child: ChoiceChip(
                        label: const Text('All'),
                        selected: _cat == null,
                        onSelected: (_) => setState(() => _cat = null),
                      ),
                    ),
                    for (final c in chips)
                      Padding(
                        padding: const EdgeInsets.only(right: 8),
                        child: ChoiceChip(
                          avatar: Icon(categoryIcon(c),
                              size: 16, color: categoryColor(c)),
                          label: Text('$c · ${counts[c]}'),
                          selected: _cat == c,
                          onSelected: (s) =>
                              setState(() => _cat = s ? c : null),
                        ),
                      ),
                  ],
                ),
              ),
              if (_selecting) _selectionBar(all),
              Expanded(
                child: rows.isEmpty
                    ? const EmptyState(
                        icon: Icons.search_off_rounded,
                        title: 'Nothing found',
                        message: 'Try a different search or category.')
                    : ListView.builder(
                        padding: const EdgeInsets.fromLTRB(12, 4, 12, 24),
                        itemCount: items.length,
                        itemBuilder: (_, i) {
                          final it = items[i];
                          if (it is String) {
                            return Padding(
                              padding: const EdgeInsets.fromLTRB(8, 16, 8, 4),
                              child: Text(it,
                                  style: Theme.of(context)
                                      .textTheme
                                      .labelLarge
                                      ?.copyWith(
                                          color: cs.onSurfaceVariant,
                                          letterSpacing: 0.3)),
                            );
                          }
                          final r = it as TxRow;
                          if (_selecting) {
                            return TxTile(
                              row: r,
                              selected: _selected.contains(r.code),
                              onToggle: () => setState(() {
                                if (!_selected.remove(r.code)) {
                                  _selected.add(r.code);
                                }
                              }),
                              onTap: null,
                            );
                          }
                          return TxTile(row: r, onTap: () => _open(r));
                        },
                      ),
              ),
            ]);
          },
        ),
      ),
    );
  }
}
