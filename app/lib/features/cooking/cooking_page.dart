import 'dart:async';

import 'package:flutter/material.dart';
import 'package:wakelock_plus/wakelock_plus.dart';

import '../../core/theme/app_palette.dart';
import '../../core/theme/app_theme.dart';
import '../../data/models/dish.dart';
import '../../widgets/common.dart';

/// 做饭模式：大字步骤 + 单步计时。
///
/// WHY: 厨房场景手上有油、离屏幕远，因此字号放大、每屏只聚焦一步，
/// 计时器独立于步骤，避免绑死在某个步骤上导致误用。
class CookingPage extends StatefulWidget {
  const CookingPage({super.key, required this.dish, this.onFinished});

  final Dish dish;

  /// 走完最后一步时的回调，用于记录「最近做过」。
  final VoidCallback? onFinished;

  @override
  State<CookingPage> createState() => _CookingPageState();
}

class _CookingPageState extends State<CookingPage> {
  int _index = 0;

  static const List<int> _presetMinutes = <int>[1, 3, 5, 10];
  int _preset = 3;
  int _remaining = 180;
  bool _running = false;
  Timer? _timer;

  List<DishStep> get _steps => widget.dish.steps;

  @override
  void initState() {
    super.initState();
    // WHY: 做饭时手上有油、腾不出手点亮屏幕，进入做饭模式后保持常亮
    _keepScreenOn(true);
    // WHY: 进入页面时若第一步带建议时长，直接带出计时预设，省去手动设置
    final int? minutes = _steps.isEmpty ? null : _steps.first.minutes;
    if (minutes != null && minutes > 0) {
      _preset = minutes;
      _remaining = minutes * 60;
    }
  }

  @override
  void dispose() {
    // WHY: 离开做饭模式必须立刻恢复系统息屏策略，否则会白白耗电
    _keepScreenOn(false);
    _timer?.cancel();
    super.dispose();
  }

  /// 尽力保持屏幕常亮；平台不支持或被浏览器拒绝时静默降级。
  Future<void> _keepScreenOn(bool enabled) async {
    try {
      if (enabled) {
        await WakelockPlus.enable();
      } else {
        await WakelockPlus.disable();
      }
    } catch (e) {
      debugPrint('屏幕常亮设置失败: $e');
    }
  }

  @override
  Widget build(BuildContext context) {
    final AppPalette p = context.palette;

    return Scaffold(
      backgroundColor: p.bg,
      appBar: AppBar(
        title: Text(
          widget.dish.name,
          style: TextStyle(fontSize: 15, fontWeight: FontWeight.w600, color: p.text),
        ),
      ),
      body: _steps.isEmpty
          ? Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: <Widget>[
                const EmptyHint(text: '这道菜还没有步骤，先去菜谱里补充吧'),
                TextButton(
                  onPressed: () => Navigator.of(context).pop(),
                  child: const Text('返回'),
                ),
              ],
            )
          : SafeArea(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(20, 4, 20, 20),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    ClipRRect(
                      borderRadius: BorderRadius.circular(999),
                      child: LinearProgressIndicator(
                        value: (_index + 1) / _steps.length,
                        minHeight: 5,
                        backgroundColor: p.chip,
                        valueColor: AlwaysStoppedAnimation<Color>(p.primary),
                      ),
                    ),
                    const SizedBox(height: 8),
                    Text(
                      '第 ${_index + 1} / ${_steps.length} 步',
                      style: TextStyle(fontSize: 12, color: p.sub),
                    ),
                    if (_steps[_index].imagePath != null) ...<Widget>[
                      const SizedBox(height: 12),
                      ClipRRect(
                        borderRadius: BorderRadius.circular(14),
                        child: SizedBox(
                          width: double.infinity,
                          height: 180,
                          child: LocalDishPhoto(
                            path: _steps[_index].imagePath,
                            fallback: const SizedBox.shrink(),
                          ),
                        ),
                      ),
                    ],
                    Expanded(
                      child: Center(
                        child: SingleChildScrollView(
                          child: Text(
                            _steps[_index].text,
                            textAlign: TextAlign.center,
                            style: TextStyle(
                              fontSize: 24,
                              height: 1.75,
                              fontWeight: FontWeight.w500,
                              color: p.text,
                            ),
                          ),
                        ),
                      ),
                    ),
                    _buildTimer(context, p),
                    const SizedBox(height: 14),
                    Row(
                      children: <Widget>[
                        Expanded(
                          child: OutlinedButton(
                            onPressed: _index == 0 ? null : () => _goTo(_index - 1),
                            style: OutlinedButton.styleFrom(
                              padding: const EdgeInsets.symmetric(vertical: 16),
                              side: BorderSide(color: p.border),
                              foregroundColor: p.text,
                              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                            ),
                            child: const Text('上一步', style: TextStyle(fontSize: 14)),
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          flex: 2,
                          child: FilledButton(
                            onPressed: _next,
                            style: FilledButton.styleFrom(
                              padding: const EdgeInsets.symmetric(vertical: 16),
                            ),
                            child: Text(
                              _index == _steps.length - 1 ? '完成，开饭' : '下一步',
                              style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600),
                            ),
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

  Widget _buildTimer(BuildContext context, AppPalette p) {
    final String mm = (_remaining ~/ 60).toString().padLeft(2, '0');
    final String ss = (_remaining % 60).toString().padLeft(2, '0');

    return AppCard(
      padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
      child: Column(
        children: <Widget>[
          Row(
            children: <Widget>[
              Text('计时',
                  style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: p.text)),
              const Spacer(),
              Text(
                '$mm:$ss',
                style: TextStyle(
                  fontSize: 32,
                  height: 1.1,
                  fontWeight: FontWeight.w300,
                  color: _remaining == 0 ? p.danger : p.text,
                  fontFeatures: const <FontFeature>[FontFeature.tabularFigures()],
                ),
              ),
              const SizedBox(width: 10),
              InkWell(
                onTap: _toggle,
                borderRadius: BorderRadius.circular(999),
                child: Container(
                  width: 34,
                  height: 34,
                  decoration: BoxDecoration(color: p.primary, borderRadius: BorderRadius.circular(999)),
                  child: Icon(
                    _running ? Icons.pause : Icons.play_arrow,
                    size: 20,
                    color: p.onPrimary,
                  ),
                ),
              ),
              const SizedBox(width: 6),
              InkWell(
                onTap: _reset,
                borderRadius: BorderRadius.circular(999),
                child: Container(
                  width: 34,
                  height: 34,
                  decoration: BoxDecoration(color: p.chip, borderRadius: BorderRadius.circular(999)),
                  child: Icon(Icons.refresh, size: 18, color: p.sub),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Row(
            children: <Widget>[
              for (final int minutes in _presetMinutes)
                Padding(
                  padding: const EdgeInsets.only(right: 6),
                  child: GestureDetector(
                    onTap: () => _setPreset(minutes),
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                      decoration: BoxDecoration(
                        color: _preset == minutes ? p.primarySoft : p.chip,
                        borderRadius: BorderRadius.circular(999),
                        border: Border.all(
                          color: _preset == minutes ? p.primary : Colors.transparent,
                        ),
                      ),
                      child: Text(
                        '$minutes 分钟',
                        style: TextStyle(
                          fontSize: 11,
                          color: _preset == minutes ? p.primary : p.sub,
                          fontWeight: _preset == minutes ? FontWeight.w600 : FontWeight.w400,
                        ),
                      ),
                    ),
                  ),
                ),
            ],
          ),
          if (_steps[_index].minutes != null) ...<Widget>[
            const SizedBox(height: 6),
            Align(
              alignment: Alignment.centerLeft,
              child: Text(
                '本步建议 ${_steps[_index].minutes} 分钟',
                style: TextStyle(fontSize: 10.5, color: p.sub),
              ),
            ),
          ],
        ],
      ),
    );
  }

  void _setPreset(int minutes) {
    _timer?.cancel();
    setState(() {
      _preset = minutes;
      _remaining = minutes * 60;
      _running = false;
    });
  }

  void _toggle() {
    if (_running) {
      _timer?.cancel();
      setState(() => _running = false);
      return;
    }
    if (_remaining <= 0) {
      _reset();
    }
    setState(() => _running = true);
    _timer = Timer.periodic(const Duration(seconds: 1), (Timer timer) {
      if (!mounted) {
        timer.cancel();
        return;
      }
      if (_remaining <= 1) {
        timer.cancel();
        setState(() {
          _remaining = 0;
          _running = false;
        });
        _notifyTimeUp();
      } else {
        setState(() => _remaining -= 1);
      }
    });
  }

  void _reset() {
    _timer?.cancel();
    setState(() {
      _remaining = _preset * 60;
      _running = false;
    });
  }

  Future<void> _notifyTimeUp() async {
    if (!mounted) {
      return;
    }
    await showDialog<void>(
      context: context,
      builder: (BuildContext context) => AlertDialog(
        title: const Text('时间到', style: TextStyle(fontSize: 16)),
        content: Text('$_preset 分钟的计时结束了，去看看锅里的情况吧。',
            style: const TextStyle(fontSize: 13, height: 1.5)),
        actions: <Widget>[
          TextButton(onPressed: () => Navigator.pop(context), child: const Text('知道了')),
        ],
      ),
    );
  }

  /// 切换步骤；若目标步骤带建议时长，则把计时器重置为该时长。
  void _goTo(int index) {
    _timer?.cancel();
    final int? minutes = _steps[index].minutes;
    setState(() {
      _index = index;
      _running = false;
      if (minutes != null && minutes > 0) {
        _preset = minutes;
        _remaining = minutes * 60;
      }
    });
  }

  void _next() {
    if (_index < _steps.length - 1) {
      _goTo(_index + 1);
      return;
    }
    widget.onFinished?.call();
    Navigator.of(context).pop();
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text('「${widget.dish.name}」完成，开饭！')),
    );
  }
}
