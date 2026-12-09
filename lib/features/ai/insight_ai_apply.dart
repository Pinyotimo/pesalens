import 'insight_ai.dart';
import 'insight_models.dart';

/// Applies an [InsightAiResponse] to locally computed insights.
///
/// The LLM never adds, removes or re-ranks insights: it can only replace the
/// body text of an insight (or the monthly summary) and is marked
/// [Insight.aiGenerated]. Insights without wording stay exactly as the local
/// engine produced them, so a partial or degraded answer cannot hide local
/// rules. The id is the stable key used by dismissal, reactions and the
/// "what is sent" preview.
List<Insight> applyAiRewrites(
  List<Insight> local,
  InsightAiResponse response,
) {
  final summary = response.summary?.trim();

  return [
    for (final insight in local)
      _apply(insight, response.wording[insight.id], summary),
  ];
}

Insight _apply(Insight insight, String? wording, String? summary) {
  final aiSummary =
      insight.kind == InsightKind.summary ? summary?.trim() : null;
  final text = (aiSummary != null && aiSummary.isNotEmpty)
      ? aiSummary
      : (wording?.trim().isNotEmpty ?? false)
          ? wording!.trim()
          : null;

  if (text == null) return insight;
  return insight.copyWith(body: text, aiGenerated: true);
}

/// True when at least one visible insight carries AI-generated wording.
bool hasAiGenerated(List<Insight> insights) =>
    insights.any((insight) => insight.aiGenerated);
