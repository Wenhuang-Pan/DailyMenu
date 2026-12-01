import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';

import '../../core/constants/dish_tags.dart';
import '../../core/services/image_store.dart';
import '../../core/theme/app_palette.dart';
import '../../core/theme/app_theme.dart';
import '../../data/models/dish.dart';
import '../../widgets/common.dart';

/// 菜谱编辑页：新建与编辑共用。
///
/// 保存时通过 `Navigator.pop(context, dish)` 把结果交回调用方。
class DishEditPage extends StatefulWidget {
  const DishEditPage({super.key, this.original});

  /// 为空表示新建。
  final Dish? original;

  @override
  State<DishEditPage> createState() => _DishEditPageState();
}

class _IngredientInput {
  _IngredientInput({String name = '', String amount = '', String unit = 'g'})
      : nameController = TextEditingController(text: name),
        amountController = TextEditingController(text: amount),
        unitController = TextEditingController(text: unit);

  final TextEditingController nameController;
  final TextEditingController amountController;
  final TextEditingController unitController;

  void dispose() {
    nameController.dispose();
    amountController.dispose();
    unitController.dispose();
  }
}

class _StepInput {
  _StepInput({String text = '', String minutes = '', this.imagePath})
      : textController = TextEditingController(text: text),
        minutesController = TextEditingController(text: minutes);

  final TextEditingController textController;
  final TextEditingController minutesController;

  /// 该步骤配图路径，编辑中可变。
  String? imagePath;

  int? get minutes {
    final int? value = int.tryParse(minutesController.text.trim());
    if (value == null || value <= 0) {
      return null;
    }
    return value;
  }

  void dispose() {
    textController.dispose();
    minutesController.dispose();
  }
}

class _DishEditPageState extends State<DishEditPage> {
  final GlobalKey<FormState> _formKey = GlobalKey<FormState>();

  late final TextEditingController _nameController;
  late final TextEditingController _minutesController;
  late final TextEditingController _kcalController;
  late final TextEditingController _tagsController;

  late DishCategory _category;
  late String _difficulty;
  late bool _spicy;
  late Set<String> _selectedTags;
  late List<_IngredientInput> _ingredients;
  late List<_StepInput> _steps;

  /// 封面图路径。
  String? _coverPath;

  /// 本次编辑新选入的图片，用于「取消编辑」时清理未保存的文件。
  final Set<String> _pickedImages = <String>{};

  /// 已保存：dispose 时不再清理新图片。
  bool _saved = false;

  static const List<String> _difficulties = <String>['简单', '中等', '较难'];

  bool get _isEditing => widget.original != null;

  @override
  void initState() {
    super.initState();
    final Dish? dish = widget.original;
    _nameController = TextEditingController(text: dish?.name ?? '');
    _minutesController = TextEditingController(text: (dish?.minutes ?? 20).toString());
    _kcalController = TextEditingController(text: (dish?.kcal ?? 200).toString());
    final List<String> tags = (dish?.tags ?? const <String>[]).map(normalizeDishTag).toList();
    _selectedTags = tags.where(presetDishTags.contains).toSet();
    _tagsController = TextEditingController(
      text: tags.where((String tag) => !presetDishTags.contains(tag)).toSet().join('、'),
    );
    _category = dish?.category ?? DishCategory.veg;
    _difficulty = dish?.difficulty ?? '简单';
    _spicy = dish?.spicy ?? false;
    _ingredients = dish == null
        ? <_IngredientInput>[_IngredientInput()]
        : dish.ingredients
            .map(
              (Ingredient e) => _IngredientInput(
                name: e.name,
                amount: formatDishAmount(e.amount),
                unit: e.unit,
              ),
            )
            .toList();

    final List<DishStep> steps = dish?.steps ?? const <DishStep>[];
    _coverPath = dish?.imagePath;
    _steps = steps.isEmpty
        ? <_StepInput>[_StepInput()]
        : steps
            .map((DishStep step) => _StepInput(
                  text: step.text,
                  minutes: step.minutes?.toString() ?? '',
                  imagePath: step.imagePath,
                ))
            .toList();
  }

  @override
  void dispose() {
    _nameController.dispose();
    _minutesController.dispose();
    _kcalController.dispose();
    _tagsController.dispose();
    for (final _IngredientInput input in _ingredients) {
      input.dispose();
    }
    for (final _StepInput step in _steps) {
      step.dispose();
    }
    // WHY: 没点保存就退出时，本次新选入的图片永远不会被引用，留着只会占空间
    if (!_saved) {
      for (final String path in _pickedImages) {
        ImageStore.remove(path);
      }
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final AppPalette p = context.palette;

    return Scaffold(
      appBar: AppBar(
        title: Text(_isEditing ? '编辑菜谱' : '新建菜谱',
            style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w600)),
        actions: <Widget>[
          TextButton(
            onPressed: _save,
            child: Text('保存', style: TextStyle(fontSize: 14, color: p.primary, fontWeight: FontWeight.w600)),
          ),
        ],
      ),
      body: Form(
        key: _formKey,
        child: ListView(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
          children: <Widget>[
            TextFormField(
              controller: _nameController,
              decoration: _decoration(context, '菜名'),
              validator: (String? value) =>
                  (value == null || value.trim().isEmpty) ? '菜名不能为空' : null,
            ),
            const SizedBox(height: 16),
            _label(context, '封面图'),
            _buildCoverPicker(context),
            const SizedBox(height: 16),
            _label(context, '分类'),
            Wrap(
              spacing: 8,
              children: DishCategory.values
                  .map((DishCategory c) => _ChoicePill(
                        label: c.label,
                        selected: _category == c,
                        onTap: () => setState(() => _category = c),
                      ))
                  .toList(),
            ),
            const SizedBox(height: 16),
            Row(
              children: <Widget>[
                Expanded(
                  child: TextFormField(
                    controller: _minutesController,
                    keyboardType: TextInputType.number,
                    inputFormatters: <TextInputFormatter>[FilteringTextInputFormatter.digitsOnly],
                    decoration: _decoration(context, '耗时（分钟）'),
                    validator: (String? value) =>
                        (int.tryParse(value ?? '') ?? 0) <= 0 ? '请输入有效分钟数' : null,
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: TextFormField(
                    controller: _kcalController,
                    keyboardType: TextInputType.number,
                    inputFormatters: <TextInputFormatter>[FilteringTextInputFormatter.digitsOnly],
                    decoration: _decoration(context, '热量（kcal）'),
                    validator: (String? value) =>
                        (int.tryParse(value ?? '') ?? 0) <= 0 ? '请输入有效热量' : null,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 16),
            _label(context, '难度'),
            Wrap(
              spacing: 8,
              children: _difficulties
                  .map((String d) => _ChoicePill(
                        label: d,
                        selected: _difficulty == d,
                        onTap: () => setState(() => _difficulty = d),
                      ))
                  .toList(),
            ),
            const SizedBox(height: 8),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: Text('偏辣', style: TextStyle(fontSize: 13, color: p.text)),
              value: _spicy,
              activeThumbColor: p.primary,
              onChanged: (bool value) => setState(() => _spicy = value),
            ),
            const SizedBox(height: 8),
            _label(context, '标签'),
            Wrap(
              spacing: 6,
              runSpacing: 6,
              children: <Widget>[
                for (final String tag in presetDishTags)
                  _ChoicePill(
                    label: tag,
                    selected: _selectedTags.contains(tag),
                    onTap: () => setState(() {
                      if (!_selectedTags.remove(tag)) {
                        _selectedTags.add(tag);
                      }
                    }),
                  ),
              ],
            ),
            const SizedBox(height: 8),
            TextFormField(
              controller: _tagsController,
              decoration: _decoration(context, '其他标签（用、分隔，能选上面的就尽量选）'),
            ),
            const SizedBox(height: 20),
            Row(
              children: <Widget>[
                _label(context, '步骤'),
                const Spacer(),
                TextButton.icon(
                  onPressed: () => setState(() => _steps.add(_StepInput())),
                  icon: const Icon(Icons.add, size: 16),
                  label: const Text('添加步骤', style: TextStyle(fontSize: 12)),
                  style: TextButton.styleFrom(
                    foregroundColor: p.accent,
                    padding: EdgeInsets.zero,
                    minimumSize: Size.zero,
                    tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 6),
            for (int i = 0; i < _steps.length; i++)
              Padding(
                padding: const EdgeInsets.only(bottom: 10),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Container(
                      width: 22,
                      height: 22,
                      margin: const EdgeInsets.only(top: 12),
                      alignment: Alignment.center,
                      decoration: BoxDecoration(color: p.chip, borderRadius: BorderRadius.circular(999)),
                      child: Text('${i + 1}', style: TextStyle(fontSize: 11, color: p.sub)),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: <Widget>[
                          TextFormField(
                            controller: _steps[i].textController,
                            maxLines: null,
                            decoration: _decoration(context, '第 ${i + 1} 步'),
                          ),
                          const SizedBox(height: 4),
                          Row(
                            children: <Widget>[
                              Icon(Icons.timer_outlined, size: 13, color: p.sub),
                              const SizedBox(width: 4),
                              SizedBox(
                                width: 52,
                                child: TextFormField(
                                  controller: _steps[i].minutesController,
                                  keyboardType: TextInputType.number,
                                  inputFormatters: <TextInputFormatter>[
                                    FilteringTextInputFormatter.digitsOnly,
                                  ],
                                  style: TextStyle(fontSize: 12, color: p.text),
                                  decoration: _decoration(context, '分钟').copyWith(
                                    isDense: true,
                                    contentPadding:
                                        const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
                                  ),
                                ),
                              ),
                              const SizedBox(width: 6),
                              Text(
                                '该步建议时长，留空则不计时',
                                style: TextStyle(fontSize: 10.5, color: p.sub),
                              ),
                            ],
                          ),
                          const SizedBox(height: 6),
                          _buildStepPhoto(context, _steps[i]),
                        ],
                      ),
                    ),
                    IconButton(
                      onPressed: _steps.length == 1
                          ? null
                          : () => setState(() {
                                _steps.removeAt(i).dispose();
                              }),
                      icon: Icon(Icons.remove_circle_outline, size: 18, color: p.sub),
                    ),
                  ],
                ),
              ),
            const SizedBox(height: 20),
            Row(
              children: <Widget>[
                _label(context, '食材'),
                const Spacer(),
                TextButton.icon(
                  onPressed: () => setState(() => _ingredients.add(_IngredientInput())),
                  icon: const Icon(Icons.add, size: 16),
                  label: const Text('添加食材', style: TextStyle(fontSize: 12)),
                  style: TextButton.styleFrom(
                    foregroundColor: p.accent,
                    padding: EdgeInsets.zero,
                    minimumSize: Size.zero,
                    tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 6),
            for (int i = 0; i < _ingredients.length; i++)
              Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: Row(
                  children: <Widget>[
                    Expanded(
                      flex: 4,
                      child: TextFormField(
                        controller: _ingredients[i].nameController,
                        decoration: _decoration(context, '食材'),
                      ),
                    ),
                    const SizedBox(width: 6),
                    Expanded(
                      flex: 2,
                      child: TextFormField(
                        controller: _ingredients[i].amountController,
                        keyboardType: const TextInputType.numberWithOptions(decimal: true),
                        decoration: _decoration(context, '数量'),
                      ),
                    ),
                    const SizedBox(width: 6),
                    Expanded(
                      flex: 2,
                      child: TextFormField(
                        controller: _ingredients[i].unitController,
                        decoration: _decoration(context, '单位'),
                      ),
                    ),
                    IconButton(
                      onPressed: _ingredients.length == 1
                          ? null
                          : () => setState(() {
                                _ingredients.removeAt(i).dispose();
                              }),
                      icon: Icon(Icons.remove_circle_outline, size: 18, color: p.sub),
                    ),
                  ],
                ),
              ),
          ],
        ),
      ),
    );
  }

  InputDecoration _decoration(BuildContext context, String hint) {
    final AppPalette p = context.palette;
    return InputDecoration(
      isDense: true,
      hintText: hint,
      hintStyle: TextStyle(fontSize: 12.5, color: p.sub),
      filled: true,
      fillColor: p.surface,
      contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(10),
        borderSide: BorderSide(color: p.border),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(10),
        borderSide: BorderSide(color: p.primary),
      ),
      errorBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(10),
        borderSide: BorderSide(color: p.danger),
      ),
      focusedErrorBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(10),
        borderSide: BorderSide(color: p.danger),
      ),
    );
  }

  /// 封面图选择区：无图时是虚线风格的添加位，有图则显示预览并可删除。
  Widget _buildCoverPicker(BuildContext context) {
    final AppPalette p = context.palette;
    final bool hasImage = _coverPath != null;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        GestureDetector(
          onTap: _pickCover,
          child: Container(
            width: double.infinity,
            height: 150,
            clipBehavior: Clip.antiAlias,
            decoration: BoxDecoration(
              color: p.chip,
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: p.border),
            ),
            child: Stack(
              fit: StackFit.expand,
              children: <Widget>[
                LocalDishPhoto(
                  path: _coverPath,
                  fallback: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: <Widget>[
                      Icon(Icons.add_photo_alternate_outlined, size: 26, color: p.sub),
                      const SizedBox(height: 6),
                      Text('添加封面图', style: TextStyle(fontSize: 12, color: p.sub)),
                    ],
                  ),
                ),
                Positioned(
                  right: 8,
                  bottom: 8,
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                    decoration: BoxDecoration(
                      color: Colors.black.withValues(alpha: 0.45),
                      borderRadius: BorderRadius.circular(999),
                    ),
                    child: Text(
                      hasImage ? '点击更换' : '支持拍照或相册',
                      style: const TextStyle(fontSize: 10.5, color: Colors.white),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
        if (hasImage)
          Align(
            alignment: Alignment.centerRight,
            child: TextButton.icon(
              onPressed: _removeCover,
              icon: const Icon(Icons.delete_outline, size: 15),
              label: const Text('移除封面', style: TextStyle(fontSize: 12)),
              style: TextButton.styleFrom(
                foregroundColor: p.danger,
                padding: EdgeInsets.zero,
                minimumSize: Size.zero,
                tapTargetSize: MaterialTapTargetSize.shrinkWrap,
              ),
            ),
          ),
      ],
    );
  }

  /// 单个步骤的配图位：40×40 缩略图，未配图时显示加号。
  Widget _buildStepPhoto(BuildContext context, _StepInput step) {
    final AppPalette p = context.palette;
    final bool hasImage = step.imagePath != null;
    return Row(
      children: <Widget>[
        GestureDetector(
          onTap: () async {
            final String? path = await _pickImage();
            if (path != null && mounted) {
              setState(() => step.imagePath = path);
            }
          },
          child: Container(
            width: 40,
            height: 40,
            clipBehavior: Clip.antiAlias,
            decoration: BoxDecoration(
              color: p.chip,
              borderRadius: BorderRadius.circular(8),
              border: Border.all(color: p.border),
            ),
            child: LocalDishPhoto(
              path: step.imagePath,
              fallback: Icon(Icons.add_a_photo_outlined, size: 15, color: p.sub),
            ),
          ),
        ),
        const SizedBox(width: 6),
        if (hasImage)
          InkWell(
            onTap: () => _removeStepPhoto(step),
            child: Text('移除配图', style: TextStyle(fontSize: 10.5, color: p.danger)),
          )
        else
          Text('给这一步配张图（可选）', style: TextStyle(fontSize: 10.5, color: p.sub)),
      ],
    );
  }

  /// 弹出图片来源选择：拍照 / 相册。
  Future<String?> _pickImage() async {
    final ImageSource? source = await showModalBottomSheet<ImageSource>(
      context: context,
      builder: (BuildContext sheetContext) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            ListTile(
              leading: const Icon(Icons.photo_camera_outlined),
              title: const Text('拍照', style: TextStyle(fontSize: 14)),
              onTap: () => Navigator.pop(sheetContext, ImageSource.camera),
            ),
            ListTile(
              leading: const Icon(Icons.photo_library_outlined),
              title: const Text('从相册选择', style: TextStyle(fontSize: 14)),
              onTap: () => Navigator.pop(sheetContext, ImageSource.gallery),
            ),
          ],
        ),
      ),
    );
    if (source == null || !mounted) {
      return null;
    }
    final String? path = await ImageStore.pickAndSave(source: source);
    if (path == null) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('未能获取图片，请检查相机/相册权限后重试')),
        );
      }
      return null;
    }
    _pickedImages.add(path);
    return path;
  }

  Future<void> _pickCover() async {
    final String? path = await _pickImage();
    if (path == null || !mounted) {
      return;
    }
    final String? old = _coverPath;
    setState(() => _coverPath = path);
    if (old != null) {
      _disposeImage(old);
    }
  }

  void _removeCover() {
    final String? old = _coverPath;
    setState(() => _coverPath = null);
    if (old != null) {
      _disposeImage(old);
    }
  }

  void _removeStepPhoto(_StepInput step) {
    final String? old = step.imagePath;
    setState(() => step.imagePath = null);
    if (old != null) {
      _disposeImage(old);
    }
  }

  /// 删除不再引用的图片：本次新选的立即删，原有图片留到保存时统一清理。
  ///
  /// WHY: 编辑中移除后又点取消，原菜谱仍引用旧图，提前删会造成图片丢失。
  void _disposeImage(String path) {
    if (_pickedImages.remove(path)) {
      ImageStore.remove(path);
    }
  }

  Widget _label(BuildContext context, String text) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Text(
        text,
        style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600, color: context.palette.text),
      ),
    );
  }

  void _save() {
    if (!(_formKey.currentState?.validate() ?? false)) {
      return;
    }

    final List<Ingredient> ingredients = _ingredients
        .where((_IngredientInput e) => e.nameController.text.trim().isNotEmpty)
        .map(
          (_IngredientInput e) => Ingredient(
            name: e.nameController.text.trim(),
            amount: double.tryParse(e.amountController.text.trim()) ?? 1,
            unit: e.unitController.text.trim().isEmpty ? 'g' : e.unitController.text.trim(),
          ),
        )
        .toList();

    if (ingredients.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('请至少填写一种食材')),
      );
      return;
    }

    // WHY: 预置标签 + 自定义标签合并去重，再按别名表归并，避免同义标签分裂
    final List<String> tags = <String>{
      ..._selectedTags,
      ..._tagsController.text
          .split(RegExp(r'[、,，]'))
          .map(normalizeDishTag)
          .where((String e) => e.isNotEmpty),
    }.toList();

    final Dish dish = Dish(
      id: widget.original?.id ?? 'd_${DateTime.now().microsecondsSinceEpoch}',
      name: _nameController.text.trim(),
      category: _category,
      minutes: int.parse(_minutesController.text.trim()),
      difficulty: _difficulty,
      kcal: int.parse(_kcalController.text.trim()),
      spicy: _spicy,
      tags: tags,
      ingredients: ingredients,
      imagePath: _coverPath,
      steps: _steps
          .where((_StepInput step) => step.textController.text.trim().isNotEmpty)
          .map((_StepInput step) => DishStep(
                step.textController.text.trim(),
                minutes: step.minutes,
                imagePath: step.imagePath,
              ))
          .toList(),
    );

    _saved = true;
    _cleanupUnusedOriginals(dish);
    Navigator.of(context).pop(dish);
  }

  /// 删除被替换/移除的旧图片文件（只处理应用目录内的图）。
  ///
  /// WHY: 不清理的话，每次换封面都会在私有目录留一份孤儿文件，占用逐年累积。
  void _cleanupUnusedOriginals(Dish saved) {
    final Dish? original = widget.original;
    if (original == null) {
      return;
    }
    final Set<String> keep = <String>{
      if (saved.imagePath != null) saved.imagePath!,
      for (final DishStep step in saved.steps)
        if (step.imagePath != null) step.imagePath!,
    };
    final Set<String> before = <String>{
      if (original.imagePath != null) original.imagePath!,
      for (final DishStep step in original.steps)
        if (step.imagePath != null) step.imagePath!,
    };
    for (final String path in before.difference(keep)) {
      ImageStore.remove(path);
    }
  }
}

/// 数量展示：整数不带小数点。
String formatDishAmount(double value) {
  return value == value.roundToDouble() ? value.round().toString() : value.toStringAsFixed(1);
}

class _ChoicePill extends StatelessWidget {
  const _ChoicePill({required this.label, required this.selected, required this.onTap});

  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final AppPalette p = context.palette;
    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
        decoration: BoxDecoration(
          color: selected ? p.primary : p.chip,
          borderRadius: BorderRadius.circular(999),
        ),
        child: Text(
          label,
          style: TextStyle(
            fontSize: 12,
            fontWeight: selected ? FontWeight.w600 : FontWeight.w400,
            color: selected ? p.onPrimary : p.sub,
          ),
        ),
      ),
    );
  }
}
