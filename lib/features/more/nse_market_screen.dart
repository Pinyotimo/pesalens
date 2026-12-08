import 'package:flutter/material.dart';

import '../../core/market_status.dart';
import '../../core/theme.dart';
import '../../core/widgets.dart';
import '../../data/database.dart';

/// Read-only watchlist scaffold. Cached prices show when a feed has been
/// synced; otherwise each row is a placeholder ready for the live feed.
class NseMarketScreen extends StatefulWidget {
  final AppDb db;
  const NseMarketScreen({super.key, required this.db});

  @override
  State<NseMarketScreen> createState() => _NseMarketScreenState();
}

class _NseMarketScreenState extends State<NseMarketScreen> {
  static const watchlist = <String, String>{
    'SCOM': 'Safaricom',
    'EQTY': 'Equity Group',
    'KCB': 'KCB Group',
    'COOP': 'Co-operative Bank',
    'EABL': 'East Africa Breweries',
    'CARB': 'Carnivore',
  };

  late final Future<Map<String, double>> _prices = widget.db.prices();

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final open = isMarketOpen();
    return Scaffold(
      appBar: AppBar(title: const Text('NSE Market Watchout')),
      body: ContentWidth(
        child: FutureBuilder<Map<String, double>>(
          future: _prices,
          builder: (_, snap) {
            final prices = snap.data ?? const <String, double>{};
            return ListView(
              padding: const EdgeInsets.fromLTRB(16, 4, 16, 32),
              children: [
                FadeSlideIn(
                  index: 0,
                  child: SoftCard(
                    child: Row(children: [
                      Icon(
                        open
                            ? Icons.wb_sunny_rounded
                            : Icons.nightlight_round_rounded,
                        color: open
                            ? AppColors.warning(context)
                            : cs.onSurfaceVariant,
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              open ? 'Market is open' : 'Market is closed',
                              style: const TextStyle(
                                  fontWeight: FontWeight.w700, fontSize: 16),
                            ),
                            const SizedBox(height: 2),
                            Text('9:00 AM – 3:00 PM EAT, weekdays',
                                style: TextStyle(
                                    fontSize: 12.5,
                                    color: cs.onSurfaceVariant)),
                          ],
                        ),
                      ),
                      Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 10, vertical: 6),
                        decoration: BoxDecoration(
                          color: (open ? Colors.green : Colors.grey)
                              .withValues(alpha: 0.15),
                          borderRadius: BorderRadius.circular(20),
                        ),
                        child: Text(
                          open ? 'OPEN' : 'CLOSED',
                          style: TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.w700,
                            color: open ? Colors.green : cs.onSurfaceVariant,
                          ),
                        ),
                      ),
                    ]),
                  ),
                ),
                const SizedBox(height: 16),
                const SoftCard(
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Icon(Icons.link_off_rounded, size: 20),
                      SizedBox(width: 12),
                      Expanded(
                        child: Text(
                          'Connect feed: prices and change % appear once the '
                          'proxy feed is configured. Until then these are '
                          'placeholders — no live data is shown.',
                          style: TextStyle(fontSize: 13),
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 16),
                const SectionHeader('Watchlist'),
                for (final e in watchlist.entries) ...[
                  _row(context, e.key, e.value, prices[e.key]),
                  const SizedBox(height: 8),
                ],
              ],
            );
          },
        ),
      ),
    );
  }

  Widget _row(BuildContext context, String symbol, String name, double? price) {
    final cs = Theme.of(context).colorScheme;
    final has = price != null;
    return FadeSlideIn(
      index: 0,
      child: SoftCard(
        child: Row(children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(symbol,
                    style: const TextStyle(fontWeight: FontWeight.w700)),
                Text(name,
                    style: TextStyle(fontSize: 12, color: cs.onSurfaceVariant)),
              ],
            ),
          ),
          Column(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Text(has ? price.toStringAsFixed(2) : '—',
                  style: const TextStyle(fontWeight: FontWeight.w600)),
              Text(has ? 'cached' : 'no feed',
                  style: TextStyle(fontSize: 11, color: cs.onSurfaceVariant)),
            ],
          ),
        ]),
      ),
    );
  }
}
