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
/// 대표 사진 → 제목 → 카테고리 → 재료 → 내용(글·이미지 단락) 순으로 위에서 아래로 입력한다.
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
  final _rows = <_IngredientRow>[];

  /// 내용: 글 단락과 이미지를 순서대로
  final _blocks = <_BlockEntry>[];

  /// 대표 사진
  String? _cover;

  /// 이번 편집에서 보관소에 새로 넣은 사진 (저장하지 않고 나가면 지운다)
  final _importedPhotos = <String>{};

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
      _categoryId = store.categoryById(r.categoryId)?.id;
      _cover = r.coverPhoto;
      _blocks.addAll(r.blocks.map(_BlockEntry.from));
      for (final i in r.ingredients) {
        _rows.add(_IngredientRow.from(i));
      }
      if (r.ingredients.isNotEmpty) _lastUnit = r.ingredients.last.unit;
    } else {
      _categoryId = widget.initialCategoryId;
    }
    _rows.add(_IngredientRow(unit: _lastUnit));
    if (_blocks.isEmpty) _blocks.add(_BlockEntry.text());
    _titleCtrl.addListener(_markDirty);
  }

  @override
  void dispose() {
    _titleCtrl.dispose();
    for (final r in _rows) {
      r.dispose();
    }
    for (final b in _blocks) {
      b.dispose();
    }
    super.dispose();
  }

  void _markDirty() {
    if (!_dirty) setState(() => _dirty = true);
  }

  // ---------- 사진 ----------

  /// 화면에서 뺀 입력칸은 다음 프레임(위젯이 사라진 뒤)에 정리한다.
  void _disposeLater(VoidCallback dispose) =>
      WidgetsBinding.instance.addPostFrameCallback((_) => dispose());

  Future<ImageSource?> _askSource() => showModalBottomSheet<ImageSource>(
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

  /// 촬영하거나 갤러리에서 고른 사진을 보관소에 넣고 이름을 돌려준다.
  Future<List<String>> _importPhotos({required bool multiple}) async {
    FocusScope.of(context).unfocus();
    final source = await _askSource();
    if (source == null) return const [];
    final picker = ImagePicker();
    try {
      final List<XFile> picked;
      if (multiple && source == ImageSource.gallery) {
        picked = await picker.pickMultiImage(maxWidth: 1600, maxHeight: 1600, imageQuality: 85);
      } else {
        final x = await picker.pickImage(
          source: source,
          maxWidth: 1600,
          maxHeight: 1600,
          imageQuality: 85,
        );
        picked = [?x];
      }
      final names = <String>[];
      for (final x in picked) {
        final name = await ImageStorage.import(x);
        _importedPhotos.add(name);
        names.add(name);
      }
      return names;
    } on PlatformException catch (e) {
      _showMessage('사진을 가져오지 못했어요. 권한을 확인해 주세요. (${e.code})');
      return const [];
    }
  }

  // ---------- 대표 사진 ----------

  Future<void> _pickCover() async {
    final names = await _importPhotos(multiple: false);
    if (names.isEmpty || !mounted) return;
    setState(() {
      _dirty = true;
      _cover = names.first;
    });
  }

  Future<void> _coverOptions() async {
    final action = await showModalBottomSheet<String>(
      context: context,
      showDragHandle: true,
      builder: (ctx) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              leading: const Icon(Icons.swap_horiz),
              title: const Text('대표 사진 변경'),
              onTap: () => Navigator.pop(ctx, 'change'),
            ),
            ListTile(
              leading: const Icon(Icons.delete_outline),
              title: const Text('대표 사진 삭제'),
              onTap: () => Navigator.pop(ctx, 'delete'),
            ),
          ],
        ),
      ),
    );
    if (action == 'change') {
      await _pickCover();
    } else if (action == 'delete') {
      setState(() {
        _dirty = true;
        _cover = null;
      });
    }
  }

  // ---------- 내용 (글·이미지 단락) ----------

  /// 이미지를 내용 맨 아래에 붙인다. 맨 끝이 빈 글 칸이면 그 자리를 이미지로 바꾼다.
  Future<void> _addImageBlocks() async {
    final names = await _importPhotos(multiple: true);
    if (names.isEmpty || !mounted) return;
    setState(() {
      _dirty = true;
      final last = _blocks.lastOrNull;
      if (last != null && last.isBlankText) _disposeLater(_blocks.removeLast().dispose);
      _blocks.addAll(names.map(_BlockEntry.image));
    });
  }

  /// 내용 맨 아래에 새 글 칸을 만든다. 맨 끝이 이미 빈 글 칸이면 그 칸으로 이동한다.
  void _addTextBlock() {
    var target = _blocks.lastOrNull;
    if (target == null || !target.isBlankText) {
      target = _BlockEntry.text();
      setState(() => _blocks.add(target!));
    }
    final focus = target.focus!;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) focus.requestFocus();
    });
  }

  Future<void> _removeBlock(int index) async {
    final b = _blocks[index];
    if (!b.isImage && !b.isBlankText) {
      final ok = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: const Text('단락 삭제'),
          content: const Text('이 단락에 입력한 내용을 지울까요?'),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('취소')),
            FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('삭제')),
          ],
        ),
      );
      if (ok != true || !mounted) return;
    }
    setState(() {
      _dirty = true;
      _disposeLater(_blocks.removeAt(index).dispose);
      if (_blocks.isEmpty) _blocks.add(_BlockEntry.text());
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
      _disposeLater(_rows.removeAt(index).dispose);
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
    final blocks = <RecipeBlock>[
      for (final b in _blocks)
        if (b.isImage)
          ImageBlock(b.photo!)
        else if (b.text!.text.trim().isNotEmpty)
          TextBlock(b.text!.text.trim()),
    ];
    final recipe = Recipe(
      id: _original?.id,
      title: title,
      categoryId: _categoryId,
      ingredients: ingredients,
      coverPhoto: _cover,
      blocks: blocks,
      createdAt: _original?.createdAt,
    );
    // 저장 후 더 이상 쓰지 않는 사진(지웠거나 바꾼 사진)은 보관소에서 지운다.
    final unused = {...?_original?.photos, ..._importedPhotos}.difference(recipe.photos.toSet());
    try {
      await store.saveRecipe(recipe);
      await ImageStorage.deleteAll(unused);
      _importedPhotos.clear();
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
      await ImageStorage.deleteAll(_importedPhotos);
      _importedPhotos.clear();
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
              _coverPicker(theme),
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
                '단위: ml · g · T(큰술) · t(작은술) · 컵 · 개',
                style: theme.textTheme.bodySmall?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
              const SizedBox(height: 20),
              _sectionLabel(
                theme,
                '내용',
                trailing: Text(
                  '글과 이미지를 단락으로 나눠 넣을 수 있어요',
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
              ),
              for (var i = 0; i < _blocks.length; i++) _blockWidget(theme, i),
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton.icon(
                      onPressed: _addImageBlocks,
                      icon: const Icon(Icons.add_photo_alternate_outlined),
                      label: const Text('이미지 추가'),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: OutlinedButton.icon(
                      onPressed: _addTextBlock,
                      icon: const Icon(Icons.notes),
                      label: const Text('내용 추가'),
                    ),
                  ),
                ],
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

  Widget _coverPicker(ThemeData theme) {
    final radius = BorderRadius.circular(16);
    if (_cover == null) {
      return InkWell(
        onTap: _pickCover,
        borderRadius: radius,
        child: Container(
          height: 160,
          decoration: BoxDecoration(
            borderRadius: radius,
            border: Border.all(color: theme.colorScheme.outlineVariant),
          ),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(Icons.add_a_photo_outlined, size: 32, color: theme.colorScheme.primary),
              const SizedBox(height: 8),
              Text('대표 사진 추가', style: theme.textTheme.titleSmall),
              const SizedBox(height: 2),
              Text(
                '목록과 PDF 맨 위에 보여요',
                style: theme.textTheme.bodySmall?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
            ],
          ),
        ),
      );
    }
    return GestureDetector(
      onTap: _coverOptions,
      child: ClipRRect(
        borderRadius: radius,
        child: SizedBox(
          height: 200,
          child: Stack(
            fit: StackFit.expand,
            children: [
              RecipePhoto(_cover),
              Positioned(left: 10, top: 10, child: _badge(theme, '대표 사진')),
              Positioned(right: 10, bottom: 10, child: _badge(theme, '탭해서 변경')),
            ],
          ),
        ),
      ),
    );
  }

  Widget _badge(ThemeData theme, String text) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
    decoration: BoxDecoration(color: Colors.black54, borderRadius: BorderRadius.circular(8)),
    child: Text(text, style: theme.textTheme.labelSmall?.copyWith(color: Colors.white)),
  );

  Widget _blockWidget(ThemeData theme, int index) {
    final b = _blocks[index];
    if (b.isImage) {
      return Padding(
        key: b.key,
        padding: const EdgeInsets.only(bottom: 12),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(12),
          child: SizedBox(
            height: 200,
            child: Stack(
              fit: StackFit.expand,
              children: [
                RecipePhoto(b.photo),
                Positioned(
                  right: 4,
                  top: 4,
                  child: IconButton.filled(
                    tooltip: '이미지 삭제',
                    style: IconButton.styleFrom(backgroundColor: Colors.black54),
                    icon: const Icon(Icons.close, color: Colors.white, size: 20),
                    onPressed: () => _removeBlock(index),
                  ),
                ),
              ],
            ),
          ),
        ),
      );
    }
    final isFirstText = !_blocks.take(index).any((e) => !e.isImage);
    return Padding(
      key: b.key,
      padding: const EdgeInsets.only(bottom: 12),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            child: TextField(
              controller: b.text,
              focusNode: b.focus,
              keyboardType: TextInputType.multiline,
              minLines: _blocks.length == 1 ? 6 : 3,
              maxLines: null,
              onChanged: (_) => _markDirty(),
              decoration: InputDecoration(
                hintText: isFirstText ? '1. 돼지고기를 먼저 볶아요.\n2. 김치를 넣고 함께 볶아요.' : '이어서 내용을 입력하세요',
              ),
            ),
          ),
          if (_blocks.length > 1)
            IconButton(
              tooltip: '단락 삭제',
              visualDensity: VisualDensity.compact,
              icon: const Icon(Icons.close, size: 20),
              onPressed: () => _removeBlock(index),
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
    final unitSelector = _UnitSelector(
      value: row.unit,
      onChanged: (u) => setState(() {
        _dirty = true;
        row.unit = u;
        _lastUnit = u;
      }),
    );
    final deleteButton = IconButton(
      tooltip: '재료 삭제',
      visualDensity: VisualDensity.compact,
      icon: const Icon(Icons.close, size: 20),
      onPressed: () => _removeRow(index),
    );
    return Padding(
      key: row.key,
      padding: const EdgeInsets.only(bottom: 8),
      child: LayoutBuilder(
        builder: (context, constraints) {
          final fields = [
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
          ];
          // 재료 이름 칸이 충분히 남으면 한 줄, 좁은 폰에서는 단위를 아래 줄로 내린다.
          if (constraints.maxWidth >= _UnitSelector.width + _minOneLineRest) {
            return Row(children: [...fields, const SizedBox(width: 6), unitSelector, deleteButton]);
          }
          return Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(children: [...fields, deleteButton]),
              const SizedBox(height: 6),
              unitSelector,
            ],
          );
        },
      ),
    );
  }

  /// 단위를 같은 줄에 둘 때 나머지(재료 이름 최소 120 + 양 64 + 간격 + 삭제 버튼)에 필요한 폭
  static const double _minOneLineRest = 120 + 6 + 64 + 6 + 40;
}

/// 편집 중인 내용 단락: 글(입력칸) 또는 이미지
class _BlockEntry {
  _BlockEntry.text([String text = ''])
    : photo = null,
      text = TextEditingController(text: text),
      focus = FocusNode();

  _BlockEntry.image(String this.photo) : text = null, focus = null;

  factory _BlockEntry.from(RecipeBlock b) => switch (b) {
    TextBlock(:final text) => _BlockEntry.text(text),
    ImageBlock(:final photo) => _BlockEntry.image(photo),
  };

  final key = UniqueKey();
  final String? photo;
  final TextEditingController? text;
  final FocusNode? focus;

  bool get isImage => photo != null;
  bool get isBlankText => text != null && text!.text.trim().isEmpty;

  void dispose() {
    text?.dispose();
    focus?.dispose();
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

/// ml · g · T · t · 컵 · 개 를 한 번 탭으로 고르는 작은 토글
class _UnitSelector extends StatelessWidget {
  const _UnitSelector({required this.value, required this.onChanged});

  static const double _cellWidth = 30;

  /// 테두리를 포함한 전체 폭
  static double get width => IngredientUnit.values.length * _cellWidth + 2;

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
                  width: _cellWidth,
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
