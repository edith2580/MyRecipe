import 'package:sembast_web/sembast_web.dart';

Future<Database>? _db;

/// 웹에서 레시피와 사진을 함께 담는 IndexedDB 데이터베이스 (한 번만 연다)
Future<Database> webDatabase() => _db ??= databaseFactoryWeb.openDatabase('my_recipe');
