import '../models/recipe.dart';
import 'recipe_db_open_io.dart' if (dart.library.js_interop) 'recipe_db_open_web.dart' as platform;

/// 레시피 저장소. 서버 없이 기기(브라우저) 안에 보관한다.
/// - Android / iOS: SQLite ([SqfliteRecipeDb])
/// - Web: IndexedDB ([SembastRecipeDb])
abstract interface class RecipeDb {
  static const defaultCategories = ['한식', '양식', '중식', '일식', '디저트', '기타'];

  /// 현재 플랫폼에 맞는 저장소를 연다. [path] 는 모바일 테스트용 DB 파일 경로.
  static Future<RecipeDb> open({String? path}) => platform.openRecipeDb(path: path);

  Future<List<RecipeCategory>> categories();

  /// 최근 수정한 순
  Future<List<Recipe>> recipes();

  Future<int> insertCategory(RecipeCategory c);
  Future<void> updateCategory(RecipeCategory c);

  /// 카테고리를 지우고 그 카테고리의 레시피는 미분류로 옮긴다.
  Future<void> deleteCategory(int id);
  Future<void> updateCategoryOrder(List<RecipeCategory> ordered);

  Future<int> insertRecipe(Recipe r);
  Future<void> updateRecipe(Recipe r);
  Future<void> deleteRecipe(int id);

  /// 백업 복원: 전체 데이터를 한 번에 교체한다.
  Future<void> replaceAll(List<RecipeCategory> categories, List<Recipe> recipes);
}
