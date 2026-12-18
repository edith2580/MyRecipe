import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';
import 'package:provider/provider.dart';

import '../data/recipe_store.dart';
import '../models/common_ingredients.dart';
import '../models/recipe.dart';
import '../services/image_storage.dart';
import '../widgets/recipe_card.dart';
import 'category_manage_screen.dart';

/// 레시피 추가/수정 화면.
/// 사진 → 제목 → 카테고리 → 재료 → 내용 순으로 위에서 아래로 빠르게 입력할 수 있게 구성했다.
class RecipeEditScreen extends StatefulWidget {
  const RecipeEditScreen({super.key, this.recipeId, this.initialCategoryId});

  /// null 이면 새 레시피
  final int? recipeId;
  final int? initialCategoryId;

  @override
  State<RecipeEditScreen> createState() => _RecipeEditScreenState();
}

class _RecipeEditScreenState extends State<RecipeEditScreen> {
  final _titleCtrl = TextEditingController();
  final _contentCtrl = TextEditingController();
  final _rows = <_IngredientRow>[];
  final _photos = <String>[];

  /// 이번 편집에서 새로 추가한 사진 (취소 시 삭제)
  final _addedPhotos = <String>{};

  /// 기존 사진 중 지운 것 (저장 시 실제 파일 삭제)
  final _removedPhotos = <String>{};

  Recipe? _original;
  int? _categoryId;
  IngredientUnit _lastUnit = IngredientUnit.g;
  bool _dirty = false;
  bool _saving = false;

  bool get _isNew => _original == null;

  @override
  void initState() {
    super.initState();
    final store = context.read<RecipeStore>();
    final r = widget.recipeId == null ? null : store.recipeById(widget.recipeId!);
    _original = r;
    if (r != null) {
      _titleCtrl.text = r.title;
      _contentCtrl.text = r.content;
      _categoryId = store.categoryById(r.categoryId)?.id;
      _photos.addAll(r.photos);
      for (final i in r.ingredients) {
        _rows.add(_IngredientRow.from(i));
      }
      if (r.ingredients.isNotEmpty) _lastUnit = r.ingredients.last.unit;
    } else {
      _categoryId = widget.initialCategoryId;
    }
    _rows.add(_IngredientRow(unit: _lastUnit));
    _titleCtrl.addListener(_markDirty);
    _contentCtrl.addListener(_markDirty);
  }

  @override
  void dispose() {
    _titleCtrl.dispose();
    _contentCtrl.dispose();
    for (final r in _rows) {
      r.dispose();
    }
    super.dispose();
  }

  void _markDirty() {
    if (!_dirty) setState(() => _dirty = true);
  }

  // ---------- 사진 ----------

  Future<void> _addPhoto() async {
    final source = await showModalBottomSheet<ImageSource>(
      context: context,
      showDragHandle: true,
      builder: (ctx) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              leading: const Icon(Icons.photo_camera_outlined),
              title: const Text('사진 촬영'),
              onTap: () => Navigator.pop(ctx, ImageSource.camera),
            ),
            ListTile(
              leading: const Icon(Icons.photo_library_outlined),
              title: const Text('갤러리에서 선택'),
              onTap: () => Navigator.pop(ctx, ImageSource.gallery),
            ),
          ],
        ),
      ),
    );
    if (source == null) return;

    final picker = ImagePicker();
    try {
      final List<XFile> picked;
      if (source == ImageSource.camera) {
        final x = await picker.pickImage(
          source: ImageSource.camera,
          maxWidth: 1600,
          maxHeight: 1600,
          imageQuality: 85,
        );
        picked = [?x];
      } else {
        picked = await picker.pickMultiImage(maxWidth: 1600, maxHeight: 1600, imageQuality: 85);
      }
      for (final x in picked) {
        final name = await ImageStorage.import(x);
        _photos.add(name);
        _addedPhotos.add(name);
      }
      if (picked.isNotEmpty) setState(() => _dirty = true);
    } on PlatformException catch (e) {
      _showMessage('사진을 가져오지 못했어요. 권한을 확인해 주세요. (${e.code})');
    }
  }

  Future<void> _photoOptions(int index) async {
    final action = await showModalBottomSheet<String>(
      context: context,
      showDragHandle: true,
      builder: (ctx) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (index != 0)
              ListTile(
                leading: const Icon(Icons.star_outline),
                title: const Text('대표 사진으로 지정'),
                onTap: () => Navigator.pop(ctx, 'cover'),
              ),
            ListTile(
              leading: const Icon(Icons.delete_outline),
              title: const Text('사진 삭제'),
              onTap: () => Navigator.pop(ctx, 'delete'),
            ),
          ],
        ),
      ),
    );
    if (action == null) return;
    setState(() {
      _dirty = true;
      final name = _photos.removeAt(index);
      if (action == 'cover') {
        _photos.insert(0, name);
      } else if (_addedPhotos.remove(name)) {
        ImageStorage.delete(name);
      } else {
        _removedPhotos.add(name);
      }
    });
  }

  // ---------- 재료 ----------

  void _addRow({bool focus = true}) {
    final row = _IngredientRow(unit: _lastUnit);
    setState(() => _rows.add(row));
    if (focus) {
      WidgetsBinding.instance.addPostFrameCallback((_) => row.nameFocus.requestFocus());
    }
  }

  void _removeRow(int index) {
    setState(() {
      _dirty = true;
      _rows.removeAt(index).dispose();
      if (_rows.isEmpty) _rows.add(_IngredientRow(unit: _lastUnit));
    });
  }

  void _goToNextRow(int index) {
    if (index == _rows.length - 1) {
      _addRow();
      return;
    }
    final next = _rows[index + 1];
    // 자주 쓰는 재료로 이름만 채워진 줄이면 바로 분량 칸으로
    if (next.name.text.trim().isNotEmpty && next.amount.text.trim().isEmpty) {
      next.amountFocus.requestFocus();
    } else {
      next.nameFocus.requestFocus();
    }
  }

  /// 자주 쓰는 재료 선택 창을 열고, 고른 재료를 재료 목록에 추가한다.
  Future<void> _pickCommonIngredients() async {
    FocusScope.of(context).unfocus();
    final existing = {for (final r in _rows) r.name.text.trim()};
    final picked = await showModalBottomSheet<List<(String, IngredientUnit)>>(
      context: context,
      showDragHandle: true,
      isScrollControlled: true,
      builder: (_) => _CommonIngredientSheet(existing: existing),
    );
    if (picked == null || picked.isEmpty || !mounted) return;

    // 끝에 있는 빈 줄부터 채우고, 모자라면 줄을 늘린다.
    var slot = _rows.length;
    while (slot > 0 && _rows[slot - 1].isBlank) {
      slot--;
    }
    final firstNew = slot;
    setState(() {
      _dirty = true;
      for (final (name, unit) in picked) {
        if (slot < _rows.length) {
          _rows[slot]
            ..name.text = name
            ..unit = unit;
        } else {
          _rows.add(_IngredientRow(name: name, unit: unit));
        }
        slot++;
      }
      if (!_rows.last.isBlank) _rows.add(_IngredientRow(unit: _lastUnit));
    });
    // 바로 분량을 입력할 수 있게 첫 번째로 추가한 재료의 분량 칸으로 이동
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _rows[firstNew].amountFocus.requestFocus();
    });
  }

  /// 재료 이름 칸에서 완료를 누르면: "간장 2T" 형태면 자동으로 나눠 넣고 다음 줄로,
  /// 아니면 분량 칸으로 이동.
  void _onNameSubmitted(int index) {
    final row = _rows[index];
    final parsed = Ingredient.tryParse(row.name.text);
    if (parsed != null) {
      setState(() {
        row.name.text = parsed.name;
        row.amount.text = parsed.amount;
        row.unit = parsed.unit;
        _lastUnit = parsed.unit;
      });
      _goToNextRow(index);
    } else {
      row.amountFocus.requestFocus();
    }
  }

  // ---------- 저장 ----------

  Future<void> _save() async {
    final title = _titleCtrl.text.trim();
    if (title.isEmpty) {
      _showMessage('요리 이름을 입력해 주세요.');
      return;
    }
    setState(() => _saving = true);
    final store = context.read<RecipeStore>();
    final ingredients = [
      for (final r in _rows)
        if (r.name.text.trim().isNotEmpty || r.amount.text.trim().isNotEmpty)
          Ingredient(name: r.name.text.trim(), amount: r.amount.text.trim(), unit: r.unit),
    ];
    final recipe = Recipe(
      id: _original?.id,
      title: title,
      categoryId: _categoryId,
      ingredients: ingredients,
      content: _contentCtrl.text.trimRight(),
      photos: [..._photos],
      createdAt: _original?.createdAt,
    );
    try {
      await store.saveRecipe(recipe);
      await ImageStorage.deleteAll(_removedPhotos);
      _addedPhotos.clear();
      _closeWith(recipe);
    } catch (e) {
      setState(() => _saving = false);
      _showMessage('저장하지 못했어요: $e');
    }
  }

  Future<void> _confirmDiscard() async {
    final discard = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('작성 중인 내용이 있어요'),
        content: const Text('저장하지 않고 나갈까요?'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('계속 작성')),
          TextButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('나가기')),
        ],
      ),
    );
    if (discard == true && mounted) {
      await ImageStorage.deleteAll(_addedPhotos);
      _addedPhotos.clear();
      _closeWith(null);
    }
  }

  /// PopScope 의 canPop 이 갱신된 다음 프레임에 화면을 닫는다.
  void _closeWith(Object? result) {
    if (!mounted) return;
    setState(() => _dirty = false);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) Navigator.of(context).pop(result);
    });
  }

  void _showMessage(String text) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(text)));
  }

  // ---------- UI ----------

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return PopScope(
      canPop: !_dirty,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _confirmDiscard();
      },
      child: Scaffold(
        appBar: AppBar(
          title: Text(_isNew ? '새 레시피' : '레시피 수정'),
          actions: [
            Padding(
              padding: const EdgeInsets.only(right: 8),
              child: FilledButton.icon(
                onPressed: _saving ? null : _save,
                icon: _saving
                    ? const SizedBox.square(
                        dimension: 16,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : const Icon(Icons.check),
                label: const Text('저장'),
              ),
            ),
          ],
        ),
        body: GestureDetector(
          onTap: () => FocusScope.of(context).unfocus(),
          child: ListView(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 48),
            children: [
              _photoStrip(theme),
              const SizedBox(height: 20),
              TextField(
                controller: _titleCtrl,
                autofocus: _isNew,
                textInputAction: TextInputAction.next,
                style: theme.textTheme.titleMedium,
                decoration: const InputDecoration(labelText: '요리 이름', hintText: '예) 엄마표 김치찌개'),
              ),
              const SizedBox(height: 20),
              _sectionLabel(theme, '카테고리'),
              _categoryChips(),
              const SizedBox(height: 20),
              _sectionLabel(
                theme,
                '재료',
                trailing: Text(
                  '"간장 2T"처럼 한 번에 입력해도 돼요',
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
              ),
              for (var i = 0; i < _rows.length; i++) _ingredientRow(i),
              Wrap(
                spacing: 8,
                children: [
                  TextButton.icon(
                    onPressed: _addRow,
                    icon: const Icon(Icons.add),
                    label: const Text('재료 추가'),
                  ),
                  TextButton.icon(
                    onPressed: _pickCommonIngredients,
                    icon: const Icon(Icons.playlist_add),
                    label: const Text('자주 쓰는 재료'),
                  ),
                ],
              ),
              Text(
                '단위: ml · g · T(큰술) · t(작은술)',
                style: theme.textTheme.bodySmall?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
              const SizedBox(height: 20),
              _sectionLabel(theme, '내용'),
              TextField(
                controller: _contentCtrl,
                keyboardType: TextInputType.multiline,
                minLines: 8,
                maxLines: null,
                decoration: const InputDecoration(
                  hintText: '1. 돼지고기를 먼저 볶아요.\n2. 김치를 넣고 함께 볶아요.\n3. 물을 붓고 20분 끓여요.',
                  alignLabelWithHint: true,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _sectionLabel(ThemeData theme, String text, {Widget? trailing}) => Padding(
    padding: const EdgeInsets.only(bottom: 8),
    child: Row(
      children: [
        Text(text, style: theme.textTheme.titleSmall?.copyWith(fontWeight: FontWeight.bold)),
        const SizedBox(width: 8),
        if (trailing != null) Expanded(child: trailing),
      ],
    ),
  );

  Widget _photoStrip(ThemeData theme) {
    return SizedBox(
      height: 104,
      child: ListView(
        scrollDirection: Axis.horizontal,
        children: [
          InkWell(
            onTap: _addPhoto,
            borderRadius: BorderRadius.circular(12),
            child: Container(
              width: 104,
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: theme.colorScheme.outlineVariant),
              ),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(Icons.add_a_photo_outlined, color: theme.colorScheme.primary),
                  const SizedBox(height: 6),
                  Text('사진 추가', style: theme.textTheme.labelMedium),
                ],
              ),
            ),
          ),
          for (var i = 0; i < _photos.length; i++)
            Padding(
              padding: const EdgeInsets.only(left: 8),
              child: GestureDetector(
                onTap: () => _photoOptions(i),
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(12),
                  child: SizedBox(
                    width: 104,
                    child: Stack(
                      fit: StackFit.expand,
                      children: [
                        RecipePhoto(_photos[i], cacheWidth: 300),
                        if (i == 0)
                          Positioned(
                            left: 6,
                            top: 6,
                            child: Container(
                              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                              decoration: BoxDecoration(
                                color: theme.colorScheme.primary,
                                borderRadius: BorderRadius.circular(6),
                              ),
                              child: Text(
                                '대표',
                                style: theme.textTheme.labelSmall?.copyWith(
                                  color: theme.colorScheme.onPrimary,
                                ),
                              ),
                            ),
                          ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }

  Widget _categoryChips() {
    final store = context.watch<RecipeStore>();
    return Wrap(
      spacing: 8,
      runSpacing: 4,
      children: [
        for (final c in store.categories)
          ChoiceChip(
            label: Text(c.name),
            selected: _categoryId == c.id,
            onSelected: (sel) => setState(() {
              _dirty = true;
              _categoryId = sel ? c.id : null;
            }),
          ),
        ActionChip(
          avatar: const Icon(Icons.add, size: 18),
          label: const Text('새 카테고리'),
          onPressed: () async {
            final c = await addCategoryDialog(context);
            if (c != null) {
              setState(() {
                _dirty = true;
                _categoryId = c.id;
              });
            }
          },
        ),
      ],
    );
  }

  Widget _ingredientRow(int index) {
    final row = _rows[index];
    return Padding(
      key: row.key,
      padding: const EdgeInsets.only(bottom: 8),
      child: Row(
        children: [
          Expanded(
            child: TextField(
              controller: row.name,
              focusNode: row.nameFocus,
              textInputAction: TextInputAction.next,
              onChanged: (_) => _markDirty(),
              onSubmitted: (_) => _onNameSubmitted(index),
              decoration: const InputDecoration(hintText: '재료', isDense: true),
            ),
          ),
          const SizedBox(width: 6),
          SizedBox(
            width: 64,
            child: TextField(
              controller: row.amount,
              focusNode: row.amountFocus,
              textAlign: TextAlign.center,
              keyboardType: const TextInputType.numberWithOptions(decimal: true),
              textInputAction: TextInputAction.next,
              inputFormatters: [FilteringTextInputFormatter.allow(RegExp(r'[0-9./~]'))],
              onChanged: (_) => _markDirty(),
              onSubmitted: (_) => _goToNextRow(index),
              decoration: const InputDecoration(
                hintText: '양',
                isDense: true,
                // 기본 좌우 여백(12)으로는 세 자리 숫자가 잘려서 줄인다.
                contentPadding: EdgeInsets.symmetric(horizontal: 4, vertical: 12),
              ),
            ),
          ),
          const SizedBox(width: 6),
          _UnitSelector(
            value: row.unit,
            onChanged: (u) => setState(() {
              _dirty = true;
              row.unit = u;
              _lastUnit = u;
            }),
          ),
          IconButton(
            tooltip: '재료 삭제',
            visualDensity: VisualDensity.compact,
            icon: const Icon(Icons.close, size: 20),
            onPressed: () => _removeRow(index),
          ),
        ],
      ),
    );
  }
}

class _IngredientRow {
  _IngredientRow({String name = '', String amount = '', this.unit = IngredientUnit.g})
    : name = TextEditingController(text: name),
      amount = TextEditingController(text: amount);

  factory _IngredientRow.from(Ingredient i) =>
      _IngredientRow(name: i.name, amount: i.amount, unit: i.unit);

  final key = UniqueKey();
  final TextEditingController name;
  final TextEditingController amount;
  final nameFocus = FocusNode();
  final amountFocus = FocusNode();
  IngredientUnit unit;

  bool get isBlank => name.text.trim().isEmpty && amount.text.trim().isEmpty;

  void dispose() {
    name.dispose();
    amount.dispose();
    nameFocus.dispose();
    amountFocus.dispose();
  }
}

/// ml · g · T · t 를 한 번 탭으로 고르는 작은 토글
class _UnitSelector extends StatelessWidget {
  const _UnitSelector({required this.value, required this.onChanged});

  final IngredientUnit value;
  final ValueChanged<IngredientUnit> onChanged;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Container(
      height: 40,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: scheme.outline),
      ),
      clipBehavior: Clip.antiAlias,
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          for (final u in IngredientUnit.values)
            Tooltip(
              message: u.koreanName,
              child: InkWell(
                onTap: () => onChanged(u),
                child: Container(
                  width: 30,
                  alignment: Alignment.center,
                  color: u == value ? scheme.primary : null,
                  child: Text(
                    u.symbol,
                    style: TextStyle(
                      fontWeight: FontWeight.w600,
                      color: u == value ? scheme.onPrimary : scheme.onSurfaceVariant,
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

/// 자주 쓰는 재료를 여러 개 골라 한 번에 추가하는 창
class _CommonIngredientSheet extends StatefulWidget {
  const _CommonIngredientSheet({required this.existing});

  /// 이미 재료 목록에 있는 이름 (중복 추가 방지)
  final Set<String> existing;

  @override
  State<_CommonIngredientSheet> createState() => _CommonIngredientSheetState();
}

class _CommonIngredientSheetState extends State<_CommonIngredientSheet> {
  final _selected = <String>{};

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final count = _selected.length;
    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 0, 20, 16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('자주 쓰는 재료', style: theme.textTheme.titleMedium),
            const SizedBox(height: 4),
            Text(
              '추가할 재료를 모두 고르세요. 분량은 추가한 뒤 입력해요.',
              style: theme.textTheme.bodySmall?.copyWith(color: theme.colorScheme.onSurfaceVariant),
            ),
            const SizedBox(height: 16),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final (name, unit) in commonIngredients)
                  if (widget.existing.contains(name))
                    FilterChip(label: Text('$name (추가됨)'), selected: false, onSelected: null)
                  else
                    FilterChip(
                      label: Text(name),
                      tooltip: '기본 단위 ${unit.symbol}(${unit.koreanName})',
                      // 체크 표시가 붙으면 칩 폭이 바뀌어 줄바꿈이 달라지므로 색으로만 표시
                      showCheckmark: false,
                      selected: _selected.contains(name),
                      onSelected: (on) => setState(() {
                        on ? _selected.add(name) : _selected.remove(name);
                      }),
                    ),
              ],
            ),
            const SizedBox(height: 20),
            Row(
              children: [
                TextButton(onPressed: () => Navigator.pop(context), child: const Text('취소')),
                const Spacer(),
                FilledButton.icon(
                  onPressed: count == 0
                      ? null
                      : () => Navigator.pop(context, [
                          // 목록 순서대로 추가
                          for (final item in commonIngredients)
                            if (_selected.contains(item.$1)) item,
                        ]),
                  icon: const Icon(Icons.add),
                  label: Text(count == 0 ? '추가' : '$count개 추가'),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
