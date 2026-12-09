import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import '../../core/categories.dart';
import '../../core/widgets.dart';
import '../../data/database.dart';
import '../categories/category_ui.dart';
import '../categorize/llm_categorizer.dart';
import '../import/import_ui.dart';
import 'transaction_details_screen.dart';
import 'tag_picker.dart';
import 'tag_store.dart';
import 'tx_tile.dart';

class TransactionsScreen extends StatefulWidget {
  final AppDb db;
  const TransactionsScreen({super.key, required this.db});

  @override
  State<TransactionsScreen> createState() => _TransactionsScreenState();
}

/// One load of the Activity list: the rows to show, their tags and the tag
/// counts used by the filter chips.
class _TxView {
  const _TxView({
    required this.rows,
    required this.tagsByCode,
    required this.tags,
    required this.total,
  });

  final List<TxRow> rows;
  final Map<String, List<TagChip>> tagsByCode;
  final List<TagItem> tags;
  final int total;
}

class _TransactionsScreenState extends State<TransactionsScreen> {
  String _query = '';
  String? _cat; // active category filter
  int? _tagId; // active tag filter (null = every tag)
  bool _selecting = false;
  final Set<String> _selected = {};
  late Future<_TxView> _future;

  @override
  void initState() {
    super.initState();
    _future = _loadView();
  }

  Future<_TxView> _loadView() async {
    final rows = _tagId == null
        ? await widget.db.all()
        : await widget.db.transactionsWithTag(_tagId!);
    final total = _tagId == null
        ? rows.length
        : await widget.db.all().then((all) => all.length);
    final tagsByCode =
        await widget.db.tagsByCode(rows.map((r) => r.code).toList());
    final tags = await widget.db.tagsWithCounts();
    return _TxView(
      rows: rows,
      tagsByCode: tagsByCode,
      tags: tags,
      total: total,
    );
  }

  void _refresh() {
    setState(() {
      _future = _loadView();
    });
  }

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
      _future = _loadView();
    });
    messenger.showSnackBar(SnackBar(
      content: Text(skipped == 0
          ? '$updated updated'
          : '$updated updated · $skipped kept (locked to a category)'),
    ));
  }

  Future<void> _bulkTag() async {
    if (_selected.isEmpty) return;
    final changed = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      constraints: const BoxConstraints(maxWidth: 560),
      builder: (ctx) => TagPickerSheet(
        db: widget.db,
        codes: _selected.toList(),
        title: 'Tag ${_selected.length} transactions',
      ),
    );
    if (!mounted) return;
    _refresh();
    if (changed == true) {
      ScaffoldMessenger.of(context)
          .showSnackBar(const SnackBar(content: Text('Tags updated')));
    }
  }

  Widget _selectionBar(List<TxRow> rows) {
    final cs = Theme.of(context).colorScheme;
    final locked = rows.where((r) => r.categoryLocked).length;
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
          TextButton(
            onPressed: _selected.isEmpty ? null : _bulkTag,
            child: const Text('Tag'),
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

  Widget _emptyState(_TxView view) {
    if (view.total == 0) {
      return EmptyState(
        icon: Icons.receipt_long_rounded,
        title: 'No transactions yet',
        message: 'Import your M-Pesa messages to see every payment here.',
        actionLabel: 'Import M-Pesa messages',
        onAction: () async {
          await runImport(context, widget.db);
          _refresh();
        },
      );
    }
    return EmptyState(
      icon: _tagId != null ? Icons.label_rounded : Icons.search_off_rounded,
      title: _tagId != null ? 'Nothing with that tag' : 'Nothing found',
      message: _tagId != null
          ? 'Try another tag, or clear the filter to see every transaction.'
          : 'Try a different search, category or tag.',
      actionLabel: 'Clear filters',
      onAction: () => setState(() {
        _query = '';
        _cat = null;
        _tagId = null;
        _future = _loadView();
      }),
    );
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
        child: FutureBuilder<_TxView>(
          future: _future,
          builder: (context, snap) {
            if (snap.connectionState != ConnectionState.done) {
              return const Center(child: CircularProgressIndicator());
            }
            if (snap.hasError) return Center(child: Text('${snap.error}'));
            final view = snap.data!;

            // Category chips ordered by how many transactions they hold.
            final counts = <String, int>{};
            for (final r in view.rows) {
              counts[r.category] = (counts[r.category] ?? 0) + 1;
            }
            final chips = counts.keys.toList()
              ..sort((a, b) => counts[b]!.compareTo(counts[a]!));
            if (_cat != null && !counts.containsKey(_cat)) _cat = null;

            final rows = view.rows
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
                        selected: _cat == null && _tagId == null,
                        onSelected: (_) => setState(() {
                          _cat = null;
                          _tagId = null;
                          _future = _loadView();
                        }),
                      ),
                    ),
                    for (final t in view.tags)
                      Padding(
                        padding: const EdgeInsets.only(right: 8),
                        child: ChoiceChip(
                          avatar: const Icon(Icons.label_rounded, size: 16),
                          label: Text('#${t.name} · ${t.count}'),
                          selected: _tagId == t.id,
                          onSelected: (s) => setState(() {
                            _tagId = s ? t.id : null;
                            _future = _loadView();
                          }),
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
              if (_selecting) _selectionBar(view.rows),
              Expanded(
                child: rows.isEmpty
                    ? _emptyState(view)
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
                          final tags =
                              view.tagsByCode[r.code] ?? const <TagChip>[];
                          if (_selecting) {
                            return TxTile(
                              row: r,
                              tags: tags,
                              selected: _selected.contains(r.code),
                              onToggle: () => setState(() {
                                if (!_selected.remove(r.code)) {
                                  _selected.add(r.code);
                                }
                              }),
                              onTap: null,
                            );
                          }
                          return TxTile(
                              row: r, tags: tags, onTap: () => _open(r));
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
