import 'package:flutter/material.dart';
import '../../core/categories.dart';
import '../../core/localization.dart';
import '../../core/widgets.dart';
import '../../data/database.dart';

/// Asks for a category name. Returns the trimmed name or null if cancelled.
Future<String?> promptCategoryName(BuildContext context,
    {String? initial, String? title}) {
  final s = AppStrings.of(context);
  final ctrl = TextEditingController(text: initial);
  return showDialog<String>(
    context: context,
    builder: (_) => AlertDialog(
      title: Text(title ?? s.t('category.newCategory')),
      content: TextField(
        controller: ctrl,
        autofocus: true,
        maxLength: 40,
        textCapitalization: TextCapitalization.words,
        decoration: InputDecoration(hintText: s.t('category.nameHint')),
        onSubmitted: (v) => Navigator.pop(context, v.trim()),
      ),
      actions: [
        TextButton(
            onPressed: () => Navigator.pop(context),
            child: Text(s.t('category.cancel'))),
        FilledButton(
            onPressed: () => Navigator.pop(context, ctrl.text.trim()),
            child: Text(s.t('category.save'))),
      ],
    ),
  );
}

/// Creates a category via the dialog; shows a message if the name is invalid.
Future<String?> createCategoryFlow(BuildContext context, AppDb db) async {
  final messenger = ScaffoldMessenger.of(context);
  final s = AppStrings.of(context);
  final raw = await promptCategoryName(context);
  if (raw == null || raw.isEmpty) return null;
  final name = await db.addCategory(raw);
  if (name == null) {
    messenger.showSnackBar(
        SnackBar(content: Text(s.f('category.duplicateError', {'name': raw}))));
  }
  return name;
}

class CategoryChoice {
  final String category;
  final bool applyToPayee;
  const CategoryChoice(this.category, this.applyToPayee);
}

/// Bottom sheet to pick a category, or create a new one on the spot.
Future<CategoryChoice?> pickCategory(BuildContext context, AppDb db,
    {required String title, String? current, bool canApplyToPayee = true}) {
  return showModalBottomSheet<CategoryChoice>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    constraints: const BoxConstraints(maxWidth: 560),
    builder: (_) => _Picker(
        db: db,
        title: title,
        current: current,
        canApplyToPayee: canApplyToPayee),
  );
}

class _Picker extends StatefulWidget {
  final AppDb db;
  final String title;
  final String? current;
  final bool canApplyToPayee;
  const _Picker(
      {required this.db,
      required this.title,
      required this.current,
      required this.canApplyToPayee});

  @override
  State<_Picker> createState() => _PickerState();
}

class _PickerState extends State<_Picker> {
  late Future<List<String>> _cats;
  bool _all = true;

  @override
  void initState() {
    super.initState();
    _cats = widget.db.allCategories();
  }

  Future<void> _new() async {
    final name = await createCategoryFlow(context, widget.db);
    if (name != null && mounted) {
      Navigator.pop(context, CategoryChoice(name, _all));
    }
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final s = AppStrings.of(context);
    return DraggableScrollableSheet(
      expand: false,
      initialChildSize: 0.75,
      minChildSize: 0.4,
      maxChildSize: 0.95,
      builder: (_, scroll) => Column(children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 0, 20, 8),
          child: Row(children: [
            Expanded(
              child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(widget.title,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: Theme.of(context).textTheme.titleLarge),
                    Text(s.t('category.chooseCategory'),
                        style: TextStyle(color: cs.onSurfaceVariant)),
                  ]),
            ),
            FilledButton.tonalIcon(
              onPressed: _new,
              icon: const Icon(Icons.add_rounded),
              label: Text(s.t('category.new')),
            ),
          ]),
        ),
        if (widget.canApplyToPayee)
          SwitchListTile(
            value: _all,
            onChanged: (v) => setState(() => _all = v),
            title: Text(s.t('category.applyToPayee')),
            subtitle: Text(s.t('category.applyHint')),
            contentPadding: const EdgeInsets.symmetric(horizontal: 20),
          ),
        const Divider(),
        Expanded(
          child: FutureBuilder<List<String>>(
            future: _cats,
            builder: (_, snap) {
              if (!snap.hasData) {
                return const Center(child: CircularProgressIndicator());
              }
              final cats = snap.data!;
              return ListView.builder(
                controller: scroll,
                itemCount: cats.length,
                itemBuilder: (_, i) {
                  final c = cats[i];
                  final sel = c == widget.current;
                  return ListTile(
                    leading: IconBadge(
                        icon: categoryIcon(c),
                        color: categoryColor(c),
                        size: 38),
                    title: Text(c,
                        style: TextStyle(
                            fontWeight: sel ? FontWeight.w700 : null)),
                    trailing: sel
                        ? Icon(Icons.check_circle_rounded, color: cs.primary)
                        : null,
                    onTap: () =>
                        Navigator.pop(context, CategoryChoice(c, _all)),
                  );
                },
              );
            },
          ),
        ),
      ]),
    );
  }
}

/// Full page to add, rename and delete custom categories.
class CategoriesScreen extends StatefulWidget {
  final AppDb db;
  const CategoriesScreen({super.key, required this.db});

  @override
  State<CategoriesScreen> createState() => _CategoriesScreenState();
}

class _CategoriesScreenState extends State<CategoriesScreen> {
  late Future<(List<String>, Set<String>)> _future = _load();

  Future<(List<String>, Set<String>)> _load() async =>
      (await widget.db.allCategories(), await widget.db.customCategoryNames());

  void _reload() => setState(() {
        _future = _load();
      });

  Future<void> _add() async {
    if (await createCategoryFlow(context, widget.db) != null) {
      _reload();
    }
  }

  Future<void> _rename(String old) async {
    final messenger = ScaffoldMessenger.of(context);
    final s = AppStrings.of(context);
    final n = await promptCategoryName(context,
        initial: old, title: s.t('category.renameCategory'));
    if (n == null || n.isEmpty || n == old) {
      return;
    }
    final ok = await widget.db.renameCategory(old, n);
    if (!ok) {
      messenger.showSnackBar(
          SnackBar(content: Text(s.f('category.renameError', {'name': n}))));
    }
    _reload();
  }

  Future<void> _delete(String name) async {
    final s = AppStrings.of(context);
    final ok = await confirm(context,
        title: s.f('category.deleteTitle', {'name': name}),
        message: s.t('category.deleteBody'));
    if (!ok) {
      return;
    }
    await widget.db.deleteCategory(name);
    _reload();
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final s = AppStrings.of(context);
    return Scaffold(
      appBar: AppBar(title: Text(s.t('categories.title'))),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: _add,
        icon: const Icon(Icons.add_rounded),
        label: Text(s.t('categories.newCategory')),
      ),
      body: ContentWidth(
        maxWidth: 640,
        child: FutureBuilder<(List<String>, Set<String>)>(
          future: _future,
          builder: (_, snap) {
            if (!snap.hasData) {
              return const Center(child: CircularProgressIndicator());
            }
            final (cats, custom) = snap.data!;
            return ListView.builder(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 96),
              itemCount: cats.length,
              itemBuilder: (_, i) {
                final c = cats[i];
                final isCustom = custom.contains(c);
                return FadeSlideIn(
                  index: i,
                  child: Padding(
                    padding: const EdgeInsets.only(bottom: 8),
                    child: SoftCard(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 12, vertical: 8),
                      child: Row(children: [
                        IconBadge(
                            icon: categoryIcon(c),
                            color: categoryColor(c),
                            size: 40),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(c,
                                    style: const TextStyle(
                                        fontWeight: FontWeight.w600)),
                                Text(
                                    isCustom
                                        ? s.t('categories.custom')
                                        : s.t('categories.builtIn'),
                                    style: TextStyle(
                                        fontSize: 12,
                                        color: cs.onSurfaceVariant)),
                              ]),
                        ),
                        if (isCustom) ...[
                          IconButton(
                              tooltip: s.t('categories.renameTooltip'),
                              icon: const Icon(Icons.edit_rounded),
                              onPressed: () => _rename(c)),
                          IconButton(
                              tooltip: s.t('categories.deleteTooltip'),
                              icon: Icon(Icons.delete_outline_rounded,
                                  color: cs.error),
                              onPressed: () => _delete(c)),
                        ] else
                          Icon(Icons.lock_outline_rounded,
                              size: 18, color: cs.outline),
                      ]),
                    ),
                  ),
                );
              },
            );
          },
        ),
      ),
    );
  }
}
