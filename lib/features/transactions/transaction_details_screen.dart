import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:intl/intl.dart';
import '../../core/bucket.dart';
import '../../core/categories.dart';
import '../../core/format.dart';
import '../../core/theme.dart';
import '../../core/widgets.dart';
import '../../data/database.dart';
import '../categories/category_ui.dart';
import 'tag_picker.dart';
import 'tag_store.dart';

/// Everything about one transaction, with category and bucket editing.
/// Pops with `true` when the transaction was changed or deleted.
class TransactionDetailsScreen extends StatefulWidget {
  final AppDb db;
  final TxRow transaction;
  const TransactionDetailsScreen(
      {super.key, required this.db, required this.transaction});

  @override
  State<TransactionDetailsScreen> createState() =>
      _TransactionDetailsScreenState();
}

class _TransactionDetailsScreenState extends State<TransactionDetailsScreen> {
  late TxRow _tx = widget.transaction;
  List<TagChip> _tags = const [];
  bool _changed = false;

  @override
  void initState() {
    super.initState();
    _loadTags();
  }

  Future<void> _loadTags() async {
    final tags = await widget.db.tagsForTransaction(_tx.code);
    if (mounted) setState(() => _tags = tags);
  }

  Future<void> _reload() async {
    final fresh = await widget.db.transactionByCode(_tx.code);
    final tags = await widget.db.tagsForTransaction(_tx.code);
    if (fresh != null && mounted) {
      setState(() {
        _tx = fresh;
        _tags = tags;
        _changed = true;
      });
    }
  }

  Future<void> _editTags() async {
    final changed = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      constraints: const BoxConstraints(maxWidth: 560),
      builder: (ctx) => TagPickerSheet(
        db: widget.db,
        codes: [_tx.code],
        title: 'Tags',
      ),
    );
    if (!mounted) return;
    final tags = await widget.db.tagsForTransaction(_tx.code);
    if (mounted) setState(() => _tags = tags);
    if (changed == true) _say('Tags updated');
  }

  void _say(String msg) => ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(content: Text(msg)));

  // ── Category ────────────────────────────────────────────────────────────

  Future<void> _changeCategory() async {
    final choice = await pickCategory(
      context,
      widget.db,
      title: _tx.counterparty ?? _tx.type,
      current: _tx.category,
      canApplyToPayee: false, // asked below, once we know there are matches
    );
    if (choice == null || !mounted || choice.category == _tx.category) return;

    final similar = await widget.db.similarTransactions(_tx.code);
    if (!mounted) return;

    if (similar.isEmpty) {
      await widget.db.setCategoryOnly(_tx.code, choice.category);
      await _reload();
      _say('Category changed to ${choice.category}');
      return;
    }

    final n = similar.length;
    final updateAll = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Update Category'),
        content: Text('Found $n similar transaction${n == 1 ? '' : 's'}. '
            'Would you like to apply this category to all of them?'),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('No, just this one')),
          FilledButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: const Text('Yes, update all')),
        ],
      ),
    );
    if (updateAll == null || !mounted) return; // dismissed: change nothing

    if (updateAll) {
      final count =
          await widget.db.setCategoryForPayee(_tx.code, choice.category);
      await _reload();
      _say('$count transactions set to ${choice.category}');
    } else {
      await widget.db.setCategoryOnly(_tx.code, choice.category);
      await _reload();
      _say('Category changed to ${choice.category}');
    }
  }

  // ── Bucket ──────────────────────────────────────────────────────────────

  Future<void> _changeBucket() async {
    final picked = await showModalBottomSheet<String>(
      context: context,
      constraints: const BoxConstraints(maxWidth: 560),
      builder: (ctx) => SafeArea(
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 0, 20, 8),
            child: Align(
              alignment: Alignment.centerLeft,
              child: Text('Bucket', style: Theme.of(ctx).textTheme.titleLarge),
            ),
          ),
          for (final b in Bucket.all)
            ListTile(
              leading: IconBadge(
                  icon: Bucket.icon(b), color: _bucketColor(ctx, b), size: 40),
              title: Text(Bucket.label(b),
                  style: TextStyle(
                      fontWeight: b == _tx.bucket ? FontWeight.w800 : null)),
              subtitle: Text(Bucket.description(b)),
              trailing: b == _tx.bucket
                  ? Icon(Icons.check_circle_rounded,
                      color: Theme.of(ctx).colorScheme.primary)
                  : null,
              onTap: () => Navigator.pop(ctx, b),
            ),
          const SizedBox(height: 8),
        ]),
      ),
    );
    if (picked == null || picked == _tx.bucket || !mounted) return;
    await widget.db.setBucket(_tx.code, picked);
    await _reload();
    _say('Moved to ${Bucket.label(picked)}. Reports and budgets updated.');
  }

  // ── Description, copy, delete ───────────────────────────────────────────

  Future<void> _editDescription() async {
    final text = await showDialog<String>(
      context: context,
      builder: (_) =>
          _DescriptionDialog(initial: _tx.note ?? _autoDescription(_tx)),
    );
    if (text == null || !mounted) return;
    await widget.db.setNote(_tx.code, text);
    await _reload();
  }

  Future<void> _copyCode() async {
    await Clipboard.setData(ClipboardData(text: _tx.code));
    if (mounted) _say('Transaction code copied');
  }

  Future<void> _delete() async {
    final ok = await confirm(context,
        title: 'Delete transaction?',
        message: 'It will be removed from your reports and budgets, and '
            'skipped on future imports.');
    if (!ok || !mounted) return;
    await widget.db.deleteTransaction(_tx.code);
    if (mounted) Navigator.pop(context, true);
  }

  // ── Presentation helpers ────────────────────────────────────────────────

  static String _autoDescription(TxRow r) {
    final who = r.counterparty ?? 'unknown';
    return switch (r.type) {
      'received' => 'Received from $who',
      'sent' => 'Sent to $who',
      'paybill' =>
        'Paid to $who${r.account != null ? ' · Account ${r.account}' : ''}',
      'till' => 'Paid to $who',
      'withdraw' => 'Cash withdrawal at $who',
      'deposit' => 'Cash deposit at $who',
      'airtime' => 'Airtime purchase',
      'fuliza' => 'Fuliza M-PESA',
      'transfer' => 'Transfer with $who',
      _ => r.type,
    };
  }

  static String _sourceLabel(String s) => switch (s) {
        'mpesa' => 'M-PESA',
        'equity' => 'Equity Bank',
        'kcb' => 'KCB',
        'coop' => 'Co-op Bank',
        'ncba' => 'NCBA',
        _ => s.toUpperCase(),
      };

  static String _when(DateTime d) =>
      '${DateFormat('EEEE, MMM d, y').format(d)} at '
      '${DateFormat('h:mm a').format(d).toLowerCase()}';

  Color _bucketColor(BuildContext c, String b) => switch (b) {
        Bucket.income => AppColors.income(c),
        Bucket.transfer => AppColors.chart[5],
        Bucket.drain => AppColors.warning(c),
        _ => AppColors.expense(c),
      };

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final inflow = isInflowType(_tx.type);
    final amountColor =
        inflow ? AppColors.income(context) : AppColors.expense(context);
    final catColor = categoryColor(_tx.category);

    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) Navigator.pop(context, _changed);
      },
      child: Scaffold(
        appBar: AppBar(
          title: const Text('Transaction Details'),
          actions: [
            IconButton(
              tooltip: 'Delete transaction',
              icon: Icon(Icons.delete_outline_rounded, color: cs.error),
              onPressed: _delete,
            ),
          ],
        ),
        body: ContentWidth(
          maxWidth: 640,
          child: ListView(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
            children: [
              FadeSlideIn(
                child: SoftCard(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 20, vertical: 24),
                  child: Column(children: [
                    Container(
                      width: 72,
                      height: 72,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: catColor.withValues(alpha: 0.16),
                      ),
                      child: Icon(categoryIcon(_tx.category),
                          color: catColor, size: 34),
                    ),
                    const SizedBox(height: 16),
                    FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Text(
                        '${inflow ? '+' : '-'}KSh ${money2(_tx.amount)}',
                        style: TextStyle(
                            fontSize: 34,
                            fontWeight: FontWeight.w800,
                            letterSpacing: -0.5,
                            color: amountColor),
                      ),
                    ),
                    const SizedBox(height: 14),
                    Wrap(
                      alignment: WrapAlignment.center,
                      spacing: 8,
                      runSpacing: 8,
                      children: [
                        _Pill(Bucket.label(_tx.bucket),
                            _bucketColor(context, _tx.bucket)),
                        _Pill('SMS Import', cs.primary),
                        _Pill(_sourceLabel(_tx.source), AppColors.chart[2]),
                      ],
                    ),
                  ]),
                ),
              ),
              const SizedBox(height: 12),
              FadeSlideIn(
                index: 1,
                child: SoftCard(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
                  child: Column(children: [
                    _Row(
                      icon: Icons.person_outline_rounded,
                      label: 'Party',
                      value: _tx.counterparty ?? '—',
                    ),
                    _Row(
                      icon: Icons.notes_rounded,
                      label: 'Description',
                      value: _tx.note ?? _autoDescription(_tx),
                      onTap: _editDescription,
                      trailing: Icon(Icons.edit_outlined,
                          size: 18, color: cs.outline),
                    ),
                    _Row(
                      icon: Icons.schedule_rounded,
                      label: 'Date & Time',
                      value: _when(_tx.timestamp),
                    ),
                    _Row(
                      icon: categoryIcon(_tx.category),
                      iconColor: catColor,
                      label: 'Category',
                      value: _tx.category,
                      onTap: _changeCategory,
                      trailing: Icon(Icons.arrow_drop_down_rounded,
                          color: cs.onSurfaceVariant),
                    ),
                    _Row(
                      icon: Bucket.icon(_tx.bucket),
                      iconColor: _bucketColor(context, _tx.bucket),
                      label: 'Bucket',
                      value: Bucket.label(_tx.bucket),
                      onTap: _changeBucket,
                      trailing: Icon(Icons.chevron_right_rounded,
                          color: cs.onSurfaceVariant),
                    ),
                    _Row(
                      icon: Icons.label_rounded,
                      iconColor: cs.primary,
                      label: 'Tags',
                      value: _tags.isEmpty
                          ? 'Add tags'
                          : '${_tags.length} tag${_tags.length == 1 ? '' : 's'}',
                      valueWidget: _tags.isEmpty
                          ? null
                          : Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                    '${_tags.length} tag'
                                    '${_tags.length == 1 ? '' : 's'}',
                                    style: const TextStyle(
                                        fontSize: 15.5,
                                        fontWeight: FontWeight.w600)),
                                const SizedBox(height: 6),
                                Wrap(
                                  spacing: 6,
                                  runSpacing: 4,
                                  children: [
                                    for (final t in _tags)
                                      TagChipView(tag: t, fontSize: 11),
                                  ],
                                ),
                              ],
                            ),
                      onTap: _editTags,
                      trailing: Icon(Icons.edit_outlined,
                          size: 18, color: cs.outline),
                    ),
                    _Row(
                      icon: Icons.tag_rounded,
                      label: 'Transaction Code',
                      value: _tx.code,
                      trailing: IconButton(
                        tooltip: 'Copy code',
                        icon: const Icon(Icons.copy_rounded, size: 20),
                        onPressed: _copyCode,
                      ),
                    ),
                    _Row(
                      icon: Icons.account_balance_wallet_outlined,
                      label: 'Balance After',
                      value: _tx.balance == null ? '—' : ksh2(_tx.balance!),
                      last: true,
                    ),
                  ]),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Owns its controller so it is disposed only after the dialog has fully
/// left the screen (disposing earlier breaks the closing animation).
class _DescriptionDialog extends StatefulWidget {
  final String initial;
  const _DescriptionDialog({required this.initial});

  @override
  State<_DescriptionDialog> createState() => _DescriptionDialogState();
}

class _DescriptionDialogState extends State<_DescriptionDialog> {
  late final _ctrl = TextEditingController(text: widget.initial);

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
        title: const Text('Description'),
        content: TextField(
          controller: _ctrl,
          autofocus: true,
          maxLines: 3,
          maxLength: 120,
          textCapitalization: TextCapitalization.sentences,
        ),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('Cancel')),
          FilledButton(
              onPressed: () => Navigator.pop(context, _ctrl.text),
              child: const Text('Save')),
        ],
      );
}

class _Pill extends StatelessWidget {
  final String text;
  final Color color;
  const _Pill(this.text, this.color);

  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 5),
        decoration: BoxDecoration(
          color: color.withValues(alpha: 0.15),
          borderRadius: BorderRadius.circular(20),
        ),
        child: Text(text,
            style: TextStyle(
                color: color, fontWeight: FontWeight.w700, fontSize: 12.5)),
      );
}

class _Row extends StatelessWidget {
  final IconData icon;
  final Color? iconColor;
  final String label, value;
  final Widget? trailing;
  final Widget? valueWidget;
  final VoidCallback? onTap;
  final bool last;
  const _Row({
    required this.icon,
    required this.label,
    required this.value,
    this.iconColor,
    this.trailing,
    this.valueWidget,
    this.onTap,
    this.last = false,
  });

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Column(children: [
      InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(12),
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 12),
          child: Row(children: [
            Icon(icon, size: 22, color: iconColor ?? cs.onSurfaceVariant),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(label,
                        style: TextStyle(
                            fontSize: 12, color: cs.onSurfaceVariant)),
                    const SizedBox(height: 2),
                    valueWidget ??
                        Text(value,
                            style: const TextStyle(
                                fontSize: 15.5, fontWeight: FontWeight.w600)),
                  ]),
            ),
            if (trailing != null) trailing!,
          ]),
        ),
      ),
      if (!last) const Divider(),
    ]);
  }
}
