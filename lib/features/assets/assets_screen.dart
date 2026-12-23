import 'package:flutter/material.dart';

import '../../core/models/holding_value.dart';
import 'package:flutter/services.dart';
import 'package:intl/intl.dart';
import '../../core/format.dart';
import '../../core/localization.dart';
import '../../core/styling.dart';
import '../../core/theme.dart';
import '../../core/widgets.dart';
import '../../data/database.dart';
import '../charts/sparkline.dart';

const _assetKinds = <String, IconData>{
  'Cash': Icons.payments_rounded,
  'Bank account': Icons.account_balance_rounded,
  'Savings': Icons.savings_rounded,
  'Investment': Icons.trending_up_rounded,
  'Property': Icons.home_work_rounded,
  'Vehicle': Icons.directions_car_rounded,
  'Business': Icons.storefront_rounded,
  'Other': Icons.category_rounded,
};

const _liabilityKinds = <String, IconData>{
  'Loan': Icons.request_quote_rounded,
  'Credit / Fuliza': Icons.credit_card_rounded,
  'Owed to someone': Icons.handshake_rounded,
  'Other debt': Icons.money_off_rounded,
};

IconData _iconFor(String kind) =>
    _assetKinds[kind] ?? _liabilityKinds[kind] ?? Icons.category_rounded;

String _kindLabel(String kind, AppStrings s) => switch (kind) {
      'Cash' => s.t('assets.kindCash'),
      'Bank account' => s.t('assets.kindBankAccount'),
      'Savings' => s.t('assets.kindSavings'),
      'Investment' => s.t('assets.kindInvestment'),
      'Property' => s.t('assets.kindProperty'),
      'Vehicle' => s.t('assets.kindVehicle'),
      'Business' => s.t('assets.kindBusiness'),
      'Other' => s.t('assets.kindOther'),
      'Loan' => s.t('assets.kindLoan'),
      'Credit / Fuliza' => s.t('assets.kindCreditFuliza'),
      'Owed to someone' => s.t('assets.kindOwedToSomeone'),
      'Other debt' => s.t('assets.kindOtherDebt'),
      'M-Pesa wallet' => s.t('assets.kindMPesaWallet'),
      _ => kind,
    };

class _AssetsData {
  final List<Asset> items;
  final ({double balance, DateTime at})? wallet;
  final List<HoldingValue> holdings;
  _AssetsData(this.items, this.wallet, this.holdings, this.prices);
  final Map<String, List<({DateTime day, double price})>> prices;
}

class AssetsScreen extends StatefulWidget {
  final AppDb db;
  const AssetsScreen({super.key, required this.db});

  @override
  State<AssetsScreen> createState() => _AssetsScreenState();
}

class _AssetsScreenState extends State<AssetsScreen> {
  late Future<_AssetsData> _future = _load();

  Future<_AssetsData> _load() async => _AssetsData(
        await widget.db.assetList(),
        await widget.db.latestBalance(),
        await widget.db.holdingsWithPrices(),
        await widget.db.priceHistory(),
      );

  void _reload() => setState(() {
        _future = _load();
      });

  Future<void> _edit([Asset? a]) async {
    final res = await showDialog<_AssetForm>(
      context: context,
      builder: (_) => _AssetDialog(existing: a),
    );
    if (res == null) return;
    await widget.db.saveAsset(
        id: a?.id,
        name: res.name,
        kind: res.kind,
        value: res.value,
        isLiability: res.isLiability);
    _reload();
  }

  Future<void> _delete(Asset a) async {
    final s = AppStrings.of(context);
    if (!await confirm(context,
        title: s.f('assets.deleteTitle', {'name': a.name}),
        message: s.t('assets.deleteBody'))) {
      return;
    }
    await widget.db.deleteAsset(a.id);
    _reload();
  }

  Future<void> _deleteHolding(BuildContext context, HoldingValue h) async {
    final s = AppStrings.of(context);
    if (!await confirm(context,
        title: s.f('assets.deleteTitle', {'name': h.symbol}),
        message: s.t('assets.deleteBody'))) {
      return;
    }
    await widget.db.deleteHolding(h.id);
    _reload();
  }

  Future<void> _addHolding(BuildContext context) async {
    final l10n = AppStrings.of(context);
    final symbol = TextEditingController();
    final shares = TextEditingController();
    final avg = TextEditingController();
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(l10n.t('assets.addHolding')),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              controller: symbol,
              decoration: InputDecoration(labelText: l10n.t('assets.symbol')),
            ),
            TextField(
              controller: shares,
              keyboardType:
                  const TextInputType.numberWithOptions(decimal: true),
              decoration: InputDecoration(labelText: l10n.t('assets.shares')),
            ),
            TextField(
              controller: avg,
              keyboardType:
                  const TextInputType.numberWithOptions(decimal: true),
              decoration: InputDecoration(labelText: l10n.t('assets.avgPrice')),
            ),
          ],
        ),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: Text(l10n.t('assets.cancel'))),
          FilledButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: Text(l10n.t('assets.addAction'))),
        ],
      ),
    );
    if (ok != true) return;
    final s = double.tryParse(shares.text.trim());
    final a = double.tryParse(avg.text.trim());
    if (symbol.text.trim().isEmpty || s == null || a == null) return;
    await widget.db.saveHolding(null, symbol.text.trim().toUpperCase(), s, a);
    _reload();
  }

  String _money(double v) => money(v);

  String _shares(double v) =>
      v == v.toInt() ? v.toStringAsFixed(0) : v.toStringAsFixed(2);

  @override
  Widget build(BuildContext context) {
    final s = AppStrings.of(context);
    return Scaffold(
      appBar: AppBar(title: Text(s.t('assets.title'))),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => _edit(),
        icon: const Icon(Icons.add_rounded),
        label: Text(s.t('assets.add')),
      ),
      body: ContentWidth(
        child: FutureBuilder<_AssetsData>(
          future: _future,
          builder: (context, snap) {
            if (!snap.hasData) {
              return const Center(child: CircularProgressIndicator());
            }
            final cs = Theme.of(context).colorScheme;
            final d = snap.data!;
            final assets = d.items.where((a) => !a.isLiability).toList();
            final debts = d.items.where((a) => a.isLiability).toList();
            final wallet = d.wallet?.balance ?? 0;
            final portfolioValue =
                d.holdings.fold<double>(0, (s, h) => s + h.value);
            final portfolioPl = d.holdings.fold<double>(0, (s, h) => s + h.pl);
            final totalAssets = assets.fold<double>(0, (a, b) => a + b.value) +
                wallet +
                portfolioValue;
            final totalDebts = debts.fold<double>(0, (a, b) => a + b.value);
            final net = totalAssets - totalDebts;

            // Allocation by kind (assets only).
            final byKind = <String, double>{};
            if (wallet > 0) byKind['M-Pesa wallet'] = wallet;
            if (portfolioValue > 0) byKind['NSE portfolio'] = portfolioValue;
            for (final a in assets) {
              byKind[a.kind] = (byKind[a.kind] ?? 0) + a.value;
            }
            final kinds = byKind.entries.where((e) => e.value > 0).toList()
              ..sort((a, b) => b.value.compareTo(a.value));

            var i = 0;
            Widget stagger(Widget w) => FadeSlideIn(index: i++, child: w);

            return ListView(
              padding: const EdgeInsets.fromLTRB(16, 4, 16, 112),
              children: [
                stagger(HeroCard(
                  child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(s.t('assets.netWorth'),
                            style: TextStyle(
                                color: Colors.white.withValues(alpha: 0.85))),
                        const SizedBox(height: 4),
                        FittedBox(
                          fit: BoxFit.scaleDown,
                          child: AnimatedMoney(
                              value: net,
                              style: const TextStyle(
                                  fontSize: 38,
                                  fontWeight: FontWeight.w800,
                                  letterSpacing: -1)),
                        ),
                        const SizedBox(height: 18),
                        Row(children: [
                          Expanded(
                              child: HeroStat(
                                  icon: Icons.arrow_upward_rounded,
                                  label: s.t('assets.assets'),
                                  value: totalAssets)),
                          Expanded(
                              child: HeroStat(
                                  icon: Icons.arrow_downward_rounded,
                                  label: s.t('assets.liabilities'),
                                  value: totalDebts)),
                        ]),
                      ]),
                )),
                if (d.holdings.isNotEmpty) ...[
                  stagger(SoftCard(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(children: [
                          Expanded(
                              child: SectionHeader(s.t('assets.nsePortfolio'))),
                          TextButton.icon(
                            onPressed: () => _addHolding(context),
                            icon: const Icon(Icons.add_rounded, size: 18),
                            label: Text(s.t('assets.addAction')),
                          ),
                        ]),
                        const SizedBox(height: 2),
                        Text.rich(
                          TextSpan(children: [
                            TextSpan(
                              text: s.f('assets.portfolioValue', {
                                'value': _money(portfolioValue),
                                'pl':
                                    '${portfolioPl >= 0 ? '+' : '−'}${_money(portfolioPl.abs())}',
                              }),
                              style: TextStyle(color: cs.primary),
                            ),
                            // Percent of what the holdings cost.
                            if (portfolioValue > portfolioPl)
                              TextSpan(
                                text:
                                    '  ${percentChange(portfolioPl / (portfolioValue - portfolioPl) * 100)}',
                                style: TextStyle(
                                    color: portfolioPl >= 0
                                        ? AppColors.income(context)
                                        : AppColors.expense(context)),
                              ),
                          ]),
                          style: const TextStyle(fontWeight: FontWeight.w600),
                        ),
                        const SizedBox(height: 10),
                        for (final h in d.holdings) ...[
                          Row(children: [
                            Expanded(
                              child: Text(
                                  s.f('assets.holding', {
                                    'symbol': h.symbol,
                                    'shares': _shares(h.shares)
                                  }),
                                  style: const TextStyle(fontSize: 13)),
                            ),
                            Sparkline(
                              values: [
                                for (final p in d.prices[h.symbol] ?? const [])
                                  p.price
                              ],
                              color: AppColors.series(context, 0),
                              width: 44,
                            ),
                            const SizedBox(width: 8),
                            Text(_money(h.value),
                                style: const TextStyle(
                                    fontSize: 13, fontWeight: FontWeight.w600)),
                            IconButton(
                              padding: EdgeInsets.zero,
                              visualDensity: VisualDensity.compact,
                              icon: const Icon(Icons.delete_outline_rounded,
                                  size: 18),
                              onPressed: () => _deleteHolding(context, h),
                            ),
                          ]),
                          _GainLossLine(
                            gain: h.pl >= 0,
                            text: s.f('assets.costLine', {
                              'cost': _money(h.cost),
                              'pl':
                                  '${h.pl >= 0 ? '+' : '−'}${_money(h.pl.abs())}'
                                      ' (${percentChange(h.gainPercent)})',
                            }),
                            label: h.pl >= 0
                                ? s.t('assets.gain')
                                : s.t('assets.loss'),
                          ),
                          const SizedBox(height: 8),
                        ],
                      ],
                    ),
                  )),
                  const SizedBox(height: 12),
                ],
                if (kinds.isNotEmpty) ...[
                  stagger(SectionHeader(s.t('assets.whereMoney'))),
                  stagger(SoftCard(
                    child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Semantics(
                              label: s.f('assets.allocationSummary', {
                                'items': kinds
                                    .map((e) =>
                                        '${_kindLabel(e.key, s)} ${(e.value / totalAssets * 100).round()}%')
                                    .join(', ')
                              }),
                              excludeSemantics: true,
                              child: ClipRRect(
                                borderRadius: BorderRadius.circular(10),
                                child: SizedBox(
                                  height: 16,
                                  child: TweenAnimationBuilder<double>(
                                    tween: Tween(begin: 0, end: 1),
                                    duration: AppMotion.duration(
                                        context, AppMotion.slow),
                                    curve: Curves.easeOutCubic,
                                    builder: (_, t, __) => Align(
                                      alignment: Alignment.centerLeft,
                                      child: FractionallySizedBox(
                                        widthFactor: t,
                                        child: Row(children: [
                                          for (final e in kinds)
                                            Expanded(
                                              flex:
                                                  (e.value / totalAssets * 1000)
                                                      .round()
                                                      .clamp(1, 1000),
                                              child: Container(
                                                margin: const EdgeInsets.only(
                                                    right: 2),
                                                color: AppColors.series(
                                                    context, kinds.indexOf(e)),
                                              ),
                                            ),
                                        ]),
                                      ),
                                    ),
                                  ),
                                ),
                              )),
                          const SizedBox(height: 14),
                          Wrap(spacing: 16, runSpacing: 8, children: [
                            for (final e in kinds)
                              Row(mainAxisSize: MainAxisSize.min, children: [
                                Container(
                                    width: 10,
                                    height: 10,
                                    decoration: BoxDecoration(
                                        color: AppColors.series(
                                            context, kinds.indexOf(e)),
                                        shape: BoxShape.circle)),
                                const SizedBox(width: 6),
                                Text(
                                    '${_kindLabel(e.key, s)} · ${(e.value / totalAssets * 100).round()}%',
                                    style: TextStyle(
                                        fontSize: 12.5,
                                        color: cs.onSurfaceVariant)),
                              ]),
                          ]),
                        ]),
                  )),
                ],
                stagger(SectionHeader(s.t('assets.assetsSection'))),
                if (d.wallet != null)
                  stagger(Padding(
                    padding: const EdgeInsets.only(bottom: 10),
                    child: _tile(context,
                        title: s.t('assets.wallet'),
                        subtitle: s.f('assets.walletAuto', {
                          'time':
                              DateFormat('d MMM, h:mm a').format(d.wallet!.at)
                        }),
                        kind: s.t('assets.wallet'),
                        icon: Icons.phone_android_rounded,
                        value: wallet,
                        color: AppColors.income(context)),
                  )),
                if (assets.isEmpty && d.wallet == null)
                  stagger(
                      SoftCard(child: Center(child: Text(s.t('assets.empty')))))
                else
                  for (final a in assets) stagger(_assetTile(context, a)),
                if (debts.isNotEmpty) ...[
                  stagger(SectionHeader(s.t('assets.liabilitiesSection'))),
                  for (final a in debts) stagger(_assetTile(context, a)),
                ],
              ],
            );
          },
        ),
      ),
    );
  }

  Widget _assetTile(BuildContext context, Asset a) => Padding(
        padding: const EdgeInsets.only(bottom: 10),
        child: _tile(
          context,
          title: a.name,
          subtitle:
              '${a.kind} · updated ${DateFormat('d MMM y').format(a.updatedAt)}',
          kind: a.kind,
          icon: _iconFor(a.kind),
          value: a.value,
          color: a.isLiability ? AppColors.expense(context) : null,
          onTap: () => _edit(a),
          onDelete: () => _delete(a),
          negative: a.isLiability,
        ),
      );

  Widget _tile(BuildContext context,
      {required String title,
      required String subtitle,
      required String kind,
      required IconData icon,
      required double value,
      Color? color,
      VoidCallback? onTap,
      VoidCallback? onDelete,
      bool negative = false}) {
    final cs = Theme.of(context).colorScheme;
    return SoftCard(
      onTap: onTap,
      child: Row(children: [
        IconBadge(
            icon: icon, color: Theme.of(context).colorScheme.primary, size: 46),
        const SizedBox(width: 12),
        Expanded(
          child:
              Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(title,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style:
                    const TextStyle(fontWeight: FontWeight.w700, fontSize: 15)),
            Text(subtitle,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(fontSize: 12, color: cs.onSurfaceVariant)),
          ]),
        ),
        const SizedBox(width: 8),
        Text('${negative ? '-' : ''}${ksh(value)}',
            style: TextStyle(
                fontFamily: AppColors.numberFont(context),
                fontWeight: FontWeight.w800,
                color: color)),
        if (onDelete != null)
          PopupMenuButton<String>(
            onSelected: (v) => v == 'edit' ? onTap?.call() : onDelete(),
            itemBuilder: (_) {
              final s = AppStrings.of(context);
              return [
                PopupMenuItem(value: 'edit', child: Text(s.t('assets.edit'))),
                PopupMenuItem(value: 'del', child: Text(s.t('assets.delete'))),
              ];
            },
          ),
      ]),
    );
  }
}

/// Gain/loss line with an arrow in its text and a spoken label, so direction never relies on
/// colour alone.
class _GainLossLine extends StatelessWidget {
  const _GainLossLine(
      {required this.gain, required this.text, required this.label});

  final bool gain;
  final String text;
  final String label;

  @override
  Widget build(BuildContext context) {
    final color = gain ? AppColors.income(context) : AppColors.expense(context);
    return Semantics(
      label: '$label. ${withoutArrows(text)}',
      excludeSemantics: true,
      child: Row(children: [
        Expanded(
          child: Text(text,
              style: TextStyle(
                  fontSize: 11.5, color: color, fontWeight: FontWeight.w600)),
        ),
      ]),
    );
  }
}

class _AssetForm {
  final String name, kind;
  final double value;
  final bool isLiability;
  _AssetForm(this.name, this.kind, this.value, this.isLiability);
}

class _AssetDialog extends StatefulWidget {
  final Asset? existing;
  const _AssetDialog({this.existing});

  @override
  State<_AssetDialog> createState() => _AssetDialogState();
}

class _AssetDialogState extends State<_AssetDialog> {
  late bool _liab = widget.existing?.isLiability ?? false;
  late String _kind = widget.existing?.kind ?? 'Savings';
  late final _name = TextEditingController(text: widget.existing?.name);
  late final _value = TextEditingController(
      text: widget.existing == null
          ? ''
          : widget.existing!.value.round().toString());
  String? _nameErr, _valErr;

  Map<String, IconData> get _kinds => _liab ? _liabilityKinds : _assetKinds;

  @override
  void dispose() {
    _name.dispose();
    _value.dispose();
    super.dispose();
  }

  void _save() {
    final s = AppStrings.of(context);
    final v = double.tryParse(_value.text.replaceAll(',', '').trim());
    setState(() {
      _nameErr = _name.text.trim().isEmpty ? s.t('assets.nameError') : null;
      _valErr = v == null || v < 0 ? s.t('assets.valueError') : null;
    });
    if (_nameErr != null || _valErr != null) return;
    Navigator.pop(context, _AssetForm(_name.text.trim(), _kind, v!, _liab));
  }

  @override
  Widget build(BuildContext context) {
    final s = AppStrings.of(context);
    return AlertDialog(
      title: Text(widget.existing == null
          ? s.t('assets.addItem')
          : s.t('assets.editItem')),
      content: SingleChildScrollView(
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          SegmentedButton<bool>(
            showSelectedIcon: false,
            segments: [
              ButtonSegment(
                  value: false,
                  label: Text(s.t('assets.assetSegment')),
                  icon: Icon(Icons.arrow_upward_rounded)),
              ButtonSegment(
                  value: true,
                  label: Text(s.t('assets.liabilitySegment')),
                  icon: Icon(Icons.arrow_downward_rounded)),
            ],
            selected: {_liab},
            onSelectionChanged: (s) => setState(() {
              _liab = s.first;
              _kind = _kinds.keys.first;
            }),
          ),
          const SizedBox(height: 16),
          TextField(
            controller: _name,
            textCapitalization: TextCapitalization.sentences,
            decoration: InputDecoration(
                labelText: s.t('assets.name'),
                hintText: _liab
                    ? s.t('assets.nameHintLiability')
                    : s.t('assets.nameHint'),
                errorText: _nameErr),
          ),
          const SizedBox(height: 12),
          DropdownButtonFormField<String>(
            initialValue: _kinds.containsKey(_kind) ? _kind : _kinds.keys.first,
            isExpanded: true,
            decoration: InputDecoration(labelText: s.t('assets.type')),
            items: [
              for (final e in _kinds.entries)
                DropdownMenuItem(
                  value: e.key,
                  child: Row(children: [
                    Icon(e.value, size: 18),
                    const SizedBox(width: 10),
                    Text(_kindLabel(e.key, s)),
                  ]),
                ),
            ],
            onChanged: (v) => setState(() => _kind = v!),
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _value,
            keyboardType: TextInputType.number,
            inputFormatters: [
              FilteringTextInputFormatter.allow(RegExp(r'[0-9.,]'))
            ],
            decoration: InputDecoration(
                labelText: _liab
                    ? s.t('assets.amountOwed')
                    : s.t('assets.currentValue'),
                prefixText: 'KSh ',
                errorText: _valErr),
            onSubmitted: (_) => _save(),
          ),
        ]),
      ),
      actions: [
        TextButton(
            onPressed: () => Navigator.pop(context),
            child: Text(s.t('assets.cancel'))),
        FilledButton(onPressed: _save, child: Text(s.t('assets.save'))),
      ],
    );
  }
}
