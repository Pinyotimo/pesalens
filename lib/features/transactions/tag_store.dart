import 'package:drift/drift.dart';
import 'package:flutter/foundation.dart';

import '../../data/database.dart';

/// A tag ready to render as a chip or pick from a list.
@immutable
class TagChip {
  const TagChip({
    required this.id,
    required this.name,
    required this.color,
    this.count = 0,
  });

  final int id;
  final String name;

  /// ARGB from [Tags.color]; 0 means "use the theme's primary colour".
  final int color;

  /// How many transactions carry the tag (0 when the count is unknown).
  final int count;

  String get label => '#$name';
}

/// Colours handed to newly created tags.
const List<int> kTagPalette = <int>[
  0xFF2F6FED,
  0xFFE4572E,
  0xFF2A9D8F,
  0xFF8E5CF5,
  0xFFB7791F,
  0xFFD81B60,
];

/// The join queries the transaction list and details screen need on top of the
/// [AppDb] helpers that already exist ([AppDb.addTagToTransaction],
/// [AppDb.removeTagFromTransaction], [AppDb.tagsWithCounts]).
///
/// They live here so the generated Drift schema is never edited by the feature.
extension TagQueries on AppDb {
  /// Tags on [code], alphabetical.
  Future<List<TagChip>> tagsForTransaction(String code) async {
    final links = await (select(transactionTags)
          ..where((t) => t.code.equals(code)))
        .get();
    if (links.isEmpty) return const [];
    final ids = links.map((l) => l.tagId).toSet().toList()..sort();
    final rows = await (select(tags)..where((t) => t.id.isIn(ids))).get();
    final byId = {
      for (final t in rows)
        t.id: TagChip(id: t.id, name: t.name, color: t.color),
    };
    final out = [for (final l in links) byId[l.tagId]!];
    out.sort((a, b) => a.name.compareTo(b.name));
    return out;
  }

  /// Tags for each of [codes], keyed by transaction code. Codes without a tag
  /// map to an empty list, so callers can look up every row in one go.
  Future<Map<String, List<TagChip>>> tagsByCode(List<String> codes) async {
    final unique = codes.toSet().toList()..sort();
    if (unique.isEmpty) return const {};
    final links = await (select(transactionTags)
          ..where((t) => t.code.isIn(unique)))
        .get();
    final out = <String, List<TagChip>>{
      for (final c in unique) c: <TagChip>[],
    };
    if (links.isEmpty) return out;
    final ids = links.map((l) => l.tagId).toSet().toList()..sort();
    final rows = await (select(tags)..where((t) => t.id.isIn(ids))).get();
    final byId = {
      for (final t in rows)
        t.id: TagChip(id: t.id, name: t.name, color: t.color),
    };
    for (final l in links) {
      final chip = byId[l.tagId];
      if (chip != null) out[l.code]!.add(chip);
    }
    for (final list in out.values) {
      list.sort((a, b) => a.name.compareTo(b.name));
    }
    return out;
  }

  /// Which codes carry each tag, for the picker's checked state.
  Future<Map<int, Set<String>>> tagLinksForCodes(List<String> codes) async {
    final unique = codes.toSet().toList()..sort();
    if (unique.isEmpty) return const {};
    final links = await (select(transactionTags)
          ..where((t) => t.code.isIn(unique)))
        .get();
    final out = <int, Set<String>>{};
    for (final l in links) {
      out.putIfAbsent(l.tagId, () => <String>{}).add(l.code);
    }
    return out;
  }

  /// Transactions carrying [tagId], newest first.
  Future<List<TxRow>> transactionsWithTag(int tagId) async {
    final links = await (select(transactionTags)
          ..where((t) => t.tagId.equals(tagId)))
        .get();
    if (links.isEmpty) return const [];
    final codes = links.map((l) => l.code).toSet().toList()..sort();
    final rows =
        await (select(transactions)..where((t) => t.code.isIn(codes))).get();
    rows.sort((a, b) => b.timestamp.compareTo(a.timestamp));
    return rows;
  }

  /// Attaches [tagId] to every unique code. Returns how many codes were touched.
  Future<int> applyTagToTransactions(List<String> codes, int tagId) =>
      transaction(() async {
        final unique = codes.toSet();
        for (final code in unique) {
          await addTagToTransaction(code, tagId);
        }
        return unique.length;
      });

  /// Detaches [tagId] from every unique code that has it. Returns how many
  /// links were removed.
  Future<int> removeTagFromTransactions(List<String> codes, int tagId) async {
    var removed = 0;
    for (final code in codes.toSet()) {
      final links = await (select(transactionTags)
            ..where((t) => t.code.equals(code) & t.tagId.equals(tagId)))
          .get();
      if (links.isEmpty) continue;
      await removeTagFromTransaction(code, tagId);
      removed++;
    }
    return removed;
  }
}
