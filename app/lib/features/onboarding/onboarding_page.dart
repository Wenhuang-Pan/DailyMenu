import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/theme/app_palette.dart';
import '../../core/theme/app_theme.dart';
import '../../state/app_state.dart';
import '../../widgets/common.dart';

/// 首次启动引导：确认家庭人数与忌口。
///
/// WHY: 默认值（3 人、忌香菜）只是兜底，用户不知道能改，
/// 导致购物清单份量不对、排菜踩雷；因此首次进入必须先确认一次。
class OnboardingPage extends StatefulWidget {
  const OnboardingPage({super.key});

  @override
  State<OnboardingPage> createState() => _OnboardingPageState();
}

class _OnboardingPageState extends State<OnboardingPage> {
  static const List<String> _commonDislikes = <String>[
    '香菜', '葱', '姜', '蒜', '辣', '羊肉', '海鲜', '花生', '牛奶', '鸡蛋',
  ];

  late int _servings;
  late Set<String> _dislikes;
  bool _saving = false;

  /// 用户自填的忌口（不在常用列表里的那些），单独成一组渲染。
  List<String> get _customDislikes =>
      _dislikes.where((String item) => !_commonDislikes.contains(item)).toList();

  @override
  void initState() {
    super.initState();
    final AppState state = context.read<AppState>();
    _servings = state.servings;
    _dislikes = state.dislikes.toSet();
  }

  @override
  Widget build(BuildContext context) {
    final AppPalette p = context.palette;

    return Scaffold(
      backgroundColor: p.bg,
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(20, 32, 20, 28),
          children: <Widget>[
            Text('每日菜单', style: Theme.of(context).textTheme.headlineMedium),
            const SizedBox(height: 6),
            Text(
              '先花半分钟告诉我家里的情况，之后随时可以在「我的」里修改',
              style: TextStyle(fontSize: 12.5, height: 1.6, color: p.sub),
            ),
            const SectionHeader(title: '家里几口人'),
            AppCard(
              child: Row(
                children: <Widget>[
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: <Widget>[
                        Text(
                          '$_servings 人',
                          style: TextStyle(
                            fontSize: 20,
                            fontWeight: FontWeight.w700,
                            color: p.text,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          '购物清单份量按此换算',
                          style: TextStyle(fontSize: 11, color: p.sub),
                        ),
                      ],
                    ),
                  ),
                  _StepButton(
                    icon: Icons.remove,
                    onTap: () => setState(() => _servings = (_servings - 1).clamp(1, 8)),
                  ),
                  const SizedBox(width: 8),
                  _StepButton(
                    icon: Icons.add,
                    onTap: () => setState(() => _servings = (_servings + 1).clamp(1, 8)),
                  ),
                ],
              ),
            ),
            const SectionHeader(title: '不吃的东西'),
            AppCard(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  Text(
                    '选中的会从自动排菜中排除，可多选',
                    style: TextStyle(fontSize: 11.5, color: p.sub),
                  ),
                  const SizedBox(height: 10),
                  Wrap(
                    spacing: 6,
                    runSpacing: 6,
                    children: <Widget>[
                      for (final String keyword in _commonDislikes)
                        _ChoicePill(
                          label: keyword,
                          selected: _dislikes.contains(keyword),
                          onTap: () => setState(() {
                            if (!_dislikes.remove(keyword)) {
                              _dislikes.add(keyword);
                            }
                          }),
                        ),
                      // WHY: 自定义忌口不在常用列表里，必须单独渲染，
                      // 否则用户添加后看不到任何反馈（以为没生效）
                      for (final String keyword in _customDislikes)
                        _ChoicePill(
                          label: keyword,
                          selected: true,
                          removable: true,
                          onTap: () => setState(() => _dislikes.remove(keyword)),
                        ),
                      _AddPill(onTap: _addCustomDislike),
                    ],
                  ),
                ],
              ),
            ),
            const SizedBox(height: 18),
            Text(
              '所有数据只保存在这台设备上，不会上传任何服务器。',
              style: TextStyle(fontSize: 11, height: 1.6, color: p.sub),
            ),
            const SizedBox(height: 20),
            SizedBox(
              width: double.infinity,
              child: FilledButton(
                onPressed: _saving ? null : _finish,
                style: FilledButton.styleFrom(
                  backgroundColor: p.primary,
                  foregroundColor: p.onPrimary,
                  padding: const EdgeInsets.symmetric(vertical: 15),
                ),
                child: Text(_saving ? '正在准备…' : '开始使用'),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _addCustomDislike() async {
    final TextEditingController controller = TextEditingController();
    final String? value = await showDialog<String>(
      context: context,
      builder: (BuildContext dialogContext) => AlertDialog(
        title: const Text('添加忌口', style: TextStyle(fontSize: 16)),
        content: TextField(
          controller: controller,
          autofocus: true,
          decoration: const InputDecoration(hintText: '例如：羊肉、内脏'),
        ),
        actions: <Widget>[
          TextButton(
            onPressed: () => Navigator.pop(dialogContext),
            child: const Text('取消'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, controller.text.trim()),
            child: const Text('添加'),
          ),
        ],
      ),
    );
    if (value == null || value.isEmpty || !mounted) {
      return;
    }
    // WHY: 重复添加会让胶囊出现两个一样的内容，直接忽略
    if (_dislikes.contains(value)) {
      return;
    }
    setState(() => _dislikes.add(value));
  }

  Future<void> _finish() async {
    setState(() => _saving = true);
    try {
      await context.read<AppState>().completeOnboarding(
            servings: _servings,
            dislikes: _dislikes.toList(),
          );
      // WHY: 完成后由根组件根据 onboarded 切换页面，这里不需要手动导航
    } finally {
      if (mounted) {
        setState(() => _saving = false);
      }
    }
  }
}

class _StepButton extends StatelessWidget {
  const _StepButton({required this.icon, required this.onTap});

  final IconData icon;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final AppPalette p = context.palette;
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(999),
      child: Container(
        width: 34,
        height: 34,
        decoration: BoxDecoration(
          color: p.chip,
          borderRadius: BorderRadius.circular(999),
        ),
        child: Icon(icon, size: 16, color: p.text),
      ),
    );
  }
}

/// 可选中的胶囊按钮。
class _ChoicePill extends StatelessWidget {
  const _ChoicePill({
    required this.label,
    required this.selected,
    required this.onTap,
    this.removable = false,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;

  /// 自定义项右侧带 × ，提示「点一下可移除」。
  final bool removable;

  @override
  Widget build(BuildContext context) {
    final AppPalette p = context.palette;
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(999),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
        decoration: BoxDecoration(
          color: selected ? p.primary : p.chip,
          borderRadius: BorderRadius.circular(999),
          border: Border.all(color: selected ? p.primary : p.border),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            Text(
              label,
              style: TextStyle(
                fontSize: 12,
                color: selected ? p.onPrimary : p.sub,
              ),
            ),
            if (removable) ...<Widget>[
              const SizedBox(width: 4),
              Icon(Icons.close, size: 12, color: p.onPrimary),
            ],
          ],
        ),
      ),
    );
  }
}

/// 「其他」入口：与忌口胶囊同尺寸、同圆角，避免看起来像另一套控件。
class _AddPill extends StatelessWidget {
  const _AddPill({required this.onTap});

  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final AppPalette p = context.palette;
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(999),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
        decoration: BoxDecoration(
          color: p.accentSoft,
          borderRadius: BorderRadius.circular(999),
          border: Border.all(color: p.accent.withValues(alpha: 0.45)),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            Icon(Icons.add, size: 13, color: p.accent),
            const SizedBox(width: 4),
            Text('其他', style: TextStyle(fontSize: 12, color: p.accent)),
          ],
        ),
      ),
    );
  }
}
