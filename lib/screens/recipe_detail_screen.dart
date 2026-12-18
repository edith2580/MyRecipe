import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../data/recipe_store.dart';
import '../models/recipe.dart';
import '../services/image_storage.dart';
import '../services/pdf_service.dart';
import '../widgets/recipe_card.dart';
import 'recipe_edit_screen.dart';

class RecipeDetailScreen extends StatefulWidget {
  const RecipeDetailScreen({super.key, required this.recipeId});

  final int recipeId;

  @override
  State<RecipeDetailScreen> createState() => _RecipeDetailScreenState();
}

class _RecipeDetailScreenState extends State<RecipeDetailScreen> {
  bool _busy = false;
  int _page = 0;

  Future<void> _runPdf(Recipe recipe, String? categoryName, {required bool share}) async {
    setState(() => _busy = true);
    final messenger = ScaffoldMessenger.of(context);
    try {
      if (share) {
        final box = context.findRenderObject() as RenderBox?;
        final origin = box == null ? null : box.localToGlobal(Offset.zero) & box.size;
        await PdfService.share(recipe, categoryName: categoryName, origin: origin);
      } else {
        final saved = await PdfService.save(recipe, categoryName: categoryName);
        if (saved) messenger.showSnackBar(const SnackBar(content: Text('PDF를 저장했어요.')));
      }
    } catch (e) {
      messenger.showSnackBar(
        SnackBar(content: Text('PDF를 만들지 못했어요. 처음 한 번은 한글 폰트를 받기 위해 인터넷 연결이 필요해요.\n($e)')),
      );
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _delete(Recipe recipe) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('레시피 삭제'),
        content: Text('"${recipe.title}" 레시피와 사진을 삭제할까요?\n삭제하면 되돌릴 수 없어요.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('취소')),
          FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('삭제')),
        ],
      ),
    );
    if (ok != true || !mounted) return;
    final store = context.read<RecipeStore>();
    Navigator.of(context).pop();
    await store.deleteRecipe(recipe);
  }

  @override
  Widget build(BuildContext context) {
    final store = context.watch<RecipeStore>();
    final recipe = store.recipeById(widget.recipeId);
    if (recipe == null) {
      return Scaffold(
        appBar: AppBar(),
        body: const Center(child: Text('레시피를 찾을 수 없어요.')),
      );
    }
    final category = store.categoryById(recipe.categoryId);
    final theme = Theme.of(context);

    return Scaffold(
      body: CustomScrollView(
        slivers: [
          SliverAppBar(
            pinned: true,
            expandedHeight: recipe.photos.isEmpty ? null : 300,
            title: Text(recipe.title),
            actions: [
              IconButton(
                tooltip: '수정',
                icon: const Icon(Icons.edit_outlined),
                onPressed: () => Navigator.of(
                  context,
                ).push(MaterialPageRoute(builder: (_) => RecipeEditScreen(recipeId: recipe.id))),
              ),
              IconButton(
                tooltip: 'PDF 공유',
                icon: const Icon(Icons.share_outlined),
                onPressed: _busy ? null : () => _runPdf(recipe, category?.name, share: true),
              ),
              PopupMenuButton<String>(
                enabled: !_busy,
                onSelected: (v) {
                  if (v == 'save') _runPdf(recipe, category?.name, share: false);
                  if (v == 'delete') _delete(recipe);
                },
                itemBuilder: (_) => const [
                  PopupMenuItem(
                    value: 'save',
                    child: ListTile(
                      leading: Icon(Icons.picture_as_pdf_outlined),
                      title: Text('PDF로 저장'),
                    ),
                  ),
                  PopupMenuItem(
                    value: 'delete',
                    child: ListTile(leading: Icon(Icons.delete_outline), title: Text('삭제')),
                  ),
                ],
              ),
            ],
            flexibleSpace: recipe.photos.isEmpty
                ? null
                : FlexibleSpaceBar(background: _photoPager(recipe)),
            bottom: _busy
                ? const PreferredSize(
                    preferredSize: Size.fromHeight(4),
                    child: LinearProgressIndicator(),
                  )
                : null,
          ),
          SliverPadding(
            padding: const EdgeInsets.fromLTRB(20, 20, 20, 48),
            sliver: SliverList.list(
              children: [
                if (category != null)
                  Align(
                    alignment: Alignment.centerLeft,
                    child: Chip(label: Text(category.name), visualDensity: VisualDensity.compact),
                  ),
                Text(
                  recipe.title,
                  style: theme.textTheme.headlineSmall?.copyWith(fontWeight: FontWeight.bold),
                ),
                const SizedBox(height: 24),
                if (recipe.ingredients.isNotEmpty) ...[
                  Text(
                    '재료',
                    style: theme.textTheme.titleMedium?.copyWith(
                      color: theme.colorScheme.primary,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  const SizedBox(height: 8),
                  Card.outlined(
                    child: Column(
                      children: [
                        for (var i = 0; i < recipe.ingredients.length; i++) ...[
                          if (i > 0) const Divider(height: 1),
                          ListTile(
                            dense: true,
                            title: Text(
                              recipe.ingredients[i].name,
                              style: theme.textTheme.bodyLarge,
                            ),
                            trailing: Text(
                              recipe.ingredients[i].amountLabel,
                              style: theme.textTheme.bodyLarge?.copyWith(
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                  const SizedBox(height: 24),
                ],
                if (recipe.content.trim().isNotEmpty) ...[
                  Text(
                    '내용',
                    style: theme.textTheme.titleMedium?.copyWith(
                      color: theme.colorScheme.primary,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  const SizedBox(height: 8),
                  SelectableText(
                    recipe.content,
                    style: theme.textTheme.bodyLarge?.copyWith(height: 1.6),
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _photoPager(Recipe recipe) {
    return Stack(
      fit: StackFit.expand,
      children: [
        PageView.builder(
          itemCount: recipe.photos.length,
          onPageChanged: (i) => setState(() => _page = i),
          itemBuilder: (context, i) => GestureDetector(
            onTap: () => Navigator.of(context).push(
              MaterialPageRoute(
                builder: (_) => _PhotoViewer(photos: recipe.photos, initial: i),
              ),
            ),
            child: RecipePhoto(recipe.photos[i]),
          ),
        ),
        if (recipe.photos.length > 1)
          Positioned(
            right: 12,
            bottom: 12,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
              decoration: BoxDecoration(
                color: Colors.black54,
                borderRadius: BorderRadius.circular(12),
              ),
              child: Text(
                '${_page.clamp(0, recipe.photos.length - 1) + 1} / ${recipe.photos.length}',
                style: const TextStyle(color: Colors.white, fontSize: 12),
              ),
            ),
          ),
      ],
    );
  }
}

class _PhotoViewer extends StatelessWidget {
  const _PhotoViewer({required this.photos, required this.initial});

  final List<String> photos;
  final int initial;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.black,
      appBar: AppBar(backgroundColor: Colors.black, foregroundColor: Colors.white),
      body: PageView.builder(
        controller: PageController(initialPage: initial),
        itemCount: photos.length,
        itemBuilder: (_, i) => InteractiveViewer(
          maxScale: 5,
          child: Center(child: Image.file(ImageStorage.fileFor(photos[i]))),
        ),
      ),
    );
  }
}
