import 'package:flutter/material.dart';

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
    final name = TextEditingController();
    var picked = _palette.first;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setLocal) => AlertDialog(
          title: const Text('New tag'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(
                controller: name,
                autofocus: true,
                decoration: const InputDecoration(
                    labelText: 'Name (without the #)', hintText: 'SideHustle'),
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
                child: const Text('Cancel')),
            FilledButton(
                onPressed: () => Navigator.pop(ctx, true),
                child: const Text('Add')),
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
    final controller = TextEditingController(text: current);
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Rename tag'),
        content: TextField(
          controller: controller,
          autofocus: true,
          decoration: const InputDecoration(labelText: 'Name'),
        ),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('Cancel')),
          FilledButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: const Text('Save')),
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
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('Delete "#$name"?'),
        content: const Text(
            'Its transactions keep their history; the tag is removed.'),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('Cancel')),
          FilledButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: const Text('Delete')),
        ],
      ),
    );
    if (ok != true) return;
    await widget.db.deleteTag(id);
    _reload();
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Scaffold(
      appBar: AppBar(title: const Text('Manage Tags')),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: _add,
        icon: const Icon(Icons.add_rounded),
        label: const Text('New tag'),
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
                const SoftCard(
                  child: Text(
                    'Tags group transactions however you like, e.g. #SideHustle '
                    'or #Chama. They stay on this device.',
                    style: TextStyle(fontSize: 13),
                  ),
                ),
                const SizedBox(height: 12),
                if (tags.isEmpty)
                  const SoftCard(
                    child: Padding(
                      padding: EdgeInsets.all(16),
                      child: Text('No tags yet. Create one to get started.'),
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
                                  Text('${t.count} transactions',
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
                SectionHeader('Saved payee rules'),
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
                      const Expanded(
                        child: Text(
                          'Payee rules override tags for matching payees. '
                          'View or edit them here.',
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
