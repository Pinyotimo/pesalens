import '../../core/format.dart';
import '../../core/localization.dart';
import '../reports/report_service.dart';

/// The on-device written summary of one period. No network, no model.
List<String> periodSummaryLines(
  AppStrings s,
  ReportSummary current,
  ReportSummary previous,
) {
  if (current.count == 0) return [s.t('periodSummary.empty')];
  final lines = <String>[
    s.f('periodSummary.totals', {
      'income': ksh(current.income),
      'spent': ksh(current.expenses),
      'fees': ksh(current.fees),
      'count': '${current.count}',
    }),
    s.f(current.net < 0 ? 'periodSummary.short' : 'periodSummary.saved',
        {'amount': ksh(current.net.abs())}),
  ];
  if (current.expenses > 0 && current.byCategory.isNotEmpty) {
    final top = current.byCategory.entries.first;
    lines.add(s.f('periodSummary.topCategory', {
      'category': top.key,
      'amount': ksh(top.value),
      'share': '${(top.value / current.expenses * 100).round()}',
    }));
  }
  if (current.topPayees.isNotEmpty) {
    final payee = current.topPayees.first;
    lines.add(s.f('periodSummary.topPayee',
        {'payee': payee.key, 'amount': ksh(payee.value)}));
  }
  if (previous.expenses > 0) {
    lines.add(s.f('periodSummary.versus', {
      'change': percentChange(
          (current.expenses - previous.expenses) / previous.expenses * 100),
      'amount': ksh(previous.expenses),
    }));
  }
  return lines;
}
