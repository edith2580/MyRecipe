import '../platform/web_database.dart';
import 'recipe_db.dart';
import 'recipe_db_sembast.dart';

Future<RecipeDb> openRecipeDb({String? path}) async => SembastRecipeDb.open(await webDatabase());
