import 'dart:convert';

/// 재료 단위. 요구사항에 따라 ml, g, T(큰술), t(작은술) 네 가지만 지원한다.
enum IngredientUnit {
  ml('ml', 'ml'),
  g('g', 'g'),
  tbsp('T', '큰술'),
  tsp('t', '작은술');

  const IngredientUnit(this.symbol, this.koreanName);

  /// 화면/PDF/저장에 쓰는 기호 (ml, g, T, t)
  final String symbol;
  final String koreanName;

  static IngredientUnit fromSymbol(String? symbol) {
    for (final u in values) {
      if (u.symbol == symbol) return u;
    }
    return IngredientUnit.g;
  }
}

class Ingredient {
  Ingredient({required this.name, this.amount = '', this.unit = IngredientUnit.g});

  String name;

  /// "1.5", "200" 처럼 문자열로 보관 (분수·소수 모두 허용)
  String amount;
  IngredientUnit unit;

  bool get isEmpty => name.trim().isEmpty && amount.trim().isEmpty;

  String get amountLabel {
    final a = amount.trim();
    return a.isEmpty ? '' : '$a${unit.symbol}';
  }

  Map<String, dynamic> toJson() => {'name': name, 'amount': amount, 'unit': unit.symbol};

  factory Ingredient.fromJson(Map<String, dynamic> json) => Ingredient(
    name: json['name'] as String? ?? '',
    amount: json['amount']?.toString() ?? '',
    unit: IngredientUnit.fromSymbol(json['unit'] as String?),
  );

  Ingredient copy() => Ingredient(name: name, amount: amount, unit: unit);

  /// "간장 2T", "물 200ml", "설탕1.5 t" 같은 한 줄 입력을 재료로 해석한다.
  /// 해석할 수 없으면 null.
  static Ingredient? tryParse(String text) {
    final m = RegExp(
      r'^(.+?)\s*(\d+(?:[.,]\d+)?(?:/\d+)?)\s*(ml|ML|mL|g|G|T|t)\s*$',
    ).firstMatch(text.trim());
    if (m == null) return null;
    final unitText = m.group(3)!;
    final unit = switch (unitText) {
      'T' => IngredientUnit.tbsp,
      't' => IngredientUnit.tsp,
      'g' || 'G' => IngredientUnit.g,
      _ => IngredientUnit.ml,
    };
    return Ingredient(
      name: m.group(1)!.trim(),
      amount: m.group(2)!.replaceAll(',', '.'),
      unit: unit,
    );
  }
}

class RecipeCategory {
  RecipeCategory({this.id, required this.name, this.sortOrder = 0});

  int? id;
  String name;
  int sortOrder;

  Map<String, dynamic> toJson() => {'id': id, 'name': name, 'sortOrder': sortOrder};

  factory RecipeCategory.fromJson(Map<String, dynamic> json) => RecipeCategory(
    id: json['id'] as int?,
    name: json['name'] as String? ?? '',
    sortOrder: json['sortOrder'] as int? ?? 0,
  );

  Map<String, Object?> toRow() => {'id': id, 'name': name, 'sort_order': sortOrder};

  factory RecipeCategory.fromRow(Map<String, Object?> row) => RecipeCategory(
    id: row['id'] as int,
    name: row['name'] as String,
    sortOrder: row['sort_order'] as int? ?? 0,
  );
}

class Recipe {
  Recipe({
    this.id,
    required this.title,
    this.categoryId,
    List<Ingredient>? ingredients,
    this.content = '',
    List<String>? photos,
    DateTime? createdAt,
    DateTime? updatedAt,
  }) : ingredients = ingredients ?? [],
       photos = photos ?? [],
       createdAt = createdAt ?? DateTime.now(),
       updatedAt = updatedAt ?? DateTime.now();

  int? id;
  String title;
  int? categoryId;
  List<Ingredient> ingredients;
  String content;

  /// 앱 내부 images 폴더 기준 파일 이름 목록 (기기 간 복원을 위해 절대 경로를 저장하지 않음)
  List<String> photos;
  DateTime createdAt;
  DateTime updatedAt;

  String? get coverPhoto => photos.isEmpty ? null : photos.first;

  Map<String, dynamic> toJson() => {
    'id': id,
    'title': title,
    'categoryId': categoryId,
    'ingredients': ingredients.map((e) => e.toJson()).toList(),
    'content': content,
    'photos': photos,
    'createdAt': createdAt.millisecondsSinceEpoch,
    'updatedAt': updatedAt.millisecondsSinceEpoch,
  };

  factory Recipe.fromJson(Map<String, dynamic> json) => Recipe(
    id: json['id'] as int?,
    title: json['title'] as String? ?? '',
    categoryId: json['categoryId'] as int?,
    ingredients: (json['ingredients'] as List? ?? [])
        .map((e) => Ingredient.fromJson(Map<String, dynamic>.from(e as Map)))
        .toList(),
    content: json['content'] as String? ?? '',
    photos: (json['photos'] as List? ?? []).map((e) => e.toString()).toList(),
    createdAt: DateTime.fromMillisecondsSinceEpoch(json['createdAt'] as int? ?? 0),
    updatedAt: DateTime.fromMillisecondsSinceEpoch(json['updatedAt'] as int? ?? 0),
  );

  Map<String, Object?> toRow() => {
    'id': id,
    'title': title,
    'category_id': categoryId,
    'ingredients': jsonEncode(ingredients.map((e) => e.toJson()).toList()),
    'content': content,
    'photos': jsonEncode(photos),
    'created_at': createdAt.millisecondsSinceEpoch,
    'updated_at': updatedAt.millisecondsSinceEpoch,
  };

  factory Recipe.fromRow(Map<String, Object?> row) => Recipe(
    id: row['id'] as int,
    title: row['title'] as String,
    categoryId: row['category_id'] as int?,
    ingredients: (jsonDecode(row['ingredients'] as String? ?? '[]') as List)
        .map((e) => Ingredient.fromJson(Map<String, dynamic>.from(e as Map)))
        .toList(),
    content: row['content'] as String? ?? '',
    photos: (jsonDecode(row['photos'] as String? ?? '[]') as List)
        .map((e) => e.toString())
        .toList(),
    createdAt: DateTime.fromMillisecondsSinceEpoch(row['created_at'] as int),
    updatedAt: DateTime.fromMillisecondsSinceEpoch(row['updated_at'] as int),
  );
}
