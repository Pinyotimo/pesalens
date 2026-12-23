import 'package:intl/intl.dart';

final _n = NumberFormat('#,##0');
final _c = NumberFormat.compact();

/// 12,345
String money(num v) => _n.format(v.round());

/// KSh 12,345
String ksh(num v) => 'KSh ${money(v)}';

final _n2 = NumberFormat('#,##0.00');

/// 3,189.99 (keeps cents, for exact amounts)
String money2(num v) => _n2.format(v);

/// KSh 3,189.99
String ksh2(num v) => 'KSh ${money2(v)}';

/// 12K, 1.2M
String compact(num v) => _c.format(v);

String greeting([DateTime? now]) {
  final h = (now ?? DateTime.now()).hour;
  if (h < 12) return 'Good morning';
  if (h < 17) return 'Good afternoon';
  return 'Good evening';
}

/// ▲ 2.4% or ▼ 1.1%. The arrow carries the direction so colour is never the
/// only signal. A change that rounds to zero gets no arrow.
String percentChange(num percent, {int decimals = 1}) {
  final size = percent.abs().toStringAsFixed(decimals);
  if (double.parse(size) == 0) return '$size%';
  return '${percent > 0 ? '▲' : '▼'} $size%';
}

/// Drops the arrow glyphs for screen readers, when the direction is already
/// said in words.
String withoutArrows(String text) =>
    text.replaceAll('▲ ', '').replaceAll('▼ ', '');
