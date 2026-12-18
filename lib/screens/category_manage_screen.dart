import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../data/recipe_store.dart';
import '../models/recipe.dart';

/// 카테고리 추가 / 이름 변경 / 삭제 / 순서 변경
class CategoryManageScreen extends StatelessWidget {
  const CategoryManageScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final store = context.watch<RecipeStore>();
    final categories = store.categories;
    return Scaffold(
      appBar: AppBar(title: const Text('카테고리 관리')),
      body: categories.isEmpty
          ? const Center(child: Text('카테고리가 없어요. + 버튼으로 추가해 보세요.'))
          : ReorderableListView.builder(
              padding: const EdgeInsets.only(bottom: 96),
              itemCount: categories.length,
              onReorder: store.reorderCategories,
              itemBuilder: (context, i) {
                final c = categories[i];
                final count = store.recipesIn(c.id).length;
                return ListTile(
                  key: ValueKey(c.id),
                  leading: const Icon(Icons.drag_handle),
                  title: Text(c.name),
                  subtitle: Text('레시피 $count개'),
                  onTap: () => _rename(context, c),
                  trailing: IconButton(
                    tooltip: '삭제',
                    icon: const Icon(Icons.delete_outline),
                    onPressed: () => _delete(context, c, count),
                  ),
                );
              },
            ),
      floatingActionButton: FloatingActionButton(
        tooltip: '카테고리 추가',
        onPressed: () => addCategoryDialog(context),
        child: const Icon(Icons.add),
      ),
    );
  }

  Future<void> _rename(BuildContext context, RecipeCategory c) async {
    final name = await askCategoryName(context, title: '카테고리 이름 변경', initial: c.name);
    if (name != null && context.mounted) {
      await context.read<RecipeStore>().renameCategory(c, name);
    }
  }

  Future<void> _delete(BuildContext context, RecipeCategory c, int count) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('"${c.name}" 삭제'),
        content: Text(count == 0 ? '이 카테고리를 삭제할까요?' : '이 카테고리의 레시피 $count개는 삭제되지 않고 "미분류"로 옮겨집니다.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('취소')),
          FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('삭제')),
        ],
      ),
    );
    if (ok == true && context.mounted) {
      await context.read<RecipeStore>().deleteCategory(c);
    }
  }
}

/// 새 카테고리를 만들고 돌려준다. 취소하면 null.
Future<RecipeCategory?> addCategoryDialog(BuildContext context) async {
  final name = await askCategoryName(context, title: '새 카테고리');
  if (name == null || !context.mounted) return null;
  return context.read<RecipeStore>().addCategory(name);
}

Future<String?> askCategoryName(
  BuildContext context, {
  required String title,
  String initial = '',
}) {
  final controller = TextEditingController(text: initial);
  return showDialog<String>(
    context: context,
    builder: (ctx) {
      void submit() {
        final v = controller.text.trim();
        if (v.isNotEmpty) Navigator.pop(ctx, v);
      }

      return AlertDialog(
        title: Text(title),
        content: TextField(
          controller: controller,
          autofocus: true,
          decoration: const InputDecoration(hintText: '예) 국/찌개, 반찬, 베이킹'),
          onSubmitted: (_) => submit(),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('취소')),
          FilledButton(onPressed: submit, child: const Text('확인')),
        ],
      );
    },
  );
}
