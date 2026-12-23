import 'package:flutter/material.dart';
import '../shell/guidance.dart';
import '../../core/localization.dart';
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
    final s = AppStrings.of(context);
    final m = ScaffoldMessenger.of(context);
    try {
      final n = await LlmCategorizer(widget.db).run();
      m.showSnackBar(
          SnackBar(content: Text(s.f('tx.aiCategorized', {'n': '$n'}))));
      _refresh();
    } catch (e) {
      m.showSnackBar(
          SnackBar(content: Text(s.f('tx.aiFailed', {'error': '$e'}))));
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
    final s = AppStrings.of(context);
    final choice = await pickCategory(
      context,
      widget.db,
      title: s.f('tx.categorizeN', {'n': '${_selected.length}'}),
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
      content: Text(
        skipped == 0
            ? s.f('tx.bulkUpdated', {'n': '$updated'})
            : s.f('tx.bulkPartial', {
                'n': '$updated',
                'skipped': '$skipped',
              }),
      ),
    ));
  }

  Future<void> _bulkTag() async {
    if (_selected.isEmpty) return;
    final s = AppStrings.of(context);
    final changed = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      constraints: const BoxConstraints(maxWidth: 560),
      builder: (ctx) => TagPickerSheet(
        db: widget.db,
        codes: _selected.toList(),
        title: s.f('tx.tagTitle', {'n': '${_selected.length}'}),
      ),
    );
    if (!mounted) return;
    _refresh();
    if (changed == true) {
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(s.t('tx.tagsUpdated'))));
    }
  }

  Widget _selectionBar(List<TxRow> rows) {
    final s = AppStrings.of(context);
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
          Text(s.f('tx.selected', {'n': '${_selected.length}'}),
              style: const TextStyle(fontWeight: FontWeight.w700)),
          if (locked > 0) ...[
            const SizedBox(width: 6),
            Text(s.f('tx.selectedLocked', {'n': '$locked'}),
                style: TextStyle(fontSize: 12, color: cs.onSurfaceVariant)),
          ],
          const Spacer(),
          TextButton(
            onPressed: _selected.isEmpty ? null : _bulkCategorize,
            child: Text(s.t('tx.categorize')),
          ),
          TextButton(
            onPressed: _selected.isEmpty ? null : _bulkTag,
            child: Text(s.t('tx.tag')),
          ),
          IconButton(
            tooltip: s.t('tx.clearSelection'),
            icon: const Icon(Icons.close_rounded),
            onPressed: _clearSelection,
          ),
        ]),
      ),
    );
  }

  String _dayLabel(DateTime d, AppStrings s) {
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final day = DateTime(d.year, d.month, d.day);
    final diff = today.difference(day).inDays;
    if (diff == 0) return s.t('tx.today');
    if (diff == 1) return s.t('tx.yesterday');
    return DateFormat(d.year == now.year ? 'EEEE, d MMM' : 'd MMM y').format(d);
  }

  Widget _emptyState(_TxView view) {
    final s = AppStrings.of(context);
    if (view.total == 0) {
      return EmptyState(
        icon: Icons.receipt_long_rounded,
        title: s.t('tx.emptyTitle'),
        message: s.t('tx.emptyBody'),
        actionLabel: s.t('tx.emptyAction'),
        onAction: () async {
          await runImport(context, widget.db);
          _refresh();
        },
      );
    }
    return EmptyState(
      icon: _tagId != null ? Icons.label_rounded : Icons.search_off_rounded,
      title: _tagId != null ? s.t('tx.nothingWithTag') : s.t('tx.nothingFound'),
      message: _tagId != null
          ? s.t('tx.nothingWithTagBody')
          : s.t('tx.nothingFoundBody'),
      actionLabel: s.t('tx.clearFilters'),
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
    final s = AppStrings.of(context);
    return Scaffold(
      appBar: AppBar(
        title: Text(_selecting
            ? s.f('tx.selected', {'n': '${_selected.length}'})
            : s.t('tx.title')),
        actions: _selecting
            ? [
                IconButton(
                  icon: const Icon(Icons.close_rounded),
                  tooltip: s.t('tx.cancelSelection'),
                  onPressed: _clearSelection,
                ),
              ]
            : [
                IconButton(
                    icon: const Icon(Icons.auto_awesome_rounded),
                    tooltip: s.t('tx.aiCategorize'),
                    onPressed: _aiCategorize),
                IconButton(
                    icon: const Icon(Icons.checklist_rounded),
                    tooltip: s.t('tx.selectMultiple'),
                    onPressed: () => setState(() {
                          _selected.clear();
                          _selecting = true;
                        })),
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
                  itemBuilder: (_) => [
                    PopupMenuItem(
                        value: 'cats', child: Text(s.t('tx.manageCategories'))),
                    PopupMenuItem(
                        value: 'import', child: Text(s.t('tx.importMessages'))),
                  ],
                ),
              ],
      ),
      bottomNavigationBar: PreferredSize(
        preferredSize: const Size.fromHeight(64),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 10),
          child: TextField(
            decoration: InputDecoration(
              hintText: s.t('tx.searchHint'),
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
      body: ContentWidth(
        child: FutureBuilder<_TxView>(
          future: _future,
          builder: (context, snap) {
            if (snap.connectionState != ConnectionState.done) {
              return const Center(child: CircularProgressIndicator());
            }
            if (snap.hasError) {
              return ScreenError(
                message: s.t('tx.loadError'),
                onRetry: _refresh,
              );
            }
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
              final label = _dayLabel(r.timestamp, s);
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
                        label: Text(s.t('tx.all')),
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
                          label: Text(s.f('tx.tagCount', {
                            'name': '#${t.name}',
                            'n': '${t.count}',
                          })),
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
                          label: Text(s.f('tx.categoryCount', {
                            'name': c,
                            'n': '${counts[c]}',
                          })),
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
                        itemCount: items.length + (_selecting ? 0 : 1),
                        itemBuilder: (_, idx) {
                          // The tip scrolls with the list so it can never push
                          // the list off small screens at large text sizes.
                          if (!_selecting && idx == 0) {
                            return const ContextTip(
                                id: 'transactions_select',
                                messageKey: 'tip.transactions');
                          }
                          final i = _selecting ? idx : idx - 1;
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
