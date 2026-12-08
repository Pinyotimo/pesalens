import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import '../../core/categories.dart';
import '../../data/database.dart';
import '../categorize/llm_categorizer.dart';

class TransactionsScreen extends StatefulWidget {
  final AppDb db;
  const TransactionsScreen({super.key, required this.db});

  @override
  State<TransactionsScreen> createState() => _TransactionsScreenState();
}

class _TransactionsScreenState extends State<TransactionsScreen> {
  final _money = NumberFormat('#,##0');
  final _date = DateFormat('d MMM, h:mm a');
  String _query = '';
  late Future<List<TxRow>> _future;

  @override
  void initState() {
    super.initState();
    _future = widget.db.all();
  }

  void _refresh() => setState(() => _future = widget.db.all());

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

  Future<void> _edit(TxRow r) async {
    final picked = await showModalBottomSheet<String>(
      context: context,
      isScrollControlled: true,
      builder: (_) => SafeArea(
        child: ListView(
          shrinkWrap: true,
          children: [
            ListTile(
              title: Text(r.counterparty ?? r.type),
              subtitle: const Text('Change category (applies to all from this payee)'),
            ),
            for (final c in kCategories)
              ListTile(
                title: Text(c),
                trailing: c == r.category ? const Icon(Icons.check) : null,
                onTap: () => Navigator.pop(context, c),
              ),
          ],
        ),
      ),
    );
    if (picked != null) {
      await widget.db.setCategory(r.code, picked);
      _refresh();
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Transactions'),
        actions: [
          IconButton(
              icon: const Icon(Icons.auto_awesome),
              tooltip: 'AI categorize unknowns',
              onPressed: _aiCategorize),
        ],
        bottom: PreferredSize(
          preferredSize: const Size.fromHeight(56),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(12, 0, 12, 8),
            child: TextField(
              decoration: const InputDecoration(
                hintText: 'Search payee or category',
                prefixIcon: Icon(Icons.search),
                filled: true,
                border: OutlineInputBorder(borderSide: BorderSide.none),
                isDense: true,
              ),
              onChanged: (v) => setState(() => _query = v.toLowerCase()),
            ),
          ),
        ),
      ),
      body: FutureBuilder<List<TxRow>>(
        future: _future,
        builder: (context, snap) {
          if (snap.connectionState != ConnectionState.done) {
            return const Center(child: CircularProgressIndicator());
          }
          final rows = snap.data!
              .where((r) =>
                  _query.isEmpty ||
                  (r.counterparty ?? '').toLowerCase().contains(_query) ||
                  r.category.toLowerCase().contains(_query))
              .toList();
          if (rows.isEmpty) return const Center(child: Text('No transactions'));
          return ListView.separated(
            itemCount: rows.length,
            separatorBuilder: (_, __) => const Divider(height: 1),
            itemBuilder: (_, i) {
              final r = rows[i];
              final income = r.type == 'received';
              return ListTile(
                title: Text(r.counterparty ?? r.type),
                subtitle: Text('${r.category} · ${_date.format(r.timestamp)}'),
                trailing: Text(
                  '${income ? '+' : '-'}${_money.format(r.amount)}',
                  style: TextStyle(
                      color: income ? Colors.green : Colors.red,
                      fontWeight: FontWeight.bold),
                ),
                onTap: () => _edit(r),
              );
            },
          );
        },
      ),
    );
  }
}
