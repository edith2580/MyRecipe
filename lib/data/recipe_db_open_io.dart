import 'recipe_db.dart';
import 'recipe_db_sqflite.dart';

Future<RecipeDb> openRecipeDb({String? path}) => SqfliteRecipeDb.open(path: path);
