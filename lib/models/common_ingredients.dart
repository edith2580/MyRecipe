import 'recipe.dart';

/// 자주 쓰는 재료 (이름, 기본 단위). 추가한 뒤 단위는 화면에서 바꿀 수 있다.
const commonIngredients = <(String, IngredientUnit)>[
  ('물', IngredientUnit.ml),
  ('간장', IngredientUnit.tbsp),
  ('고추장', IngredientUnit.tbsp),
  ('고춧가루', IngredientUnit.tbsp),
  ('된장', IngredientUnit.tbsp),
  ('설탕', IngredientUnit.tbsp),
  ('소금', IngredientUnit.tsp),
  ('맛소금', IngredientUnit.tsp),
  ('미원', IngredientUnit.tsp),
  ('파', IngredientUnit.piece),
  ('양파', IngredientUnit.piece),
  ('마늘', IngredientUnit.tbsp),
  ('후추', IngredientUnit.tsp),
  ('참기름', IngredientUnit.tbsp),
  ('들기름', IngredientUnit.tbsp),
  ('깨', IngredientUnit.tbsp),
  ('깨소금', IngredientUnit.tbsp),
];
