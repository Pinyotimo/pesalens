import 'package:flutter/material.dart';

import '../../core/localization.dart';
import '../../core/widgets.dart';
import '../../data/database.dart';
import '../rules/rules_screen.dart';

const _palette = <int>[
  0xFF2F6FED,
  0xFFE4572E,
  0xFF2A9D8F,
  0xFF8E5CF5,
  0xFFB7791F,
];

class TagsScreen extends StatefulWidget {
  final AppDb db;
  const TagsScreen({super.key, required this.db});

  @override
  State<TagsScreen> createState() => _TagsScreenState();
}

class _TagsScreenState extends State<TagsScreen> {
  late Future<List<TagItem>> _future = _load();

  Future<List<TagItem>> _load() => widget.db.tagsWithCounts();

  void _reload() => setState(() => _future = _load());

  Future<void> _add() async {
    final s = AppStrings.of(context);
    final name = TextEditingController();
    var picked = _palette.first;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setLocal) => AlertDialog(
          title: Text(s.t('tags.newTag')),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(
                controller: name,
                autofocus: true,
                decoration: InputDecoration(
                    labelText: s.t('tags.nameLabel'),
                    hintText: s.t('tags.nameHint')),
              ),
              const SizedBox(height: 18),
              Wrap(
                spacing: 12,
                children: [
                  for (final c in _palette)
                    GestureDetector(
                      onTap: () => setLocal(() => picked = c),
                      child: Container(
                        width: 34,
                        height: 34,
                        decoration: BoxDecoration(
                          color: Color(c),
                          shape: BoxShape.circle,
                          border: Border.all(
                            color:
                                picked == c ? Colors.black : Colors.transparent,
                            width: 2.5,
                          ),
                        ),
                      ),
                    ),
                ],
              ),
            ],
          ),
          actions: [
            TextButton(
                onPressed: () => Navigator.pop(ctx, false),
                child: Text(s.t('tags.cancel'))),
            FilledButton(
                onPressed: () => Navigator.pop(ctx, true),
                child: Text(s.t('tags.add'))),
          ],
        ),
      ),
    );
    if (confirmed != true) return;
    final trimmed = name.text.trim();
    if (trimmed.isEmpty) return;
    await widget.db.addTag(trimmed, picked);
    _reload();
  }

  Future<void> _rename(int id, String current) async {
    final s = AppStrings.of(context);
    final controller = TextEditingController(text: current);
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(s.t('tags.renameTitle')),
        content: TextField(
          controller: controller,
          autofocus: true,
          decoration: InputDecoration(labelText: s.t('tags.renameLabel')),
        ),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: Text(s.t('tags.cancel'))),
          FilledButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: Text(s.t('tags.save'))),
        ],
      ),
    );
    if (ok != true) return;
    final trimmed = controller.text.trim();
    if (trimmed.isEmpty || trimmed == current) return;
    await widget.db.renameTag(id, trimmed);
    _reload();
  }

  Future<void> _delete(int id, String name) async {
    final s = AppStrings.of(context);
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(s.f('tags.deleteTitle', {'name': name})),
        content: Text(s.t('tags.deleteBody')),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: Text(s.t('tags.cancel'))),
          FilledButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: Text(s.t('tags.delete'))),
        ],
      ),
    );
    if (ok != true) return;
    await widget.db.deleteTag(id);
    _reload();
  }

  @override
  Widget build(BuildContext context) {
    final s = AppStrings.of(context);
    final cs = Theme.of(context).colorScheme;
    return Scaffold(
      appBar: AppBar(title: Text(s.t('tags.title'))),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: _add,
        icon: const Icon(Icons.add_rounded),
        label: Text(s.t('tags.newTag')),
      ),
      body: ContentWidth(
        child: FutureBuilder<List<TagItem>>(
          future: _future,
          builder: (_, snap) {
            if (!snap.hasData) {
              return const Center(child: CircularProgressIndicator());
            }
            final tags = snap.data!;
            return ListView(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 110),
              children: [
                SoftCard(
                  child: Text(
                    s.t('tags.info'),
                    style: TextStyle(fontSize: 13),
                  ),
                ),
                const SizedBox(height: 12),
                if (tags.isEmpty)
                  SoftCard(
                    child: Padding(
                      padding: EdgeInsets.all(16),
                      child: Text(s.t('tags.empty')),
                    ),
                  )
                else
                  for (final t in tags)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 8),
                      child: SoftCard(
                        child: Row(
                          children: [
                            CircleAvatar(
                              radius: 14,
                              backgroundColor:
                                  Color(t.color).withValues(alpha: 0.18),
                              child: Icon(Icons.label_rounded,
                                  size: 16, color: Color(t.color)),
                            ),
                            const SizedBox(width: 12),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    '#${t.name}',
                                    style: const TextStyle(
                                        fontWeight: FontWeight.w600),
                                  ),
                                  Text(s.f('tags.count', {'n': '${t.count}'}),
                                      style: TextStyle(
                                          fontSize: 12,
                                          color: cs.onSurfaceVariant)),
                                ],
                              ),
                            ),
                            IconButton(
                              icon: const Icon(Icons.edit_outlined, size: 20),
                              onPressed: () => _rename(t.id, t.name),
                            ),
                            IconButton(
                              icon: const Icon(Icons.delete_outline_rounded,
                                  size: 20),
                              onPressed: () => _delete(t.id, t.name),
                            ),
                          ],
                        ),
                      ),
                    ),
                const SizedBox(height: 16),
                SectionHeader(s.t('tags.rules')),
                const SizedBox(height: 8),
                SoftCard(
                  onTap: () => Navigator.push(
                      context,
                      MaterialPageRoute(
                          builder: (_) => RulesScreen(db: widget.db))),
                  child: Row(
                    children: [
                      const Icon(Icons.tune_rounded),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Text(
                          s.t('tags.rulesBody'),
                          style: TextStyle(fontSize: 13),
                        ),
                      ),
                      const Icon(Icons.chevron_right_rounded),
                    ],
                  ),
                ),
              ],
            );
          },
        ),
      ),
    );
  }
}
