import 'package:path/path.dart' as p;
import 'package:sqflite/sqflite.dart';

import '../models/recipe.dart';
import 'recipe_db.dart';

/// Android / iOS: 기기 안(SQLite)에 레시피를 보관한다.
class SqfliteRecipeDb implements RecipeDb {
  SqfliteRecipeDb._(this._db);

  final Database _db;

  static Future<SqfliteRecipeDb> open({String? path}) async {
    path ??= p.join(await getDatabasesPath(), 'my_recipe.db');
    final db = await openDatabase(
      path,
      // v2: 대표 사진(cover_photo) + 본문 블록(blocks). 이전 행은 읽을 때 변환한다.
      version: 2,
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
            cover_photo TEXT,
            blocks TEXT,
            created_at INTEGER NOT NULL,
            updated_at INTEGER NOT NULL
          )''');
        for (var i = 0; i < RecipeDb.defaultCategories.length; i++) {
          await db.insert('categories', {'name': RecipeDb.defaultCategories[i], 'sort_order': i});
        }
      },
      onUpgrade: (db, oldVersion, newVersion) async {
        if (oldVersion < 2) {
          await db.execute('ALTER TABLE recipes ADD COLUMN cover_photo TEXT');
          await db.execute('ALTER TABLE recipes ADD COLUMN blocks TEXT');
        }
      },
    );
    return SqfliteRecipeDb._(db);
  }

  @override
  Future<List<RecipeCategory>> categories() async {
    final rows = await _db.query('categories', orderBy: 'sort_order, id');
    return rows.map(RecipeCategory.fromRow).toList();
  }

  @override
  Future<List<Recipe>> recipes() async {
    final rows = await _db.query('recipes', orderBy: 'updated_at DESC');
    return rows.map(Recipe.fromRow).toList();
  }

  @override
  Future<int> insertCategory(RecipeCategory c) {
    final row = c.toRow()..remove('id');
    return _db.insert('categories', row);
  }

  @override
  Future<void> updateCategory(RecipeCategory c) =>
      _db.update('categories', c.toRow(), where: 'id = ?', whereArgs: [c.id]);

  @override
  Future<void> deleteCategory(int id) => _db.transaction((txn) async {
    await txn.update('recipes', {'category_id': null}, where: 'category_id = ?', whereArgs: [id]);
    await txn.delete('categories', where: 'id = ?', whereArgs: [id]);
  });

  @override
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

  @override
  Future<int> insertRecipe(Recipe r) {
    final row = r.toRow()..remove('id');
    return _db.insert('recipes', row);
  }

  @override
  Future<void> updateRecipe(Recipe r) =>
      _db.update('recipes', r.toRow(), where: 'id = ?', whereArgs: [r.id]);

  @override
  Future<void> deleteRecipe(int id) => _db.delete('recipes', where: 'id = ?', whereArgs: [id]);

  /// 백업 복원: 전체 데이터를 한 트랜잭션으로 교체한다.
  @override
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
