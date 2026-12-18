import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:my_recipe/models/recipe.dart';
import 'package:my_recipe/services/image_storage.dart';
import 'package:my_recipe/services/pdf_service.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('한글 폰트가 앱에 포함되어 있다', () async {
    final regular = await rootBundle.load('assets/fonts/NotoSansKR-Regular.ttf');
    final bold = await rootBundle.load('assets/fonts/NotoSansKR-Bold.ttf');
    expect(regular.lengthInBytes, greaterThan(1000000));
    expect(bold.lengthInBytes, greaterThan(1000000));
  });

  test('번들 폰트로 오프라인에서 한글 PDF 를 만든다', () async {
    final tmp = Directory.systemTemp.createTempSync('my_recipe_pdf');
    await ImageStorage.init(baseDirPath: tmp.path);
    final bytes = await PdfService.build(
      Recipe(
        title: '엄마표 김치찌개',
        ingredients: [
          Ingredient(name: '묵은지', amount: '300', unit: IngredientUnit.g),
          Ingredient(name: '국간장', amount: '1', unit: IngredientUnit.tbsp),
        ],
        blocks: [
          const TextBlock('1. 돼지고기를 볶는다.'),
          const ImageBlock('없는사진.jpg'),
          const TextBlock('2. 김치를 넣고 끓인다.'),
        ],
      ),
      categoryName: '한식',
    );
    expect(String.fromCharCodes(bytes.take(4)), '%PDF');
    final out = Platform.environment['PDF_TEST_OUT'];
    if (out != null) File(out).writeAsBytesSync(bytes);
  });
}
