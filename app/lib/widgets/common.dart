import 'dart:io';

import 'package:flutter/material.dart';

import '../core/services/image_store.dart';
import '../core/theme/app_palette.dart';
import '../core/theme/app_theme.dart';
import '../data/models/dish.dart';

/// 统一卡片容器：表面色 + 1px 描边 + 16 圆角。
class AppCard extends StatelessWidget {
  const AppCard({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.all(14),
  });

  final Widget child;
  final EdgeInsets padding;

  @override
  Widget build(BuildContext context) {
    final AppPalette p = context.palette;
    return Container(
      width: double.infinity,
      padding: padding,
      decoration: BoxDecoration(
        color: p.surface,
        border: Border.all(color: p.border),
        borderRadius: BorderRadius.circular(16),
      ),
      child: child,
    );
  }
}

/// 小节标题：左标题 + 右操作。
class SectionHeader extends StatelessWidget {
  const SectionHeader({super.key, required this.title, this.trailing});

  final String title;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    final AppPalette p = context.palette;
    return Padding(
      padding: const EdgeInsets.fromLTRB(2, 18, 2, 8),
      child: Row(
        children: <Widget>[
          Text(title, style: TextStyle(fontSize: 14, fontWeight: FontWeight.w700, color: p.text)),
          const Spacer(),
          ?trailing,
        ],
      ),
    );
  }
}

/// 小标签。
class TagChip extends StatelessWidget {
  const TagChip({super.key, required this.label, this.color, this.background});

  final String label;
  final Color? color;
  final Color? background;

  @override
  Widget build(BuildContext context) {
    final AppPalette p = context.palette;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
      decoration: BoxDecoration(
        color: background ?? p.chip,
        borderRadius: BorderRadius.circular(999),
      ),
      child: Text(
        label,
        style: TextStyle(fontSize: 10.5, color: color ?? p.sub, height: 1.4),
      ),
    );
  }
}

/// 菜品缩略图：有封面图显示图片，否则回退到分类色块 + 图标。
class DishThumb extends StatelessWidget {
  const DishThumb({super.key, required this.dish, this.size = 46});

  final Dish dish;
  final double size;

  @override
  Widget build(BuildContext context) {
    final AppPalette p = context.palette;
    final (Color bg, Color fg) = switch (dish.category) {
      DishCategory.meat => (p.primarySoft, p.primary),
      DishCategory.veg => (p.accentSoft, p.accent),
      DishCategory.soup => (p.warning.withValues(alpha: 0.16), p.warning),
      DishCategory.staple => (p.chip, p.sub),
      DishCategory.other => (p.chip, p.sub),
    };
    final IconData icon = switch (dish.category) {
      DishCategory.meat => Icons.set_meal_outlined,
      DishCategory.veg => Icons.eco_outlined,
      DishCategory.soup => Icons.soup_kitchen_outlined,
      DishCategory.staple => Icons.rice_bowl_outlined,
      DishCategory.other => Icons.restaurant_outlined,
    };
    return ClipRRect(
      borderRadius: BorderRadius.circular(12),
      child: SizedBox(
        width: size,
        height: size,
        child: LocalDishPhoto(
          path: dish.imagePath,
          fallback: DecoratedBox(
            decoration: BoxDecoration(color: bg),
            child: Icon(icon, size: size * 0.44, color: fg),
          ),
        ),
      ),
    );
  }
}

/// 本地菜谱图片：文件存在才读盘，缺失/损坏时显示 [fallback]。
///
/// WHY: 换机导入 JSON 后图片路径可能整体失效，
/// 统一在这里兜底，避免每个使用点都写 errorBuilder。
class LocalDishPhoto extends StatelessWidget {
  const LocalDishPhoto({
    super.key,
    required this.path,
    required this.fallback,
  });

  final String? path;
  final Widget fallback;

  @override
  Widget build(BuildContext context) {
    if (!ImageStore.existsSync(path)) {
      return fallback;
    }
    return Image.file(
      File(path!),
      fit: BoxFit.cover,
      width: double.infinity,
      height: double.infinity,
      // WHY: 文件可能被外部删除或损坏，解码失败时退回占位，不能抛红屏
      errorBuilder: (BuildContext _, Object _, StackTrace? _) => fallback,
    );
  }
}

/// 菜品行：缩略图 + 名称 + 元信息 + 可选「换一道」。
class DishRow extends StatelessWidget {
  const DishRow({
    super.key,
    required this.dish,
    this.onSwap,
    this.onTap,
    this.favorite = false,
    this.onFavoriteToggle,
  });

  final Dish dish;
  final VoidCallback? onSwap;
  final VoidCallback? onTap;
  final bool favorite;
  final VoidCallback? onFavoriteToggle;

  @override
  Widget build(BuildContext context) {
    final AppPalette p = context.palette;
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(12),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 9),
        child: Row(
          children: <Widget>[
            DishThumb(dish: dish),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  Text(dish.name, style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600, color: p.text)),
                  const SizedBox(height: 4),
                  Wrap(
                    spacing: 6,
                    runSpacing: 4,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: <Widget>[
                      Text('${dish.minutes} 分钟',
                          style: TextStyle(fontSize: 11, color: p.sub)),
                      Text('·', style: TextStyle(fontSize: 11, color: p.sub)),
                      Text(dish.difficulty, style: TextStyle(fontSize: 11, color: p.sub)),
                      TagChip(label: dish.category.label),
                      TagChip(label: '${dish.kcal} kcal'),
                    ],
                  ),
                ],
              ),
            ),
            if (onFavoriteToggle != null)
              InkWell(
                onTap: onFavoriteToggle,
                borderRadius: BorderRadius.circular(999),
                child: Padding(
                  padding: const EdgeInsets.all(6),
                  child: Icon(
                    favorite ? Icons.favorite : Icons.favorite_border,
                    size: 18,
                    color: favorite ? p.primary : p.sub,
                  ),
                ),
              ),
            if (onSwap != null)
              TextButton(
                onPressed: onSwap,
                style: TextButton.styleFrom(
                  backgroundColor: p.accentSoft,
                  foregroundColor: p.accent,
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                  minimumSize: Size.zero,
                  tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                ),
                child: const Text('换一道', style: TextStyle(fontSize: 11, fontWeight: FontWeight.w600)),
              ),
          ],
        ),
      ),
    );
  }
}

/// AI 入口横幅。
class AiBanner extends StatelessWidget {
  const AiBanner({super.key, required this.onTap});

  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final AppPalette p = context.palette;
    return Container(
      padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
      decoration: BoxDecoration(color: p.accent, borderRadius: BorderRadius.circular(16)),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Row(
            children: <Widget>[
              Icon(Icons.auto_awesome, size: 16, color: p.onAccent),
              const SizedBox(width: 6),
              Text('饮食建议',
                  style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: p.onAccent)),
            ],
          ),
          const SizedBox(height: 4),
          Text('根据本周搭配，看看还缺什么',
              style: TextStyle(fontSize: 11.5, color: p.onAccent.withValues(alpha: 0.82))),
          const SizedBox(height: 10),
          GestureDetector(
            onTap: onTap,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
              decoration: BoxDecoration(
                border: Border.all(color: p.onAccent.withValues(alpha: 0.55)),
                borderRadius: BorderRadius.circular(999),
              ),
              child: Text('看看建议 ›',
                  style: TextStyle(fontSize: 11, color: p.onAccent, fontWeight: FontWeight.w600)),
            ),
          ),
        ],
      ),
    );
  }
}

/// 空状态提示。
class EmptyHint extends StatelessWidget {
  const EmptyHint({super.key, required this.text});

  final String text;

  @override
  Widget build(BuildContext context) {
    final AppPalette p = context.palette;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 28),
      child: Center(
        child: Text(text, style: TextStyle(fontSize: 13, color: p.sub)),
      ),
    );
  }
}
