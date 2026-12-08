import '../../data/database.dart';

/// Label shown for a stored transaction type.
String typeLabel(String type) => switch (type) {
      'received' => 'Received',
      'sent' => 'Person transfer',
      'paybill' => 'Paybill',
      'till' => 'Till',
      'withdraw' => 'Cash withdrawal',
      'deposit' => 'Cash deposit',
      'airtime' => 'Airtime & data',
      'fuliza' => 'Fuliza',
      _ => 'Other',
    };

/// Everything the fee screen needs to know, computed from one period's rows so
/// the maths is testable without a database or a widget tree.
class FeeSummary {
  final double totalFees;
  final double fulizaInterest;
  final double fulizaPrincipal;
  final int transactions;
  final int withFees;
  final int fulizaCount;
  final Map<String, double> feesByCategory;
  final Map<String, double> feesByType;
  final List<double> dailyFees;

  const FeeSummary({
    required this.totalFees,
    required this.fulizaInterest,
    required this.fulizaPrincipal,
    required this.transactions,
    required this.withFees,
    required this.fulizaCount,
    required this.feesByCategory,
    required this.feesByType,
    required this.dailyFees,
  });

  double get averageFee => withFees == 0 ? 0 : totalFees / withFees;

  /// Share of all fees that came out of Fuliza interest.
  double get fulizaShare => totalFees == 0 ? 0 : fulizaInterest / totalFees;

  factory FeeSummary.fromRows(List<TxRow> rows, DateTime rangeStart, int days) {
    final start = DateTime(rangeStart.year, rangeStart.month, rangeStart.day);
    final buckets = List<double>.filled(days < 0 ? 0 : days, 0);
    var total = 0.0;
    var interest = 0.0;
    var principal = 0.0;
    var withFees = 0;
    var fulizaCount = 0;
    final byCategory = <String, double>{};
    final byType = <String, double>{};

    for (final r in rows) {
      total += r.fee;
      if (r.fee != 0) withFees++;
      byCategory[r.category] = (byCategory[r.category] ?? 0) + r.fee;
      final label = typeLabel(r.type);
      byType[label] = (byType[label] ?? 0) + r.fee;

      if (r.type == 'fuliza') {
        fulizaCount++;
        interest += r.fee;
        principal += r.amount;
      }

      final index = r.timestamp.difference(start).inDays;
      if (index >= 0 && index < buckets.length) buckets[index] += r.fee;
    }

    return FeeSummary(
      totalFees: total,
      fulizaInterest: interest,
      fulizaPrincipal: principal,
      transactions: rows.length,
      withFees: withFees,
      fulizaCount: fulizaCount,
      feesByCategory: byCategory,
      feesByType: byType,
      dailyFees: buckets,
    );
  }
}
