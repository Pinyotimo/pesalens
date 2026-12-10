import 'dart:async';

import 'package:flutter/material.dart';
import '../../core/localization.dart';

import '../../core/widgets.dart';
import '../../data/database.dart';
import '../transactions/transaction_details_screen.dart';
import '../transactions/tx_tile.dart';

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
    final needle = query.trim().toLowerCase();
    if (needle.isEmpty) return rows;
    return rows
        .where((r) =>
            (r.counterparty ?? '').toLowerCase().contains(needle) ||
            r.category.toLowerCase().contains(needle) ||
            (r.account ?? '').toLowerCase().contains(needle) ||
            (r.note ?? '').toLowerCase().contains(needle) ||
            r.raw.toLowerCase().contains(needle))
        .toList();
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
    if (mounted) setState(() => _future = _load(_controller.text));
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
                      onRetry: () =>
                          setState(() => _future = _load(_controller.text)),
                    );
                  }
                  final rows = snap.data!;
                  if (query.isEmpty) {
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
                          s.f('search.noResults', {'query': query}),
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
