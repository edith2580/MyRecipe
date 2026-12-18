import 'dart:convert';
import 'dart:io';

import 'package:archive/archive.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image_picker_platform_interface/image_picker_platform_interface.dart';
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
import 'package:sembast/sembast_memory.dart' show databaseFactoryMemory;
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

/// 사진 선택 대신 매번 새 바이트를 돌려주는 가짜 (갤러리 다중 선택은 2장)
class _FakeImagePicker extends ImagePickerPlatform {
  var _n = 0;

  XFile _next() => XFile.fromData(Uint8List.fromList([_n++, 7, 7]), name: 'pick$_n.jpg');

  @override
  Future<XFile?> getImageFromSource({
    required ImageSource source,
    ImagePickerOptions options = const ImagePickerOptions(),
  }) async => _next();

  @override
  Future<List<XFile>> getMultiImageWithOptions({
    MultiImagePickerOptions options = const MultiImagePickerOptions(),
  }) async => [_next(), _next()];
}

/// 파일 입출력은 가짜 시계 밖에서 끝나므로 잠시 실제로 기다린 뒤 화면을 갱신한다.
Future<void> _settleIo(WidgetTester tester) async {
  // 파일 읽기 → 쓰기처럼 입출력이 이어지면 단계마다 한 번씩 풀어 줘야 한다.
  for (var i = 0; i < 10; i++) {
    await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 20)));
    await tester.pump();
  }
  await tester.pumpAndSettle();
}

Finder _textFieldWithHint(bool Function(String hint) test) =>
    find.byWidgetPredicate((w) => w is TextField && test(w.decoration?.hintText ?? ''));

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

      for (final (label, width, oneLine) in [
        ('폰(360dp)', 360.0, false),
        ('탭(800dp)', 800.0, true),
      ]) {
        testWidgets('$label: 컵·개 단위를 한 번 탭으로 고른다 (넓으면 한 줄, 좁으면 단위를 아랫줄로)', (tester) async {
          tester.view.physicalSize = Size(width, 900);
          tester.view.devicePixelRatio = 1;
          addTearDown(tester.view.reset);

          final store = (await tester.runAsync(newStore))!;
          await tester.pumpWidget(
            ChangeNotifierProvider.value(value: store, child: const MyRecipeApp()),
          );
          await tester.pumpAndSettle();
          await tester.tap(find.text('레시피 추가'));
          await tester.pumpAndSettle();
          await tester.enterText(find.widgetWithText(TextField, '요리 이름'), '계란찜');

          await tester.enterText(find.widgetWithText(TextField, '재료').first, '계란 3개');
          await tester.testTextInput.receiveAction(TextInputAction.next);
          await tester.pumpAndSettle();
          await tester.enterText(find.widgetWithText(TextField, '재료').last, '물');
          await tester.enterText(find.widgetWithText(TextField, '양').last, '1');
          await tester.ensureVisible(find.text('컵').last);
          await tester.tap(find.text('컵').last);
          await tester.pump();

          // 단위 버튼이 재료 이름 칸과 같은 줄인지
          final nameY = tester.getCenter(find.widgetWithText(TextField, '물')).dy;
          final unitY = tester.getCenter(find.text('컵').last).dy;
          expect((nameY - unitY).abs() < 4, oneLine);

          await tester.tap(find.text('저장'));
          await tester.pumpAndSettle();
          expect(store.recipes.single.ingredients.map((i) => i.amountLabel), ['3개', '1컵']);
        });
      }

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

      testWidgets('대표 사진 + 글/이미지 단락을 번갈아 입력해 저장', (tester) async {
        // 단락이 모두 한 화면에 그려지도록 세로로 긴 폰 화면
        tester.view.physicalSize = const Size(360, 2400);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.reset);
        final realPicker = ImagePickerPlatform.instance;
        ImagePickerPlatform.instance = _FakeImagePicker();
        addTearDown(() => ImagePickerPlatform.instance = realPicker);

        final store = (await tester.runAsync(newStore))!;
        await tester.pumpWidget(
          ChangeNotifierProvider.value(value: store, child: const MyRecipeApp()),
        );
        await tester.pumpAndSettle();
        await tester.tap(find.text('레시피 추가'));
        await tester.pumpAndSettle();
        await tester.enterText(find.widgetWithText(TextField, '요리 이름'), '제육볶음');

        // 대표 사진
        await tester.tap(find.text('대표 사진 추가'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('갤러리에서 선택'));
        await _settleIo(tester);
        expect(find.text('대표 사진'), findsOneWidget);

        // 첫 단락
        final firstText = _textFieldWithHint((h) => h.startsWith('1. 돼지고기'));
        await tester.ensureVisible(firstText);
        await tester.enterText(firstText, '1. 고기를 양념에 재운다');

        // 이미지 추가 (갤러리 2장)
        await tester.ensureVisible(find.text('이미지 추가'));
        await tester.tap(find.text('이미지 추가'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('갤러리에서 선택'));
        await _settleIo(tester);
        expect(find.byTooltip('이미지 삭제'), findsNWidgets(2));

        // 내용 추가 → 이미지 아래에 새 입력칸이 생기고 바로 입력할 수 있다
        await tester.ensureVisible(find.text('내용 추가'));
        await tester.tap(find.text('내용 추가'));
        await tester.pumpAndSettle();
        expect(_textFieldWithHint((h) => h == '이어서 내용을 입력하세요'), findsOneWidget);
        tester.testTextInput.enterText('2. 센 불에 볶는다');
        await tester.pump();

        // 두 번째 이미지는 지운다
        await tester.ensureVisible(find.byTooltip('이미지 삭제').last);
        await tester.tap(find.byTooltip('이미지 삭제').last);
        await tester.pumpAndSettle();
        expect(find.byTooltip('이미지 삭제'), findsOneWidget);

        await tester.tap(find.text('저장'));
        await _settleIo(tester);

        final r = store.recipes.single;
        expect(r.coverPhoto, isNotNull);
        expect(r.blocks, hasLength(3));
        expect((r.blocks[0] as TextBlock).text, '1. 고기를 양념에 재운다');
        expect(r.blocks[1], isA<ImageBlock>());
        expect((r.blocks[2] as TextBlock).text, '2. 센 불에 볶는다');
        expect(r.photos, hasLength(2));
        for (final photo in r.photos) {
          expect(await tester.runAsync(() => ImageStorage.read(photo)), isNotNull);
        }
      });

      test('백업 zip 으로 레시피와 사진을 복원한다', () async {
        final store = await newStore();
        final cat = await store.addCategory('국/찌개');
        const photo = 'photo1.jpg';
        await ImageStorage.writeBytes(photo, Uint8List.fromList([1, 2, 3, 4]));
        await ImageStorage.writeBytes('step1.jpg', Uint8List.fromList([5, 6]));
        await store.saveRecipe(
          Recipe(
            title: '된장찌개',
            categoryId: cat.id,
            ingredients: [Ingredient(name: '된장', amount: '2', unit: IngredientUnit.tbsp)],
            coverPhoto: photo,
            blocks: [const TextBlock('끓인다'), const ImageBlock('step1.jpg')],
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
        expect(r.coverPhoto, photo);
        expect(r.blocks.map((b) => b.toJson()), [
          {'type': 'text', 'text': '끓인다'},
          {'type': 'image', 'photo': 'step1.jpg'},
        ]);
        expect(await ImageStorage.read(photo), [1, 2, 3, 4]);
        expect(await ImageStorage.read('step1.jpg'), [5, 6]);

        // zip 에서 꺼낸 사진은 zip 전체 버퍼의 일부(view)일 수 있다. 그대로 두면
        // ImageDecoder 가 없는 브라우저(iPhone 의 Safari/Chrome)에서 버퍼 전체를 사진으로 읽어 깨진다.
        for (final name in [photo, 'step1.jpg']) {
          final bytes = (await ImageStorage.read(name))!;
          expect(bytes.offsetInBytes, 0, reason: '$name 은 독립된 복사본');
          expect(bytes.buffer.lengthInBytes, bytes.length, reason: '$name 은 독립된 복사본');
        }
      });

      test('이전 형식(v1) 백업을 대표 사진 + 단락으로 바꿔 복원한다', () async {
        final store = await newStore();
        final v1 = {
          'app': 'my_recipe',
          'version': 1,
          'categories': [
            {'id': 1, 'name': '한식', 'sortOrder': 0},
          ],
          'recipes': [
            {
              'id': 1,
              'title': '옛 레시피',
              'categoryId': 1,
              'ingredients': [],
              'content': '물을 끓인다',
              'photos': ['a.jpg', 'b.jpg'],
              'createdAt': 0,
              'updatedAt': 0,
            },
          ],
        };
        final zip = ZipEncoder().encodeBytes(
          Archive()
            ..addFile(ArchiveFile.string('data.json', jsonEncode(v1)))
            ..addFile(ArchiveFile.bytes('images/a.jpg', [1]))
            ..addFile(ArchiveFile.bytes('images/b.jpg', [2])),
        );
        await BackupService.restoreFromZip(zip, store);
        final r = store.recipes.single;
        expect(r.coverPhoto, 'a.jpg');
        expect(r.blocks.map((b) => b.toJson()), [
          {'type': 'text', 'text': '물을 끓인다'},
          {'type': 'image', 'photo': 'b.jpg'},
        ]);
        expect(await ImageStorage.read('b.jpg'), [2]);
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

  test('SQLite v1 DB 를 열면 이전 레시피를 대표 사진 + 단락으로 읽는다', () async {
    final tmp = Directory.systemTemp.createTempSync('my_recipe_migrate');
    final path = p.join(tmp.path, 'old.db');
    final old = await openDatabase(
      path,
      version: 1,
      onCreate: (db, _) async {
        await db.execute('''CREATE TABLE categories (id INTEGER PRIMARY KEY AUTOINCREMENT,
            name TEXT NOT NULL, sort_order INTEGER NOT NULL DEFAULT 0)''');
        await db.execute('''CREATE TABLE recipes (id INTEGER PRIMARY KEY AUTOINCREMENT,
            title TEXT NOT NULL, category_id INTEGER, ingredients TEXT NOT NULL DEFAULT '[]',
            content TEXT NOT NULL DEFAULT '', photos TEXT NOT NULL DEFAULT '[]',
            created_at INTEGER NOT NULL, updated_at INTEGER NOT NULL)''');
      },
    );
    await old.insert('recipes', {
      'title': '옛 레시피',
      'content': '끓인다',
      'photos': '["a.jpg","b.jpg"]',
      'created_at': 0,
      'updated_at': 0,
    });
    await old.close();

    final db = await RecipeDb.open(path: path);
    final r = (await db.recipes()).single;
    expect(r.coverPhoto, 'a.jpg');
    expect(r.blocks.map((b) => b.toJson()), [
      {'type': 'text', 'text': '끓인다'},
      {'type': 'image', 'photo': 'b.jpg'},
    ]);

    // 새 형식으로 저장한 뒤 다시 읽어도 그대로
    r.blocks = [const ImageBlock('b.jpg'), const TextBlock('새 단락')];
    await db.updateRecipe(r);
    final again = (await db.recipes()).single;
    expect(again.blocks.map((b) => b.toJson()), [
      {'type': 'image', 'photo': 'b.jpg'},
      {'type': 'text', 'text': '새 단락'},
    ]);
  });
}
