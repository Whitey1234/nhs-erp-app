import 'package:flutter/material.dart';

import '../../core/app_utils.dart';
import '../../providers/providers.dart';
import '../../widgets/common.dart';

class CategoriesDialog extends StatefulWidget {
  final ProductProvider provider;
  const CategoriesDialog({super.key, required this.provider});
  @override
  State<CategoriesDialog> createState() => _CategoriesDialogState();
}

class _CategoriesDialogState extends State<CategoriesDialog> {
  final _name = TextEditingController();
  bool _busy = false;

  ProductProvider get p => widget.provider;

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  Future<bool> _run(Future<void> Function() f, String ok) async {
    setState(() => _busy = true);
    var success = false;
    try {
      await f();
      success = true;
      if (mounted) showSuccess(context, ok);
    } catch (e) {
      if (mounted) showError(context, friendlyError(e));
    }
    if (mounted) setState(() => _busy = false);
    return success;
  }

  Future<void> _rename(String id, String current) async {
    final c = TextEditingController(text: current);
    final name = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Rename category'),
        content: TextField(controller: c, autofocus: true, decoration: fieldDecoration('Name')),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
          FilledButton(onPressed: () => Navigator.pop(ctx, c.text.trim()), child: const Text('Save')),
        ],
      ),
    );
    c.dispose();
    if (name != null && name.isNotEmpty) await _run(() => p.saveCategory(id: id, name: name), 'Category renamed');
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: p,
      builder: (context, _) => AlertDialog(
        title: const Text('Categories'),
        content: SizedBox(
          width: 420,
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            Row(children: [
              Expanded(child: TextField(controller: _name, decoration: fieldDecoration('New category name'))),
              const SizedBox(width: 8),
              FilledButton(
                onPressed: _busy
                    ? null
                    : () async {
                        final n = _name.text.trim();
                        if (n.isEmpty) return;
                        if (await _run(() => p.saveCategory(name: n), 'Category added')) _name.clear();
                      },
                child: const Text('Add'),
              ),
            ]),
            const SizedBox(height: 12),
            Flexible(
              child: p.categories.isEmpty
                  ? const Padding(padding: EdgeInsets.all(20), child: Text('No categories yet', style: TextStyle(color: Colors.grey)))
                  : ListView(shrinkWrap: true, children: [
                      for (final c in p.categories)
                        ListTile(
                          dense: true,
                          title: Text(c.name),
                          trailing: Row(mainAxisSize: MainAxisSize.min, children: [
                            IconButton(icon: const Icon(Icons.edit_outlined, size: 20), onPressed: _busy ? null : () => _rename(c.id, c.name)),
                            IconButton(
                              icon: const Icon(Icons.delete_outline, size: 20, color: AppColors.danger),
                              onPressed: _busy
                                  ? null
                                  : () async {
                                      if (await confirmDialog(context,
                                          title: 'Delete category?',
                                          message: 'Products in "${c.name}" will become uncategorized.',
                                          confirmLabel: 'Delete',
                                          danger: true)) {
                                        await _run(() => p.deleteCategory(c.id), 'Category deleted');
                                      }
                                    },
                            ),
                          ]),
                        ),
                    ]),
            ),
          ]),
        ),
        actions: [TextButton(onPressed: () => Navigator.pop(context), child: const Text('Close'))],
      ),
    );
  }
}
