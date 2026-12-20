import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../core/models.dart';
import '../core/session.dart';
import '../core/widgets.dart';

class CategoriesScreen extends StatefulWidget {
  const CategoriesScreen({super.key});

  @override
  State<CategoriesScreen> createState() => _CategoriesScreenState();
}

class _CategoriesScreenState extends State<CategoriesScreen> {
  List<Category> categories = [];
  String error = '';
  Category? category;
  final name = TextEditingController();
  final pointsPerItem = TextEditingController();
  final categoryName = TextEditingController();
  final groupByOther = TextEditingController();
  String groupBySelection = '';

  @override
  void initState() {
    super.initState();
    load();
  }

  Future<void> load() async {
    try {
      final api = context.read<Session>().api;
      final data = await api.request('/categories/?page_size=100');
      final list = ((data['results'] ?? data) as List<dynamic>)
          .map((e) => Category.fromJson(e as Map<String, dynamic>))
          .toList();
      setState(() {
        categories = list;
        category ??= list.isNotEmpty ? list.first : null;
      });
    } catch (e) {
      setState(() => error = e.toString());
    }
  }

  Future<void> add() async {
    final points = int.tryParse(pointsPerItem.text);
    if (category == null || name.text.trim().isEmpty || points == null || points < 0) {
      setState(() => error = 'Choose a category and enter an item name and valid points.');
      return;
    }
    try {
      final api = context.read<Session>().api;
      await api.request(
        '/item-types/',
        method: 'POST',
        body: {
          'category': category!.id,
          'name': name.text.trim(),
          'points_per_item': points,
        },
      );
      name.clear();
      await load();
    } catch (e) {
      setState(() => error = e.toString());
    }
  }

  Future<void> addCategory() async {
    if (categoryName.text.trim().isEmpty ||
        groupBySelection.isEmpty ||
        (groupBySelection == 'OTHER' && groupByOther.text.trim().isEmpty)) {
      setState(() => error = 'Enter a category name and choose exactly one grouping.');
      return;
    }
    try {
      final api = context.read<Session>().api;
      await api.request(
        '/categories/',
        method: 'POST',
        body: {
          'name': categoryName.text.trim(),
          'group_by': groupBySelection,
          'group_by_other':
              groupBySelection == 'OTHER' ? groupByOther.text.trim() : '',
        },
      );
      categoryName.clear();
      groupByOther.clear();
      setState(() {
        groupBySelection = '';
        error = '';
      });
      await load();
    } catch (e) {
      setState(() => error = e.toString());
    }
  }

  @override
  void dispose() {
    name.dispose();
    pointsPerItem.dispose();
    categoryName.dispose();
    groupByOther.dispose();
    super.dispose();
  }

  Future<void> toggle(ItemType t) async {
    if (t.isActive) {
      final ok = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: const Text('Disable item type?'),
          content: Text(
            '${t.name} will stop earning rewards until re-enabled.',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: const Text('Disable'),
            ),
          ],
        ),
      );
      if (ok != true || !mounted) return;
    }
    try {
      final api = context.read<Session>().api;
      await api.request(
        '/item-types/${t.id}/',
        method: 'PATCH',
        body: {'is_active': !t.isActive},
      );
      await load();
    } catch (e) {
      setState(() => error = e.toString());
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Categories & item types')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          if (error.isNotEmpty) ErrorBanner(message: error),
          toneCard(
            tone: 0,
            child: Padding(
              padding: const EdgeInsets.all(14),
              child: Column(
                children: [
                  TextField(
                    controller: categoryName,
                    decoration: const InputDecoration(labelText: 'Category name'),
                  ),
                  const SizedBox(height: 10),
                  DropdownButtonFormField<String>(
                    key: ValueKey(groupBySelection),
                    initialValue: groupBySelection.isEmpty ? null : groupBySelection,
                    decoration: const InputDecoration(
                      labelText: 'Group values by (choose one)',
                    ),
                    items: const [
                      DropdownMenuItem(value: 'TYPE', child: Text('Type')),
                      DropdownMenuItem(value: 'BRAND', child: Text('Brand')),
                      DropdownMenuItem(value: 'SIZE', child: Text('Size')),
                      DropdownMenuItem(value: 'MODEL', child: Text('Model')),
                      DropdownMenuItem(value: 'MATERIAL', child: Text('Material')),
                      DropdownMenuItem(value: 'OTHER', child: Text('Other')),
                    ],
                    onChanged: (value) => setState(
                      () => groupBySelection = value ?? '',
                    ),
                  ),
                  if (groupBySelection == 'OTHER') ...[
                    const SizedBox(height: 10),
                    TextField(
                      controller: groupByOther,
                      decoration: const InputDecoration(
                        labelText: 'Describe the grouping',
                      ),
                    ),
                  ],
                  const SizedBox(height: 10),
                  SizedBox(
                    width: double.infinity,
                    child: ElevatedButton(
                      onPressed: addCategory,
                      child: const Text('Add category'),
                    ),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 12),
          toneCard(
            tone: 1,
            child: Padding(
              padding: const EdgeInsets.all(14),
              child: Column(
                children: [
                  DropdownButtonFormField<Category>(
                    initialValue: category,
                    decoration: const InputDecoration(labelText: 'Category'),
                    items: categories
                        .map(
                          (c) =>
                              DropdownMenuItem(value: c, child: Text(c.name)),
                        )
                        .toList(),
                    onChanged: (c) => setState(() => category = c),
                  ),
                  const SizedBox(height: 10),
                  TextField(
                    controller: name,
                    decoration: const InputDecoration(labelText: 'Type name'),
                  ),
                  const SizedBox(height: 10),
                  TextField(
                    controller: pointsPerItem,
                    keyboardType: TextInputType.number,
                    decoration: const InputDecoration(
                      labelText: 'Points per item (required)',
                    ),
                  ),
                  const SizedBox(height: 10),
                  SizedBox(
                    width: double.infinity,
                    child: ElevatedButton(
                      onPressed: add,
                      child: const Text('Add item type'),
                    ),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 16),
          ...categories.asMap().entries.map((entry) {
            final index = entry.key;
            final c = entry.value;
            return toneCard(
              tone: index,
              margin: const EdgeInsets.only(bottom: 10),
              child: ExpansionTile(
                shape: const Border(),
                collapsedShape: const Border(),
                tilePadding: const EdgeInsets.symmetric(horizontal: 14),
                childrenPadding: const EdgeInsets.fromLTRB(14, 0, 14, 8),
                iconColor: kBrandDark,
                collapsedIconColor: kBrandDark,
                title: Text(
                  c.name,
                  style: const TextStyle(
                    fontWeight: FontWeight.w700,
                    fontSize: 15,
                  ),
                ),
                subtitle: Text(
                  'Values grouped by ${c.groupBy == 'OTHER' ? c.groupByOther : c.groupBy.toLowerCase()} · ${c.types.length} item type${c.types.length == 1 ? '' : 's'}',
                  style: const TextStyle(color: kMuted, fontSize: 13),
                ),
                children: c.types.isEmpty
                    ? const [
                        Align(
                          alignment: Alignment.centerLeft,
                          child: Padding(
                            padding: EdgeInsets.symmetric(vertical: 8),
                            child: Text(
                              'No item types yet.',
                              style: TextStyle(color: kMuted),
                            ),
                          ),
                        ),
                      ]
                    : c.types.map(
                        (t) => ListTile(
                          dense: true,
                          contentPadding: EdgeInsets.zero,
                          title: Text(t.name),
                          subtitle: Text(
                            '${formatPoints(t.pointsPerItem)} pts / item',
                          ),
                          trailing: TextButton(
                            onPressed: () => toggle(t),
                            child: Text(t.isActive ? 'Disable' : 'Enable'),
                          ),
                        ),
                      ).toList(),
              ),
            );
          }),
        ],
      ),
    );
  }
}
