import 'package:sembast/sembast.dart';

import '../models/recipe.dart';
import 'recipe_db.dart';

/// Web: sembast(IndexedDB) 에 레시피를 보관한다.
/// sembast 자체는 순수 Dart 라서 메모리 DB 로 VM 테스트도 할 수 있다.
class SembastRecipeDb implements RecipeDb {
  SembastRecipeDb._(this._db);

  final Database _db;
  static final _categories = intMapStoreFactory.store('categories');
  static final _recipes = intMapStoreFactory.store('recipes');
  static final _meta = StoreRef<String, Object?>('meta');

  static Future<SembastRecipeDb> open(Database db) async {
    await db.transaction((txn) async {
      if (await _meta.record('initialized').get(txn) == true) return;
      for (var i = 0; i < RecipeDb.defaultCategories.length; i++) {
        await _categories.add(txn, {'name': RecipeDb.defaultCategories[i], 'sortOrder': i});
      }
      await _meta.record('initialized').put(txn, true);
    });
    return SembastRecipeDb._(db);
  }

  static Map<String, Object?> _withoutId(Map<String, dynamic> json) => {...json}..remove('id');

  @override
  Future<List<RecipeCategory>> categories() async {
    final records = await _categories.find(
      _db,
      finder: Finder(sortOrders: [SortOrder('sortOrder'), SortOrder(Field.key)]),
    );
    return [
      for (final r in records) RecipeCategory.fromJson({...r.value, 'id': r.key}),
    ];
  }

  @override
  Future<List<Recipe>> recipes() async {
    final records = await _recipes.find(
      _db,
      finder: Finder(sortOrders: [SortOrder('updatedAt', false)]),
    );
    return [
      for (final r in records) Recipe.fromJson({...r.value, 'id': r.key}),
    ];
  }

  @override
  Future<int> insertCategory(RecipeCategory c) => _categories.add(_db, _withoutId(c.toJson()));

  @override
  Future<void> updateCategory(RecipeCategory c) =>
      _categories.record(c.id!).put(_db, _withoutId(c.toJson()));

  @override
  Future<void> deleteCategory(int id) => _db.transaction((txn) async {
    await _recipes.update(txn, {
      'categoryId': null,
    }, finder: Finder(filter: Filter.equals('categoryId', id)));
    await _categories.record(id).delete(txn);
  });

  @override
  Future<void> updateCategoryOrder(List<RecipeCategory> ordered) => _db.transaction((txn) async {
    for (var i = 0; i < ordered.length; i++) {
      ordered[i].sortOrder = i;
      await _categories.record(ordered[i].id!).update(txn, {'sortOrder': i});
    }
  });

  @override
  Future<int> insertRecipe(Recipe r) => _recipes.add(_db, _withoutId(r.toJson()));

  @override
  Future<void> updateRecipe(Recipe r) => _recipes.record(r.id!).put(_db, _withoutId(r.toJson()));

  @override
  Future<void> deleteRecipe(int id) => _recipes.record(id).delete(_db);

  @override
  Future<void> replaceAll(List<RecipeCategory> categories, List<Recipe> recipes) =>
      _db.transaction((txn) async {
        await _recipes.delete(txn);
        await _categories.delete(txn);
        for (final c in categories) {
          if (c.id == null) {
            await _categories.add(txn, _withoutId(c.toJson()));
          } else {
            await _categories.record(c.id!).put(txn, _withoutId(c.toJson()));
          }
        }
        for (final r in recipes) {
          if (r.id == null) {
            await _recipes.add(txn, _withoutId(r.toJson()));
          } else {
            await _recipes.record(r.id!).put(txn, _withoutId(r.toJson()));
          }
        }
      });
}
