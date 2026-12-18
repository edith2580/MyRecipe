import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;
import 'package:my_recipe/models/recipe.dart';
import 'package:my_recipe/services/image_storage.dart';
import 'package:my_recipe/services/pdf_service.dart';

/// 문서를 만들고 페이지 수를 센다 (페이지는 저장할 때 배치된다)
Future<int> _pageCount(Recipe recipe) async {
  final doc = await PdfService.buildDocument(recipe, categoryName: '한식');
  await doc.save();
  return doc.document.pdfPageList.pages.length;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUpAll(() async {
    final tmp = Directory.systemTemp.createTempSync('my_recipe_pdf');
    await ImageStorage.init(baseDirPath: tmp.path);
    // 실제로 그릴 수 있는 작은 PNG 사진들
    for (final name in ['cover.png', 'step.png']) {
      final png = img.encodePng(img.Image(width: 40, height: 30));
      await ImageStorage.writeBytes(name, Uint8List.fromList(png));
    }
  });

  test('한글 폰트가 앱에 포함되어 있다', () async {
    final regular = await rootBundle.load('assets/fonts/NotoSansKR-Regular.ttf');
    final bold = await rootBundle.load('assets/fonts/NotoSansKR-Bold.ttf');
    expect(regular.lengthInBytes, greaterThan(1000000));
    expect(bold.lengthInBytes, greaterThan(1000000));
  });

  final kimchiStew = Recipe(
    title: '엄마표 김치찌개',
    coverPhoto: 'cover.png',
    ingredients: [
      Ingredient(name: '묵은지', amount: '300', unit: IngredientUnit.g),
      Ingredient(name: '국간장', amount: '1', unit: IngredientUnit.tbsp),
    ],
    blocks: [
      const TextBlock('1. 돼지고기를 볶는다.'),
      const ImageBlock('step.png'),
      const ImageBlock('없는사진.jpg'),
      const TextBlock('2. 김치를 넣고 끓인다.'),
    ],
  );

  test('1쪽 표지(이름·대표 사진), 2쪽 재료, 3쪽 만드는 법으로 나눈다', () async {
    expect(await _pageCount(kimchiStew), 3);

    // 오프라인(번들 폰트)으로 만든 실제 파일. PDF_TEST_OUT 을 주면 확인용으로 저장한다.
    final bytes = await PdfService.build(kimchiStew, categoryName: '한식');
    expect(String.fromCharCodes(bytes.take(4)), '%PDF');
    final out = Platform.environment['PDF_TEST_OUT'];
    if (out != null) File(out).writeAsBytesSync(bytes);
  });

  test('재료와 내용이 없어도 세 쪽 구성을 유지한다', () async {
    expect(await _pageCount(Recipe(title: '빈 레시피')), 3);
  });

  test('재료나 내용이 길면 다음 쪽으로 이어진다', () async {
    final long = Recipe(
      title: '긴 레시피',
      ingredients: [
        for (var i = 0; i < 60; i++)
          Ingredient(name: '재료 $i', amount: '$i', unit: IngredientUnit.g),
      ],
      blocks: [
        TextBlock([for (var i = 0; i < 120; i++) '$i. 순서대로 조리한다.'].join('\n')),
      ],
    );
    // 표지 1 + 재료 2쪽 이상 + 만드는 법 2쪽 이상
    expect(await _pageCount(long), greaterThanOrEqualTo(5));
  });
}
