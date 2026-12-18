import 'dart:io';

import 'package:archive/archive.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:my_recipe/data/recipe_db.dart';
import 'package:my_recipe/data/recipe_db_sembast.dart';
import 'package:my_recipe/data/recipe_store.dart';
import 'package:my_recipe/main.dart';
import 'package:my_recipe/models/recipe.dart';
import 'package:my_recipe/services/backup_service.dart';
import 'package:my_recipe/services/image_backend.dart';
import 'package:my_recipe/services/image_storage.dart';
import 'package:path/path.dart' as p;
import 'package:provider/provider.dart';
import 'package:sembast/sembast_memory.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

/// 모바일 구성: SQLite + 파일
Future<RecipeStore> _newMobileStore() async {
  final tmp = Directory.systemTemp.createTempSync('my_recipe_test');
  await ImageStorage.init(baseDirPath: tmp.path);
  final store = RecipeStore(await RecipeDb.open(path: p.join(tmp.path, 'test.db')));
  await store.load();
  return store;
}

var _webDbCount = 0;

/// 웹 구성: sembast(IndexedDB 대신 메모리) 에 레시피와 사진
Future<RecipeStore> _newWebStore() async {
  final db = await databaseFactoryMemory.openDatabase('web_${_webDbCount++}.db');
  ImageStorage.useBackend(await SembastImageBackend.open(db));
  final store = RecipeStore(await SembastRecipeDb.open(db));
  await store.load();
  return store;
}

const _configs = {'모바일(SQLite+파일)': _newMobileStore, '웹(IndexedDB 저장 구현)': _newWebStore};

void main() {
  setUpAll(() {
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfiNoIsolate;
  });

  for (final MapEntry(key: name, value: newStore) in _configs.entries) {
    group(name, () {
      testWidgets('레시피 추가 → 재료 한 줄 입력 자동 분리 → 저장 → 목록/상세 표시', (tester) async {
        // 작은 폰 화면(360dp)에서 레이아웃이 넘치지 않는지 함께 확인
        tester.view.physicalSize = const Size(360, 740);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.reset);

        final store = (await tester.runAsync(newStore))!;
        await tester.pumpWidget(
          ChangeNotifierProvider.value(value: store, child: const MyRecipeApp()),
        );
        await tester.pumpAndSettle();

        expect(find.text('전체 0'), findsOneWidget);
        expect(find.text('한식 0'), findsOneWidget);

        await tester.tap(find.text('레시피 추가'));
        await tester.pumpAndSettle();

        await tester.enterText(find.widgetWithText(TextField, '요리 이름'), '김치찌개');
        await tester.tap(find.widgetWithText(ChoiceChip, '한식'));
        await tester.pump();

        // "간장 2T" 를 재료 칸에 입력하고 다음(엔터)
        await tester.enterText(find.widgetWithText(TextField, '재료').first, '간장 2T');
        await tester.testTextInput.receiveAction(TextInputAction.next);
        await tester.pumpAndSettle();
        expect(find.text('간장'), findsOneWidget);
        expect(find.text('2'), findsOneWidget);
        expect(find.widgetWithText(TextField, '재료'), findsNWidgets(2), reason: '다음 재료 줄이 자동 추가');

        await tester.enterText(find.widgetWithText(TextField, '재료').last, '물');
        await tester.enterText(find.widgetWithText(TextField, '양').last, '500');
        await tester.tap(find.text('ml').last);
        await tester.pump();

        await tester.tap(find.text('저장'));
        await tester.pumpAndSettle();

        // 메인 화면으로 돌아와 목록에 표시
        expect(find.text('나만의 레시피'), findsOneWidget);
        expect(find.text('김치찌개'), findsOneWidget);
        expect(find.text('한식 1'), findsOneWidget);
        expect(store.recipes.single.ingredients.map((i) => i.amountLabel), ['2T', '500ml']);

        await tester.tap(find.text('김치찌개'));
        await tester.pumpAndSettle();
        expect(find.text('2T'), findsOneWidget);
        expect(find.text('500ml'), findsOneWidget);
      });

      testWidgets('자주 쓰는 재료를 골라 한 번에 추가하고 분량을 이어서 입력', (tester) async {
        tester.view.physicalSize = const Size(360, 740);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.reset);

        final store = (await tester.runAsync(newStore))!;
        await tester.pumpWidget(
          ChangeNotifierProvider.value(value: store, child: const MyRecipeApp()),
        );
        await tester.pumpAndSettle();
        await tester.tap(find.text('레시피 추가'));
        await tester.pumpAndSettle();
        await tester.enterText(find.widgetWithText(TextField, '요리 이름'), '불고기');

        // 직접 입력한 재료 뒤에 자주 쓰는 재료가 붙어야 한다.
        await tester.enterText(find.widgetWithText(TextField, '재료').first, '소고기 300g');
        await tester.testTextInput.receiveAction(TextInputAction.next);
        await tester.pumpAndSettle();

        Future<void> openSheet() async {
          await tester.ensureVisible(find.text('자주 쓰는 재료'));
          await tester.tap(find.text('자주 쓰는 재료'));
          await tester.pumpAndSettle();
        }

        await openSheet();
        for (final name in ['간장', '설탕', '마늘']) {
          await tester.tap(find.widgetWithText(FilterChip, name));
        }
        await tester.pump();
        await tester.tap(find.text('3개 추가'));
        await tester.pumpAndSettle();

        // 첫 번째로 추가한 재료(간장)의 분량 칸에 포커스 → 엔터로 다음 재료 분량 칸
        for (final amount in ['2', '1', '0.5']) {
          tester.testTextInput.enterText(amount);
          await tester.testTextInput.receiveAction(TextInputAction.next);
          await tester.pumpAndSettle();
        }

        // 이미 추가한 재료는 다시 고를 수 없다.
        await openSheet();
        expect(find.text('간장 (추가됨)'), findsOneWidget);
        expect(find.text('소금'), findsOneWidget);
        await tester.tap(find.text('취소'));
        await tester.pumpAndSettle();

        await tester.tap(find.text('저장'));
        await tester.pumpAndSettle();

        final saved = store.recipes.single.ingredients;
        expect(saved.map((i) => i.name), ['소고기', '간장', '설탕', '마늘']);
        expect(saved.map((i) => i.amountLabel), ['300g', '2T', '1T', '0.5T']);
      });

      test('백업 zip 으로 레시피와 사진을 복원한다', () async {
        final store = await newStore();
        final cat = await store.addCategory('국/찌개');
        const photo = 'photo1.jpg';
        await ImageStorage.writeBytes(photo, Uint8List.fromList([1, 2, 3, 4]));
        await store.saveRecipe(
          Recipe(
            title: '된장찌개',
            categoryId: cat.id,
            ingredients: [Ingredient(name: '된장', amount: '2', unit: IngredientUnit.tbsp)],
            content: '끓인다',
            photos: [photo],
          ),
        );

        final zip = await BackupService.buildZip(store);

        // 데이터를 지운 뒤 복원
        await store.deleteRecipe(store.recipes.single);
        await store.deleteCategory(cat);
        expect(store.recipes, isEmpty);
        expect(await ImageStorage.read(photo), isNull);

        await BackupService.restoreFromZip(zip, store);
        final r = store.recipes.single;
        expect(r.title, '된장찌개');
        expect(store.categoryById(r.categoryId)?.name, '국/찌개');
        expect(r.ingredients.single.amountLabel, '2T');
        expect(await ImageStorage.read(photo), [1, 2, 3, 4]);
      });

      test('다른 앱의 zip 은 거부하고 기존 데이터를 유지한다', () async {
        final store = await newStore();
        await store.saveRecipe(Recipe(title: '유지될 레시피'));
        final fake = Archive()
          ..addFile(ArchiveFile.string('data.json', '{"app": "other", "recipes": []}'));
        final bad = ZipEncoder().encodeBytes(fake);
        await expectLater(
          BackupService.restoreFromZip(bad, store),
          throwsA(isA<FormatException>()),
        );
        expect(store.recipes.single.title, '유지될 레시피');
      });
    });
  }
}
