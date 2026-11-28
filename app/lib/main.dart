import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import 'app.dart';
import 'data/repository/menu_repository.dart';
import 'state/app_state.dart';

/// 启动：先完成本地数据加载，再渲染首帧，避免页面读到空计划。
Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  final MenuRepository repository = MenuRepository();
  await repository.init();

  final AppState state = AppState(repository);
  await state.load();

  runApp(
    ChangeNotifierProvider<AppState>.value(
      value: state,
      child: const DailyMenuApp(),
    ),
  );
}
