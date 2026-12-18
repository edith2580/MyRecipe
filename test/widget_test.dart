import 'package:flutter_test/flutter_test.dart';
import 'package:my_recipe/models/recipe.dart';

void main() {
  group('Ingredient.tryParse', () {
    test('이름 + 양 + 단위를 나눈다', () {
      final i = Ingredient.tryParse('간장 2T')!;
      expect(i.name, '간장');
      expect(i.amount, '2');
      expect(i.unit, IngredientUnit.tbsp);
    });

    test('붙여 쓴 입력, 소수, 작은술', () {
      final i = Ingredient.tryParse('설탕1.5t')!;
      expect(i.name, '설탕');
      expect(i.amount, '1.5');
      expect(i.unit, IngredientUnit.tsp);
    });

    test('ml, g', () {
      expect(Ingredient.tryParse('물 200ml')!.unit, IngredientUnit.ml);
      expect(Ingredient.tryParse('돼지고기 앞다리살 300 g')!.name, '돼지고기 앞다리살');
    });

    test('컵, 개', () {
      final cup = Ingredient.tryParse('물 2컵')!;
      expect((cup.name, cup.amount, cup.unit), ('물', '2', IngredientUnit.cup));
      final egg = Ingredient.tryParse('계란3개')!;
      expect((egg.name, egg.amount, egg.unit), ('계란', '3', IngredientUnit.piece));
      expect(Ingredient.tryParse('밀가루 1/2 컵')!.amountLabel, '1/2컵');
    });

    test('컵, 개 단위도 저장 후 그대로 읽는다', () {
      for (final unit in [IngredientUnit.cup, IngredientUnit.piece]) {
        final back = Ingredient.fromJson(Ingredient(name: 'x', amount: '1', unit: unit).toJson());
        expect(back.unit, unit);
      }
      expect(Ingredient(name: '양파', amount: '1', unit: IngredientUnit.piece).amountLabel, '1개');
    });

    test('단위가 없으면 null', () {
      expect(Ingredient.tryParse('대파 1대'), isNull);
      expect(Ingredient.tryParse('소금 약간'), isNull);
    });
  });

  test('Recipe JSON / DB 행 왕복', () {
    final r = Recipe(
      id: 3,
      title: '김치찌개',
      categoryId: 1,
      ingredients: [Ingredient(name: '김치', amount: '300', unit: IngredientUnit.g)],
      coverPhoto: 'cover.jpg',
      blocks: [const TextBlock('끓인다'), const ImageBlock('step.jpg')],
    );
    for (final back in [Recipe.fromJson(r.toJson()), Recipe.fromRow(r.toRow())]) {
      expect(back.title, '김치찌개');
      expect(back.ingredients.single.amountLabel, '300g');
      expect(back.coverPhoto, 'cover.jpg');
      expect(back.blocks.map((b) => b.toJson()), r.blocks.map((b) => b.toJson()));
      expect(back.photos, ['cover.jpg', 'step.jpg']);
      expect(back.contentText, '끓인다');
    }
  });

  test('이전 형식(내용 한 칸 + 사진 목록)을 대표 사진 + 단락으로 바꾼다', () {
    final r = Recipe.fromJson({
      'title': '옛 레시피',
      'content': '  끓인다\n',
      'photos': ['a.jpg', 'b.jpg', 'c.jpg'],
    });
    expect(r.coverPhoto, 'a.jpg');
    expect(r.blocks.map((b) => b.toJson()), [
      {'type': 'text', 'text': '끓인다'},
      {'type': 'image', 'photo': 'b.jpg'},
      {'type': 'image', 'photo': 'c.jpg'},
    ]);

    final empty = Recipe.fromJson({'title': '빈 레시피'});
    expect(empty.coverPhoto, isNull);
    expect(empty.blocks, isEmpty);
  });

  test('대표 사진이 없으면 본문 첫 이미지를 목록 사진으로 쓴다', () {
    final r = Recipe(title: 'x', blocks: [const TextBlock('a'), const ImageBlock('p.jpg')]);
    expect(r.thumbnail, 'p.jpg');
    expect(Recipe(title: 'y', coverPhoto: 'c.jpg').thumbnail, 'c.jpg');
  });

  test('알 수 없는 단락 형식은 건너뛴다', () {
    final r = Recipe.fromJson({
      'title': 'x',
      'blocks': [
        {'type': 'video', 'url': 'v.mp4'},
        {'type': 'text', 'text': 'ok'},
      ],
    });
    expect(r.blocks.single, isA<TextBlock>());
  });
}
