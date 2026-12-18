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

    test('단위가 없으면 null', () {
      expect(Ingredient.tryParse('대파 1대'), isNull);
      expect(Ingredient.tryParse('소금 약간'), isNull);
    });
  });

  test('Recipe JSON 왕복', () {
    final r = Recipe(
      id: 3,
      title: '김치찌개',
      categoryId: 1,
      ingredients: [Ingredient(name: '김치', amount: '300', unit: IngredientUnit.g)],
      content: '끓인다',
      photos: ['a.jpg'],
    );
    final back = Recipe.fromJson(r.toJson());
    expect(back.title, '김치찌개');
    expect(back.ingredients.single.amountLabel, '300g');
    expect(back.photos, ['a.jpg']);
    final row = Recipe.fromRow(r.toRow());
    expect(row.ingredients.single.unit, IngredientUnit.g);
  });
}
