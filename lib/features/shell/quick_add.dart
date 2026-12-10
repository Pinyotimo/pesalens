import 'package:flutter/material.dart';

import '../../core/format.dart';
import '../../core/localization.dart';
import '../../core/models/mpesa_transaction.dart';
import '../../data/database.dart';

/// Key for the quick-add form, so tests (and future callers) can target the
/// fields without hunting through the mounted tree.
const quickAddFormKey = ValueKey('quick-add-form');

/// Shows the global quick-add sheet: amount, note, income/expense and a
/// category. Saves through [AppDb.addTransaction] with source `manual`.
Future<void> showQuickAdd(BuildContext context, AppDb db) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    constraints: const BoxConstraints(maxWidth: 560),
    builder: (_) => _QuickAddSheet(db: db),
  );
}

class _QuickAddSheet extends StatefulWidget {
  final AppDb db;

  const _QuickAddSheet({required this.db});

  @override
  State<_QuickAddSheet> createState() => _QuickAddSheetState();
}

class _QuickAddSheetState extends State<_QuickAddSheet> {
  final _amount = TextEditingController();
  final _note = TextEditingController();
  final List<String> _categories = <String>[];
  String? _category;
  bool _isIncome = false;
  bool _saving = false;
  int _sequence = 0;

  @override
  void initState() {
    super.initState();
    _loadCategories();
  }

  @override
  void dispose() {
    _amount.dispose();
    _note.dispose();
    super.dispose();
  }

  String _defaultCategory() {
    final want = _isIncome ? 'Income' : 'Other';
    if (_categories.contains(want)) return want;
    return _categories.isEmpty ? 'Uncategorized' : _categories.first;
  }

  Future<void> _loadCategories() async {
    final categories = await widget.db.allCategories();
    if (!mounted) return;
    setState(() {
      _categories
        ..clear()
        ..addAll(categories);
      _category = _defaultCategory();
    });
  }

  void _setIncome(bool value) {
    setState(() {
      final previous = _category;
      _isIncome = value;
      if (previous == null ||
          previous == (value ? 'Other' : 'Income') ||
          !_categories.contains(previous)) {
        _category = _defaultCategory();
      }
    });
  }

  Future<void> _save() async {
    if (_saving) return;
    final s = AppStrings.of(context);
    final amount = double.tryParse(_amount.text.replaceAll(',', '').trim());
    if (amount == null || amount <= 0) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(s.t('quickadd.amountError'))),
      );
      return;
    }

    final category = _category ?? _defaultCategory();
    final note = _note.text.trim();
    final now = DateTime.now();
    final tx = MpesaTransaction(
      code: 'Q${now.microsecondsSinceEpoch}-${_sequence++}',
      type: _isIncome ? TxType.received : TxType.paybill,
      amount: amount,
      counterparty: note.isEmpty ? 'Quick add' : note,
      timestamp: now,
      raw: note.isEmpty ? 'Quick add' : note,
    );

    setState(() => _saving = true);
    final inserted =
        await widget.db.addTransaction(tx, category, now, source: 'manual');
    if (!mounted) return;
    final messenger = ScaffoldMessenger.of(context);
    setState(() => _saving = false);
    if (!inserted) {
      messenger.showSnackBar(
        SnackBar(content: Text(s.t('quickadd.duplicate'))),
      );
      return;
    }
    Navigator.of(context).pop();
    messenger.showSnackBar(
      SnackBar(
        content: Text(
          s.f('quickadd.added', {'amount': ksh(amount), 'category': category}),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final s = AppStrings.of(context);
    return SafeArea(
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(20, 8, 20, 20),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 520),
          child: Form(
            key: quickAddFormKey,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        s.t('quickadd.title'),
                        style: Theme.of(context).textTheme.titleLarge,
                      ),
                    ),
                    IconButton(
                      tooltip: s.t('quickadd.close'),
                      icon: const Icon(Icons.close_rounded),
                      onPressed: () => Navigator.of(context).pop(),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                SegmentedButton<bool>(
                  segments: [
                    ButtonSegment(
                      value: false,
                      icon: const Icon(Icons.south_west_rounded),
                      label: Text(s.t('quickadd.expense')),
                    ),
                    ButtonSegment(
                      value: true,
                      icon: const Icon(Icons.north_east_rounded),
                      label: Text(s.t('quickadd.income')),
                    ),
                  ],
                  selected: {_isIncome},
                  onSelectionChanged: _saving
                      ? null
                      : (selection) => _setIncome(selection.first),
                ),
                const SizedBox(height: 16),
                TextFormField(
                  controller: _amount,
                  keyboardType:
                      const TextInputType.numberWithOptions(decimal: true),
                  decoration: InputDecoration(
                    labelText: s.t('quickadd.amount'),
                    prefixText: 'KSh ',
                    hintText: '0',
                    border: OutlineInputBorder(),
                  ),
                  textInputAction: TextInputAction.next,
                ),
                const SizedBox(height: 12),
                TextFormField(
                  controller: _note,
                  decoration: InputDecoration(
                    labelText: s.t('quickadd.note'),
                    hintText: s.t('quickadd.noteHint'),
                    border: OutlineInputBorder(),
                  ),
                  textInputAction: TextInputAction.done,
                  onFieldSubmitted: (_) => _save(),
                ),
                const SizedBox(height: 12),
                DropdownButtonFormField<String>(
                  value: _category,
                  decoration: InputDecoration(
                    labelText: s.t('quickadd.category'),
                    border: OutlineInputBorder(),
                  ),
                  items: [
                    for (final category in _categories)
                      DropdownMenuItem(
                        value: category,
                        child: Text(category),
                      ),
                  ],
                  onChanged: _saving
                      ? null
                      : (value) => setState(() => _category = value),
                ),
                const SizedBox(height: 20),
                FilledButton.icon(
                  onPressed: _saving ? null : _save,
                  icon: _saving
                      ? const SizedBox(
                          width: 16,
                          height: 16,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : const Icon(Icons.add_rounded),
                  label: Text(_saving
                      ? s.t('quickadd.adding')
                      : s.t('quickadd.addTransaction')),
                ),
                const SizedBox(height: 8),
                Text(
                  s.t('quickadd.privacy'),
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontSize: 11.5,
                    color: cs.onSurfaceVariant,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
