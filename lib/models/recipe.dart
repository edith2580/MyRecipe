import 'dart:convert';

/// 재료 단위: ml, g, T(큰술), t(작은술), 컵, 개.
/// 저장할 때는 기호로 남기므로 값을 추가해도 기존 데이터와 호환된다.
enum IngredientUnit {
  ml('ml', 'ml'),
  g('g', 'g'),
  tbsp('T', '큰술'),
  tsp('t', '작은술'),
  cup('컵', '컵'),
  piece('개', '개');

  const IngredientUnit(this.symbol, this.koreanName);

  /// 화면/PDF/저장에 쓰는 기호 (ml, g, T, t, 컵, 개)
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

  /// "간장 2T", "물 200ml", "설탕1.5 t", "물 2컵", "계란 3개" 같은 한 줄 입력을 재료로 해석한다.
  /// 해석할 수 없으면 null.
  static Ingredient? tryParse(String text) {
    final m = RegExp(
      r'^(.+?)\s*(\d+(?:[.,]\d+)?(?:/\d+)?)\s*(ml|ML|mL|g|G|T|t|컵|개)\s*$',
    ).firstMatch(text.trim());
    if (m == null) return null;
    final unitText = m.group(3)!;
    final unit = switch (unitText) {
      'T' => IngredientUnit.tbsp,
      't' => IngredientUnit.tsp,
      'g' || 'G' => IngredientUnit.g,
      '컵' => IngredientUnit.cup,
      '개' => IngredientUnit.piece,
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

/// 레시피 본문을 이루는 단락. 글과 이미지를 원하는 순서로 쌓는다.
sealed class RecipeBlock {
  const RecipeBlock();

  Map<String, dynamic> toJson();

  /// 알 수 없는 형식이면 null (이후 버전에서 블록 종류가 늘어나도 나머지는 읽는다)
  static RecipeBlock? fromJson(Map<String, dynamic> json) => switch (json['type']) {
    'text' => TextBlock(json['text'] as String? ?? ''),
    'image' when json['photo'] is String => ImageBlock(json['photo'] as String),
    _ => null,
  };
}

class TextBlock extends RecipeBlock {
  const TextBlock(this.text);

  final String text;

  @override
  Map<String, dynamic> toJson() => {'type': 'text', 'text': text};
}

class ImageBlock extends RecipeBlock {
  const ImageBlock(this.photo);

  /// 사진 보관소 기준 이름
  final String photo;

  @override
  Map<String, dynamic> toJson() => {'type': 'image', 'photo': photo};
}

class Recipe {
  Recipe({
    this.id,
    required this.title,
    this.categoryId,
    List<Ingredient>? ingredients,
    this.coverPhoto,
    List<RecipeBlock>? blocks,
    DateTime? createdAt,
    DateTime? updatedAt,
  }) : ingredients = ingredients ?? [],
       blocks = blocks ?? [],
       createdAt = createdAt ?? DateTime.now(),
       updatedAt = updatedAt ?? DateTime.now();

  int? id;
  String title;
  int? categoryId;
  List<Ingredient> ingredients;

  /// 대표 사진 (목록 썸네일, 상세 화면 상단, PDF 첫머리)
  String? coverPhoto;

  /// 본문: 글 단락과 이미지를 입력한 순서대로
  List<RecipeBlock> blocks;
  DateTime createdAt;
  DateTime updatedAt;

  /// 이 레시피가 쓰는 모든 사진 이름 (대표 사진 + 본문 이미지).
  /// 사진 보관소 기준 이름이라 백업/복원 시 기기가 바뀌어도 경로가 깨지지 않는다.
  List<String> get photos => [
    ?coverPhoto,
    for (final b in blocks)
      if (b is ImageBlock) b.photo,
  ];

  /// 목록에 보여 줄 사진: 대표 사진, 없으면 본문 첫 이미지
  String? get thumbnail {
    if (coverPhoto != null) return coverPhoto;
    for (final b in blocks) {
      if (b is ImageBlock) return b.photo;
    }
    return null;
  }

  /// 본문 글만 이어 붙인 것 (검색용)
  String get contentText => [
    for (final b in blocks)
      if (b is TextBlock) b.text,
  ].join('\n\n');

  Map<String, dynamic> toJson() => {
    'id': id,
    'title': title,
    'categoryId': categoryId,
    'ingredients': ingredients.map((e) => e.toJson()).toList(),
    'coverPhoto': coverPhoto,
    'blocks': blocks.map((b) => b.toJson()).toList(),
    'createdAt': createdAt.millisecondsSinceEpoch,
    'updatedAt': updatedAt.millisecondsSinceEpoch,
  };

  factory Recipe.fromJson(Map<String, dynamic> json) {
    final (cover, blocks) = _readBody(
      blocks: json['blocks'] as List?,
      cover: json['coverPhoto'] as String?,
      legacyContent: json['content'] as String?,
      legacyPhotos: json['photos'] as List?,
    );
    return Recipe(
      id: json['id'] as int?,
      title: json['title'] as String? ?? '',
      categoryId: json['categoryId'] as int?,
      ingredients: _readIngredients(json['ingredients'] as List?),
      coverPhoto: cover,
      blocks: blocks,
      createdAt: DateTime.fromMillisecondsSinceEpoch(json['createdAt'] as int? ?? 0),
      updatedAt: DateTime.fromMillisecondsSinceEpoch(json['updatedAt'] as int? ?? 0),
    );
  }

  Map<String, Object?> toRow() => {
    'id': id,
    'title': title,
    'category_id': categoryId,
    'ingredients': jsonEncode(ingredients.map((e) => e.toJson()).toList()),
    'cover_photo': coverPhoto,
    'blocks': jsonEncode(blocks.map((b) => b.toJson()).toList()),
    // 이전 형식 컬럼도 채워 둔다 (검색·호환용)
    'content': contentText,
    'photos': jsonEncode(photos),
    'created_at': createdAt.millisecondsSinceEpoch,
    'updated_at': updatedAt.millisecondsSinceEpoch,
  };

  factory Recipe.fromRow(Map<String, Object?> row) {
    final blocksJson = row['blocks'] as String?;
    final (cover, blocks) = _readBody(
      blocks: blocksJson == null ? null : jsonDecode(blocksJson) as List,
      cover: row['cover_photo'] as String?,
      legacyContent: row['content'] as String?,
      legacyPhotos: jsonDecode(row['photos'] as String? ?? '[]') as List,
    );
    return Recipe(
      id: row['id'] as int,
      title: row['title'] as String,
      categoryId: row['category_id'] as int?,
      ingredients: _readIngredients(jsonDecode(row['ingredients'] as String? ?? '[]') as List),
      coverPhoto: cover,
      blocks: blocks,
      createdAt: DateTime.fromMillisecondsSinceEpoch(row['created_at'] as int),
      updatedAt: DateTime.fromMillisecondsSinceEpoch(row['updated_at'] as int),
    );
  }

  static List<Ingredient> _readIngredients(List? list) => [
    for (final e in list ?? const []) Ingredient.fromJson(Map<String, dynamic>.from(e as Map)),
  ];

  /// 본문 읽기. [blocks] 가 없으면 이전 형식(내용 한 칸 + 사진 목록)을 변환한다:
  /// 첫 사진 → 대표 사진, 내용 → 글 단락, 나머지 사진 → 그 아래 이미지들.
  static (String?, List<RecipeBlock>) _readBody({
    required List? blocks,
    required String? cover,
    required String? legacyContent,
    required List? legacyPhotos,
  }) {
    if (blocks != null) {
      return (
        cover,
        [for (final b in blocks) ?RecipeBlock.fromJson(Map<String, dynamic>.from(b as Map))],
      );
    }
    final photos = [for (final p in legacyPhotos ?? const []) p.toString()];
    final content = legacyContent?.trim() ?? '';
    return (
      photos.isEmpty ? null : photos.first,
      [if (content.isNotEmpty) TextBlock(content), for (final p in photos.skip(1)) ImageBlock(p)],
    );
  }
}
