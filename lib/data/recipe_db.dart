import 'package:path/path.dart' as p;
import 'package:sqflite/sqflite.dart';

import '../models/recipe.dart';

/// 서버 없이 기기 안(SQLite)에 레시피를 보관한다.
class RecipeDb {
  RecipeDb._(this._db);

  final Database _db;

  static const defaultCategories = ['한식', '양식', '중식', '일식', '디저트', '기타'];

  /// [path] 는 테스트에서 메모리 DB 를 쓰기 위한 것
  static Future<RecipeDb> open({String? path}) async {
    path ??= p.join(await getDatabasesPath(), 'my_recipe.db');
    final db = await openDatabase(
      path,
      version: 1,
      onConfigure: (db) => db.execute('PRAGMA foreign_keys = ON'),
      onCreate: (db, version) async {
        await db.execute('''
          CREATE TABLE categories (
            id INTEGER PRIMARY KEY AUTOINCREMENT,
            name TEXT NOT NULL,
            sort_order INTEGER NOT NULL DEFAULT 0
          )''');
        await db.execute('''
          CREATE TABLE recipes (
            id INTEGER PRIMARY KEY AUTOINCREMENT,
            title TEXT NOT NULL,
            category_id INTEGER REFERENCES categories(id) ON DELETE SET NULL,
            ingredients TEXT NOT NULL DEFAULT '[]',
            content TEXT NOT NULL DEFAULT '',
            photos TEXT NOT NULL DEFAULT '[]',
            created_at INTEGER NOT NULL,
            updated_at INTEGER NOT NULL
          )''');
        for (var i = 0; i < defaultCategories.length; i++) {
          await db.insert('categories', {'name': defaultCategories[i], 'sort_order': i});
        }
      },
    );
    return RecipeDb._(db);
  }

  Future<List<RecipeCategory>> categories() async {
    final rows = await _db.query('categories', orderBy: 'sort_order, id');
    return rows.map(RecipeCategory.fromRow).toList();
  }

  Future<List<Recipe>> recipes() async {
    final rows = await _db.query('recipes', orderBy: 'updated_at DESC');
    return rows.map(Recipe.fromRow).toList();
  }

  Future<int> insertCategory(RecipeCategory c) {
    final row = c.toRow()..remove('id');
    return _db.insert('categories', row);
  }

  Future<void> updateCategory(RecipeCategory c) =>
      _db.update('categories', c.toRow(), where: 'id = ?', whereArgs: [c.id]);

  Future<void> deleteCategory(int id) => _db.transaction((txn) async {
    await txn.update('recipes', {'category_id': null}, where: 'category_id = ?', whereArgs: [id]);
    await txn.delete('categories', where: 'id = ?', whereArgs: [id]);
  });

  Future<void> updateCategoryOrder(List<RecipeCategory> ordered) => _db.transaction((txn) async {
    for (var i = 0; i < ordered.length; i++) {
      ordered[i].sortOrder = i;
      await txn.update(
        'categories',
        {'sort_order': i},
        where: 'id = ?',
        whereArgs: [ordered[i].id],
      );
    }
  });

  Future<int> insertRecipe(Recipe r) {
    final row = r.toRow()..remove('id');
    return _db.insert('recipes', row);
  }

  Future<void> updateRecipe(Recipe r) =>
      _db.update('recipes', r.toRow(), where: 'id = ?', whereArgs: [r.id]);

  Future<void> deleteRecipe(int id) => _db.delete('recipes', where: 'id = ?', whereArgs: [id]);

  /// 백업 복원: 전체 데이터를 한 트랜잭션으로 교체한다.
  Future<void> replaceAll(List<RecipeCategory> categories, List<Recipe> recipes) =>
      _db.transaction((txn) async {
        await txn.delete('recipes');
        await txn.delete('categories');
        await txn.delete('sqlite_sequence');
        for (final c in categories) {
          await txn.insert('categories', c.toRow());
        }
        for (final r in recipes) {
          await txn.insert('recipes', r.toRow());
        }
      });
}
