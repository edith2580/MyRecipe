import 'package:flutter/material.dart';

import '../models/recipe.dart';
import '../services/image_storage.dart';

/// 레시피 사진. 사진이 없거나 파일이 사라졌으면 기본 아이콘을 보여준다.
class RecipePhoto extends StatelessWidget {
  const RecipePhoto(this.name, {super.key, this.fit = BoxFit.cover, this.cacheWidth});

  final String? name;
  final BoxFit fit;
  final int? cacheWidth;

  @override
  Widget build(BuildContext context) {
    final placeholder = ColoredBox(
      color: Theme.of(context).colorScheme.surfaceContainerHighest,
      child: Center(
        child: Icon(
          Icons.restaurant_menu,
          size: 36,
          color: Theme.of(context).colorScheme.onSurfaceVariant,
        ),
      ),
    );
    if (name == null) return placeholder;
    return Image(
      image: ResizeImage.resizeIfNeeded(cacheWidth, null, ImageStorage.provider(name!)),
      fit: fit,
      errorBuilder: (_, _, _) => placeholder,
    );
  }
}

class RecipeCard extends StatelessWidget {
  const RecipeCard({super.key, required this.recipe, this.categoryName, required this.onTap});

  final Recipe recipe;
  final String? categoryName;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final ingredientsText = recipe.ingredients.map((i) => i.name).join(', ');
    return Card(
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Row(
          children: [
            SizedBox(width: 96, height: 96, child: RecipePhoto(recipe.coverPhoto, cacheWidth: 300)),
            Expanded(
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    if (categoryName != null)
                      Text(
                        categoryName!,
                        style: theme.textTheme.labelSmall?.copyWith(
                          color: theme.colorScheme.primary,
                        ),
                      ),
                    Text(
                      recipe.title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w600),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      ingredientsText.isEmpty ? '재료 없음' : ingredientsText,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: theme.colorScheme.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
