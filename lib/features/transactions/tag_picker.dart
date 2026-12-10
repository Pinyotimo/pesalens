import 'package:flutter/material.dart';

import '../../core/localization.dart';
import '../../data/database.dart';
import 'tag_store.dart';

/// A tag chip that keeps its colour readable in light and dark themes.
class TagChipView extends StatelessWidget {
  final TagChip tag;
  final double fontSize;

  const TagChipView({super.key, required this.tag, this.fontSize = 11});

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final base = tag.color == 0 ? cs.primary : Color(tag.color);
    // Dark themes need the tag colour lifted so it stays legible on the surface.
    final text = Theme.of(context).brightness == Brightness.dark
        ? Color.lerp(base, Colors.white, 0.35)!
        : base;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2.5),
      decoration: BoxDecoration(
        color: base.withValues(alpha: 0.16),
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: base.withValues(alpha: 0.4)),
      ),
      child: Text(
        tag.label,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: TextStyle(
          fontSize: fontSize,
          fontWeight: FontWeight.w700,
          height: 1.1,
          color: text,
        ),
      ),
    );
  }
}

/// Bottom sheet that attaches/detaches tags for one or more transactions.
///
/// Tapping a tag applies it to every code in [codes] immediately; a new tag
/// can be typed and created from the same sheet. Returns true when something
/// changed so the caller can refresh.
class TagPickerSheet extends StatefulWidget {
  final AppDb db;
  final List<String> codes;
  final String title;

  const TagPickerSheet({
    super.key,
    required this.db,
    required this.codes,
    this.title = 'Tags',
  });

  @override
  State<TagPickerSheet> createState() => _TagPickerSheetState();
}

class _TagPickerSheetState extends State<TagPickerSheet> {
  late List<TagChip> _tags = const [];
  late Set<int> _selected = const {};
  late final TextEditingController _newName = TextEditingController();
  bool _loading = true;
  bool _dirty = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _newName.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    final tags = await widget.db.tagsWithCounts();
    final links = await widget.db.tagLinksForCodes(widget.codes);
    if (!mounted) return;
    final all = widget.codes.toSet();
    final selected = <int>{};
    for (final entry in links.entries) {
      // A checked row means "on every selected transaction": for one code that
      // is its own tag list, for many it is the intersection.
      if (entry.value.containsAll(all)) selected.add(entry.key);
    }
    setState(() {
      _tags = [
        for (final t in tags)
          TagChip(id: t.id, name: t.name, color: t.color, count: t.count),
      ]..sort((a, b) => a.name.compareTo(b.name));
      _selected = selected;
      _loading = false;
    });
  }

  Future<void> _toggle(TagChip tag) async {
    final on = _selected.contains(tag.id);
    try {
      if (on) {
        await widget.db.removeTagFromTransactions(widget.codes, tag.id);
      } else {
        await widget.db.applyTagToTransactions(widget.codes, tag.id);
      }
      if (!mounted) return;
      setState(() {
        if (on) {
          _selected.remove(tag.id);
        } else {
          _selected.add(tag.id);
        }
        _dirty = true;
      });
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            AppStrings.of(context).f('tagpicker.updateError', {'error': '$e'}),
          ),
        ),
      );
    }
  }

  Future<void> _create() async {
    final name = _newName.text.trim();
    if (name.isEmpty) return;
    try {
      TagChip chip;
      final existing = _tags.where(
        (t) => t.name.toLowerCase() == name.toLowerCase(),
      );
      if (existing.isNotEmpty) {
        chip = existing.first;
      } else {
        final color = kTagPalette[_tags.length % kTagPalette.length];
        final id = await widget.db.addTag(name, color);
        chip = TagChip(id: id, name: name, color: color);
        if (!mounted) return;
        setState(() {
          _tags.add(chip);
          _tags.sort((a, b) => a.name.compareTo(b.name));
        });
      }
      _newName.clear();
      await widget.db.applyTagToTransactions(widget.codes, chip.id);
      if (!mounted) return;
      setState(() {
        _selected.add(chip.id);
        _dirty = true;
      });
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            AppStrings.of(context).f('tagpicker.createError', {'error': '$e'}),
          ),
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final s = AppStrings.of(context);
    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(widget.title,
                      style: Theme.of(context).textTheme.titleLarge),
                ),
                TextButton(
                  onPressed: () => Navigator.pop(context, _dirty),
                  child: Text(s.t('tagpicker.done')),
                ),
              ],
            ),
            const SizedBox(height: 8),
            Row(
              children: [
                Expanded(
                  child: TextField(
                    controller: _newName,
                    textCapitalization: TextCapitalization.sentences,
                    decoration: InputDecoration(
                      hintText: s.t('tagpicker.newHint'),
                      isDense: true,
                      border: OutlineInputBorder(),
                    ),
                    onSubmitted: (_) => _create(),
                  ),
                ),
                const SizedBox(width: 8),
                FilledButton(
                  onPressed: _create,
                  child: Text(s.t('tagpicker.create')),
                ),
              ],
            ),
            const SizedBox(height: 12),
            if (_loading)
              const LinearProgressIndicator()
            else if (_tags.isEmpty)
              Text(
                s.t('tagpicker.empty'),
                style: TextStyle(color: cs.onSurfaceVariant),
              )
            else
              SizedBox(
                height: 260,
                child: ListView.builder(
                  itemCount: _tags.length,
                  itemBuilder: (_, i) => _TagRow(
                    tag: _tags[i],
                    selected: _selected.contains(_tags[i].id),
                    onTap: () => _toggle(_tags[i]),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class _TagRow extends StatelessWidget {
  final TagChip tag;
  final bool selected;
  final VoidCallback onTap;

  const _TagRow({
    required this.tag,
    required this.selected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final base = tag.color == 0 ? cs.primary : Color(tag.color);
    return InkWell(
      key: ValueKey('tag-${tag.id}'),
      onTap: onTap,
      borderRadius: BorderRadius.circular(12),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 8),
        child: Row(
          children: [
            Icon(
              selected
                  ? Icons.check_circle_rounded
                  : Icons.check_box_outline_blank_rounded,
              size: 22,
              color: selected ? cs.primary : cs.outline,
            ),
            const SizedBox(width: 12),
            Container(
              width: 10,
              height: 10,
              decoration: BoxDecoration(color: base, shape: BoxShape.circle),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Text('#${tag.name}',
                  style: const TextStyle(fontWeight: FontWeight.w600)),
            ),
            Text('${tag.count}',
                style: TextStyle(fontSize: 12, color: cs.onSurfaceVariant)),
          ],
        ),
      ),
    );
  }
}
