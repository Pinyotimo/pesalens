import '../../data/database.dart';

/// Optional narrowing applied on top of the free-text search.
///
/// Every field is optional; an empty filter matches everything. Amount bounds
/// are inclusive. [to] is a whole day: a transaction at 23:59 on that day
/// still matches.
class SearchFilters {
  const SearchFilters(
      {this.minAmount, this.maxAmount, this.from, this.to, this.category});

  final double? minAmount;
  final double? maxAmount;
  final DateTime? from;
  final DateTime? to;
  final String? category;

  bool get hasAmount => minAmount != null || maxAmount != null;
  bool get hasDates => from != null || to != null;
  bool get hasCategory => category != null;
  bool get isActive => hasAmount || hasDates || hasCategory;

  SearchFilters copyWith({
    Object? minAmount = _keep,
    Object? maxAmount = _keep,
    Object? from = _keep,
    Object? to = _keep,
    Object? category = _keep,
  }) =>
      SearchFilters(
        minAmount:
            identical(minAmount, _keep) ? this.minAmount : minAmount as double?,
        maxAmount:
            identical(maxAmount, _keep) ? this.maxAmount : maxAmount as double?,
        from: identical(from, _keep) ? this.from : from as DateTime?,
        to: identical(to, _keep) ? this.to : to as DateTime?,
        category:
            identical(category, _keep) ? this.category : category as String?,
      );

  bool matches(TxRow r) {
    if (minAmount != null && r.amount < minAmount!) return false;
    if (maxAmount != null && r.amount > maxAmount!) return false;
    if (from != null) {
      final start = DateTime(from!.year, from!.month, from!.day);
      if (r.timestamp.isBefore(start)) return false;
    }
    if (to != null) {
      final end = DateTime(to!.year, to!.month, to!.day + 1);
      if (!r.timestamp.isBefore(end)) return false;
    }
    if (category != null && r.category != category) return false;
    return true;
  }

  static const Object _keep = Object();
}

/// Free-text match over payee, category, account, note and raw text.
bool matchesQuery(TxRow r, String query) {
  final needle = query.trim().toLowerCase();
  if (needle.isEmpty) return true;
  return (r.counterparty ?? '').toLowerCase().contains(needle) ||
      r.category.toLowerCase().contains(needle) ||
      (r.account ?? '').toLowerCase().contains(needle) ||
      (r.note ?? '').toLowerCase().contains(needle) ||
      r.raw.toLowerCase().contains(needle);
}

/// Rows that match both the [query] text and the [filters].
List<TxRow> applySearch(
        List<TxRow> rows, String query, SearchFilters filters) =>
    rows.where((r) => matchesQuery(r, query) && filters.matches(r)).toList();
