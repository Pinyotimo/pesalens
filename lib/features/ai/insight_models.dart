/// Insight types, tones and the immutable card model shown by the UI.
///
/// Keeps Flutter out of the model so the engine and its rules can be tested
/// without a widget tree.

library;

enum InsightKind {
  /// Plain-language "how was this month" narrative.
  summary,

  /// A category has reached or passed its budget.
  overspending,

  /// A month-end projection based on the run rate so far.
  forecast,

  /// A payment that is much larger than that payee's usual amount.
  unusualTransaction,

  /// A recurring charge that looks like a subscription.
  subscription,

  /// A practical M-Pesa fee-saving observation.
  feeTip,
}

enum InsightTone { info, warning, success, danger }

class Insight {
  /// Stable, data-derived key. Dismissal and thumbs use this id, so an
  /// insight keeps its state across reloads and stays matched to the same
  /// row/category/budget.
  final String id;

  final InsightKind kind;
  final String title;
  final String body;

  /// Optional secondary line (e.g. "3 payments · KSh 1,500 total").
  final String? detail;

  /// Optional headline amount (the spend, fee or payment this insight is about).
  final double? amount;

  /// Category or payee the insight is about, when applicable.
  final String? category;

  /// When the insight happened (usually the latest payment or "now").
  final DateTime? date;

  /// Visual severity. Defaults to informational.
  final InsightTone tone;

  /// True when an AI rewrote the text. Local insights are always false.
  final bool aiGenerated;

  const Insight({
    required this.id,
    required this.kind,
    required this.title,
    required this.body,
    this.detail,
    this.amount,
    this.category,
    this.date,
    this.tone = InsightTone.info,
    this.aiGenerated = false,
  });

  Insight copyWith({
    String? title,
    String? body,
    String? detail,
    double? amount,
    String? category,
    DateTime? date,
    InsightTone? tone,
    bool? aiGenerated,
  }) {
    return Insight(
      id: id,
      kind: kind,
      title: title ?? this.title,
      body: body ?? this.body,
      detail: detail ?? this.detail,
      amount: amount ?? this.amount,
      category: category ?? this.category,
      date: date ?? this.date,
      tone: tone ?? this.tone,
      aiGenerated: aiGenerated ?? this.aiGenerated,
    );
  }
}
