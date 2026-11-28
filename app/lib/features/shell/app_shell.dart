import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/services/update_service.dart';
import '../../state/app_state.dart';
import '../recipes/recipes_page.dart';
import '../settings/settings_page.dart';
import '../shopping/shopping_page.dart';
import '../today/today_page.dart';
import '../update/update_dialog.dart';
import '../week/week_page.dart';

/// 应用外壳：底部五个 Tab。
class AppShell extends StatefulWidget {
  const AppShell({super.key});

  @override
  State<AppShell> createState() => _AppShellState();
}

class _AppShellState extends State<AppShell> {
  int _index = 0;

  @override
  void initState() {
    super.initState();
    // WHY: 家人不会主动翻设置页，启动后静默检查一次才能发现新版本；
    // 放在首帧之后执行，避免网络耗时影响首屏。
    WidgetsBinding.instance.addPostFrameCallback((_) => _checkUpdateOnStart());
  }

  void _go(int index) {
    if (index != _index) {
      setState(() => _index = index);
    }
  }

  /// 启动静默检查更新：无更新、已忽略或断网时什么都不做。
  Future<void> _checkUpdateOnStart() async {
    final AppState state = context.read<AppState>();
    final UpdateInfo? info =
        await UpdateService.check(skippedVersion: state.skippedVersion);
    if (info == null || !mounted) {
      return;
    }
    final bool skip = await showUpdateDialog(
      context,
      info,
      proxyId: state.downloadProxyId,
      onProxySelected: state.setDownloadProxy,
    );
    if (skip) {
      await state.skipVersion(info.version);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: IndexedStack(
        index: _index,
        children: <Widget>[
          TodayPage(onNavigate: _go),
          const WeekPage(),
          const RecipesPage(),
          const ShoppingPage(),
          const SettingsPage(),
        ],
      ),
      bottomNavigationBar: NavigationBar(
        selectedIndex: _index,
        onDestinationSelected: _go,
        destinations: const <NavigationDestination>[
          NavigationDestination(
            icon: Icon(Icons.today_outlined),
            selectedIcon: Icon(Icons.today),
            label: '今日',
          ),
          NavigationDestination(
            icon: Icon(Icons.calendar_month_outlined),
            selectedIcon: Icon(Icons.calendar_month),
            label: '本周',
          ),
          NavigationDestination(
            icon: Icon(Icons.menu_book_outlined),
            selectedIcon: Icon(Icons.menu_book),
            label: '菜谱',
          ),
          NavigationDestination(
            icon: Icon(Icons.shopping_basket_outlined),
            selectedIcon: Icon(Icons.shopping_basket),
            label: '清单',
          ),
          NavigationDestination(
            icon: Icon(Icons.person_outline),
            selectedIcon: Icon(Icons.person),
            label: '我的',
          ),
        ],
      ),
    );
  }
}
