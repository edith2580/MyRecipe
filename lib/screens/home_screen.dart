import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../data/recipe_store.dart';
import '../models/recipe.dart';
import '../widgets/recipe_card.dart';
import 'backup_screen.dart';
import 'category_manage_screen.dart';
import 'recipe_detail_screen.dart';
import 'recipe_edit_screen.dart';

/// 메인 화면: 상단 탭으로 카테고리를 고르고 해당 카테고리의 레시피 목록을 본다.
class HomeScreen extends StatelessWidget {
  const HomeScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final store = context.watch<RecipeStore>();
    final categories = store.categories;
    final showUncategorized = store.hasUncategorized;

    // 탭 구성: 전체 + 카테고리들 (+ 미분류)
    final tabs = <_TabInfo>[
      const _TabInfo('전체', all: true),
      for (final c in categories) _TabInfo(c.name, categoryId: c.id),
      if (showUncategorized) const _TabInfo('미분류'),
    ];

    return DefaultTabController(
      // 카테고리가 바뀌면 탭 컨트롤러를 새로 만든다.
      key: ValueKey(tabs.map((t) => '${t.all}:${t.categoryId}').join(',')),
      length: tabs.length,
      child: Builder(
        builder: (context) {
          return Scaffold(
            appBar: AppBar(
              title: const Text('나만의 레시피'),
              actions: [
                IconButton(
                  tooltip: '검색',
                  icon: const Icon(Icons.search),
                  onPressed: () => showSearch(context: context, delegate: _RecipeSearch(store)),
                ),
                PopupMenuButton<String>(
                  onSelected: (v) {
                    final page = switch (v) {
                      'category' => const CategoryManageScreen(),
                      _ => const BackupScreen(),
                    };
                    Navigator.of(context).push(MaterialPageRoute(builder: (_) => page));
                  },
                  itemBuilder: (_) => const [
                    PopupMenuItem(
                      value: 'category',
                      child: ListTile(leading: Icon(Icons.label_outline), title: Text('카테고리 관리')),
                    ),
                    PopupMenuItem(
                      value: 'backup',
                      child: ListTile(
                        leading: Icon(Icons.cloud_sync_outlined),
                        title: Text('백업 / 복원'),
                      ),
                    ),
                  ],
                ),
              ],
              bottom: TabBar(
                isScrollable: true,
                tabAlignment: TabAlignment.start,
                tabs: [for (final t in tabs) Tab(text: '${t.label} ${_countFor(store, t)}')],
              ),
            ),
            body: TabBarView(
              children: [
                for (final t in tabs)
                  _RecipeList(
                    recipes: t.all ? store.recipes : store.recipesIn(t.categoryId),
                    showCategory: t.all,
                  ),
              ],
            ),
            floatingActionButton: FloatingActionButton.extended(
              icon: const Icon(Icons.add),
              label: const Text('레시피 추가'),
              onPressed: () {
                final index = DefaultTabController.of(context).index;
                final tab = tabs[index];
                Navigator.of(context).push(
                  MaterialPageRoute(
                    builder: (_) => RecipeEditScreen(initialCategoryId: tab.categoryId),
                  ),
                );
              },
            ),
          );
        },
      ),
    );
  }

  static int _countFor(RecipeStore store, _TabInfo t) =>
      t.all ? store.recipes.length : store.recipesIn(t.categoryId).length;
}

class _TabInfo {
  const _TabInfo(this.label, {this.categoryId, this.all = false});

  final String label;
  final int? categoryId;
  final bool all;
}

class _RecipeList extends StatelessWidget {
  const _RecipeList({required this.recipes, required this.showCategory});

  final List<Recipe> recipes;
  final bool showCategory;

  @override
  Widget build(BuildContext context) {
    if (recipes.isEmpty) {
      return Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.menu_book_outlined, size: 64, color: Theme.of(context).colorScheme.outline),
            const SizedBox(height: 12),
            const Text('아직 레시피가 없어요.\n아래 [레시피 추가] 버튼으로 시작해 보세요.', textAlign: TextAlign.center),
          ],
        ),
      );
    }
    final store = context.read<RecipeStore>();
    return ListView.builder(
      padding: const EdgeInsets.fromLTRB(12, 8, 12, 96),
      itemCount: recipes.length,
      itemBuilder: (context, i) {
        final r = recipes[i];
        return RecipeCard(
          recipe: r,
          categoryName: showCategory ? store.categoryById(r.categoryId)?.name : null,
          onTap: () => openRecipe(context, r),
        );
      },
    );
  }
}

void openRecipe(BuildContext context, Recipe r) {
  Navigator.of(
    context,
  ).push(MaterialPageRoute(builder: (_) => RecipeDetailScreen(recipeId: r.id!)));
}

class _RecipeSearch extends SearchDelegate<void> {
  _RecipeSearch(this.store) : super(searchFieldLabel: '요리 이름, 재료로 검색');

  final RecipeStore store;

  @override
  List<Widget> buildActions(BuildContext context) => [
    if (query.isNotEmpty) IconButton(icon: const Icon(Icons.clear), onPressed: () => query = ''),
  ];

  @override
  Widget buildLeading(BuildContext context) =>
      IconButton(icon: const BackButtonIcon(), onPressed: () => close(context, null));

  @override
  Widget buildResults(BuildContext context) => _results(context);

  @override
  Widget buildSuggestions(BuildContext context) => _results(context);

  Widget _results(BuildContext context) {
    final results = store.search(query);
    if (results.isEmpty) return const Center(child: Text('검색 결과가 없어요.'));
    return ListView.builder(
      padding: const EdgeInsets.all(12),
      itemCount: results.length,
      itemBuilder: (context, i) => RecipeCard(
        recipe: results[i],
        categoryName: store.categoryById(results[i].categoryId)?.name,
        onTap: () => openRecipe(context, results[i]),
      ),
    );
  }
}
