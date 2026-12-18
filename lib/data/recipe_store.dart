import 'package:flutter/foundation.dart';

import '../models/recipe.dart';
import '../services/image_storage.dart';
import 'recipe_db.dart';

/// 화면에서 쓰는 레시피/카테고리 상태. DB 변경 후 notifyListeners 로 화면을 갱신한다.
class RecipeStore extends ChangeNotifier {
  RecipeStore(this._db);

  final RecipeDb _db;

  List<RecipeCategory> _categories = [];
  List<Recipe> _recipes = [];
  bool _loaded = false;

  List<RecipeCategory> get categories => List.unmodifiable(_categories);
  List<Recipe> get recipes => List.unmodifiable(_recipes);
  bool get loaded => _loaded;

  Future<void> load() async {
    _categories = await _db.categories();
    _recipes = await _db.recipes();
    _loaded = true;
    notifyListeners();
  }

  RecipeCategory? categoryById(int? id) {
    if (id == null) return null;
    for (final c in _categories) {
      if (c.id == id) return c;
    }
    return null;
  }

  Recipe? recipeById(int id) {
    for (final r in _recipes) {
      if (r.id == id) return r;
    }
    return null;
  }

  /// categoryId 가 null 이면 '미분류' 레시피
  List<Recipe> recipesIn(int? categoryId) =>
      _recipes.where((r) => categoryById(r.categoryId)?.id == categoryId).toList();

  bool get hasUncategorized => _recipes.any((r) => categoryById(r.categoryId) == null);

  List<Recipe> search(String query) {
    final q = query.trim().toLowerCase();
    if (q.isEmpty) return recipes;
    return _recipes.where((r) {
      if (r.title.toLowerCase().contains(q)) return true;
      if (r.contentText.toLowerCase().contains(q)) return true;
      return r.ingredients.any((i) => i.name.toLowerCase().contains(q));
    }).toList();
  }

  // ---------- 레시피 ----------

  Future<Recipe> saveRecipe(Recipe recipe) async {
    recipe.ingredients.removeWhere((i) => i.isEmpty);
    recipe.updatedAt = DateTime.now();
    if (recipe.id == null) {
      recipe.createdAt = recipe.updatedAt;
      recipe.id = await _db.insertRecipe(recipe);
    } else {
      await _db.updateRecipe(recipe);
    }
    _recipes = await _db.recipes();
    notifyListeners();
    return recipe;
  }

  Future<void> deleteRecipe(Recipe recipe) async {
    if (recipe.id != null) await _db.deleteRecipe(recipe.id!);
    await ImageStorage.deleteAll(recipe.photos);
    _recipes.removeWhere((r) => r.id == recipe.id);
    notifyListeners();
  }

  // ---------- 카테고리 ----------

  Future<RecipeCategory> addCategory(String name) async {
    final c = RecipeCategory(name: name.trim(), sortOrder: _categories.length);
    c.id = await _db.insertCategory(c);
    _categories = await _db.categories();
    notifyListeners();
    return c;
  }

  Future<void> renameCategory(RecipeCategory c, String name) async {
    c.name = name.trim();
    await _db.updateCategory(c);
    _categories = await _db.categories();
    notifyListeners();
  }

  Future<void> deleteCategory(RecipeCategory c) async {
    await _db.deleteCategory(c.id!);
    await load();
  }

  Future<void> reorderCategories(int oldIndex, int newIndex) async {
    final list = [..._categories];
    if (newIndex > oldIndex) newIndex -= 1;
    list.insert(newIndex, list.removeAt(oldIndex));
    _categories = list;
    notifyListeners();
    await _db.updateCategoryOrder(list);
  }

  // ---------- 백업/복원 ----------

  /// 2: 대표 사진 + 본문 블록. 1(내용 한 칸 + 사진 목록) 백업도 읽어서 변환한다.
  static const backupFormatVersion = 2;

  Map<String, dynamic> exportData() => {
    'app': 'my_recipe',
    'version': backupFormatVersion,
    'exportedAt': DateTime.now().toIso8601String(),
    'categories': _categories.map((c) => c.toJson()).toList(),
    'recipes': _recipes.map((r) => r.toJson()).toList(),
  };

  Set<String> get referencedPhotos => {for (final r in _recipes) ...r.photos};

  /// 백업 데이터로 전체 교체. 형식이 맞지 않으면 FormatException.
  static (List<RecipeCategory>, List<Recipe>) parseBackup(Map<String, dynamic> data) {
    if (data['app'] != 'my_recipe') {
      throw const FormatException('나만의 레시피 백업 파일이 아닙니다.');
    }
    final version = data['version'] as int? ?? 0;
    if (version > backupFormatVersion) {
      throw const FormatException('더 최신 버전 앱에서 만든 백업입니다. 앱을 업데이트해 주세요.');
    }
    final categories = (data['categories'] as List? ?? [])
        .map((e) => RecipeCategory.fromJson(Map<String, dynamic>.from(e as Map)))
        .toList();
    final recipes = (data['recipes'] as List? ?? [])
        .map((e) => Recipe.fromJson(Map<String, dynamic>.from(e as Map)))
        .toList();
    return (categories, recipes);
  }

  Future<void> replaceAll(List<RecipeCategory> categories, List<Recipe> recipes) async {
    await _db.replaceAll(categories, recipes);
    await load();
  }
}
