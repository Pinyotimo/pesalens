import 'dart:async';

import 'package:flutter/material.dart';
import '../../core/localization.dart';

import '../../core/format.dart';
import '../../core/widgets.dart';
import '../../data/database.dart';
import '../transactions/transaction_details_screen.dart';
import '../transactions/tx_tile.dart';
import 'search_filters.dart';

/// Key for the search field, used by tests and deep-link callers.
const searchFieldKey = ValueKey('search-field');

/// Global search over every stored transaction.
///
/// Matching covers payee, category, account, note and the raw SMS/bank text,
/// so a partial payer name or a category word finds the entry. Tapping a result
/// opens the same detail screen the transactions tab uses.
class SearchScreen extends StatefulWidget {
  final AppDb db;
  final String? query;

  const SearchScreen({super.key, required this.db, this.query});

  @override
  State<SearchScreen> createState() => _SearchScreenState();
}

class _SearchScreenState extends State<SearchScreen> {
  late final TextEditingController _controller;
  late Future<List<TxRow>> _future;
  Timer? _debounce;
  SearchFilters _filters = const SearchFilters();

  @override
  void initState() {
    super.initState();
    _controller = TextEditingController(text: widget.query ?? '');
    _future = _load(_controller.text);
  }

  @override
  void dispose() {
    _debounce?.cancel();
    _controller.dispose();
    super.dispose();
  }

  Future<List<TxRow>> _load(String query) async {
    final rows = await widget.db.all();
    return applySearch(rows, query, _filters);
  }

  void _reload() {
    final future = _load(_controller.text);
    setState(() {
      _future = future;
    });
  }

  Future<void> _pickAmount() async {
    final s = AppStrings.of(context);
    final min = TextEditingController(
        text: _filters.minAmount == null
            ? ''
            : _filters.minAmount!.toStringAsFixed(0));
    final max = TextEditingController(
        text: _filters.maxAmount == null
            ? ''
            : _filters.maxAmount!.toStringAsFixed(0));
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(s.t('search.amount')),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              key: const ValueKey('search-min'),
              controller: min,
              keyboardType:
                  const TextInputType.numberWithOptions(decimal: true),
              decoration: InputDecoration(labelText: s.t('search.min')),
            ),
            const SizedBox(height: 8),
            TextField(
              key: const ValueKey('search-max'),
              controller: max,
              keyboardType:
                  const TextInputType.numberWithOptions(decimal: true),
              decoration: InputDecoration(labelText: s.t('search.max')),
            ),
          ],
        ),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: Text(s.t('search.cancel'))),
          FilledButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: Text(s.t('search.apply'))),
        ],
      ),
    );
    if (ok != true) return;
    double? parse(String v) => double.tryParse(v.trim().replaceAll(',', ''));
    var lo = parse(min.text), hi = parse(max.text);
    if (lo != null && hi != null && lo > hi) {
      final t = lo;
      lo = hi;
      hi = t;
    }
    _filters = _filters.copyWith(minAmount: lo, maxAmount: hi);
    _reload();
  }

  Future<void> _pickDates() async {
    final now = DateTime.now();
    final range = await showDateRangePicker(
      context: context,
      firstDate: DateTime(2015),
      lastDate: DateTime(now.year + 1, 12, 31),
      initialDateRange: _filters.from != null && _filters.to != null
          ? DateTimeRange(start: _filters.from!, end: _filters.to!)
          : null,
    );
    if (range == null) return;
    _filters = _filters.copyWith(from: range.start, to: range.end);
    _reload();
  }

  Future<void> _pickCategory() async {
    final s = AppStrings.of(context);
    final cats = await widget.db.allCategories();
    if (!mounted) return;
    final picked = await showDialog<String>(
      context: context,
      builder: (ctx) => SimpleDialog(
        title: Text(s.t('search.category')),
        children: [
          for (final c in cats)
            SimpleDialogOption(
              onPressed: () => Navigator.pop(ctx, c),
              child: Text(c),
            ),
        ],
      ),
    );
    if (picked == null) return;
    _filters = _filters.copyWith(category: picked);
    _reload();
  }

  String _amountLabel(AppStrings s) {
    final lo = _filters.minAmount, hi = _filters.maxAmount;
    if (lo != null && hi != null) return '${ksh(lo)} – ${ksh(hi)}';
    if (lo != null) return '≥ ${ksh(lo)}';
    if (hi != null) return '≤ ${ksh(hi)}';
    return s.t('search.amount');
  }

  String _datesLabel(AppStrings s) {
    String d(DateTime v) => '${v.day}/${v.month}/${v.year}';
    if (_filters.from != null && _filters.to != null) {
      return '${d(_filters.from!)} – ${d(_filters.to!)}';
    }
    return s.t('search.dates');
  }

  Widget _filterBar(AppStrings s) {
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
      child: Row(
        children: [
          InputChip(
            key: const ValueKey('filter-amount'),
            label: Text(_amountLabel(s)),
            selected: _filters.hasAmount,
            onPressed: _pickAmount,
            onDeleted: _filters.hasAmount
                ? () {
                    _filters =
                        _filters.copyWith(minAmount: null, maxAmount: null);
                    _reload();
                  }
                : null,
          ),
          const SizedBox(width: 8),
          InputChip(
            key: const ValueKey('filter-dates'),
            label: Text(_datesLabel(s)),
            selected: _filters.hasDates,
            onPressed: _pickDates,
            onDeleted: _filters.hasDates
                ? () {
                    _filters = _filters.copyWith(from: null, to: null);
                    _reload();
                  }
                : null,
          ),
          const SizedBox(width: 8),
          InputChip(
            key: const ValueKey('filter-category'),
            label: Text(_filters.category ?? s.t('search.category')),
            selected: _filters.hasCategory,
            onPressed: _pickCategory,
            onDeleted: _filters.hasCategory
                ? () {
                    _filters = _filters.copyWith(category: null);
                    _reload();
                  }
                : null,
          ),
        ],
      ),
    );
  }

  void _search(String value) {
    // Debounce so typing doesn't setState (and hit the database) on every
    // keystroke/frame.
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 200), () {
      if (!mounted) return;
      final future = _load(value);
      setState(() {
        _future = future;
      });
    });
  }

  Future<void> _open(TxRow row) async {
    await Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) =>
            TransactionDetailsScreen(db: widget.db, transaction: row),
      ),
    );
    if (mounted) _reload();
  }

  @override
  Widget build(BuildContext context) {
    final s = AppStrings.of(context);
    final cs = Theme.of(context).colorScheme;
    final query = _controller.text.trim();
    return Scaffold(
      appBar: AppBar(title: Text(s.t('search.title'))),
      body: ContentWidth(
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 4, 16, 12),
              child: TextField(
                key: searchFieldKey,
                controller: _controller,
                decoration: InputDecoration(
                  hintText: s.t('search.hint'),
                  prefixIcon: const Icon(Icons.search_rounded),
                  isDense: true,
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(28),
                    borderSide: BorderSide.none,
                  ),
                  focusedBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(28),
                    borderSide: BorderSide(color: cs.primary, width: 1.5),
                  ),
                ),
                onChanged: _search,
              ),
            ),
            _filterBar(s),
            Expanded(
              child: FutureBuilder<List<TxRow>>(
                future: _future,
                builder: (context, snap) {
                  if (snap.connectionState != ConnectionState.done) {
                    return const Center(child: CircularProgressIndicator());
                  }
                  if (snap.hasError) {
                    return ScreenError(
                      message: s.t('search.loadError'),
                      onRetry: () => _reload,
                    );
                  }
                  final rows = snap.data!;
                  if (query.isEmpty && !_filters.isActive) {
                    return Center(
                      child: Padding(
                        padding: const EdgeInsets.all(24),
                        child: Text(
                          s.t('search.empty'),
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            color: cs.onSurfaceVariant,
                            fontSize: 13,
                          ),
                        ),
                      ),
                    );
                  }
                  if (rows.isEmpty) {
                    return Center(
                      child: Padding(
                        padding: const EdgeInsets.all(24),
                        child: Text(
                          query.isEmpty
                              ? s.t('search.noMatches')
                              : s.f('search.noResults', {'query': query}),
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            color: cs.onSurfaceVariant,
                            fontSize: 13,
                          ),
                        ),
                      ),
                    );
                  }
                  return ListView.separated(
                    padding: const EdgeInsets.only(bottom: 24),
                    itemCount: rows.length,
                    separatorBuilder: (_, __) =>
                        const Divider(indent: 16, height: 1),
                    itemBuilder: (context, index) {
                      final row = rows[index];
                      return TxTile(
                        row: row,
                        showDate: true,
                        onTap: () => _open(row),
                      );
                    },
                  );
                },
              ),
            ),
          ],
        ),
      ),
    );
  }
}
