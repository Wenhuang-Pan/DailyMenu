# 每日菜单 DailyMenu

家庭自用的每日菜单助手（Flutter · Android / iOS）：今日吃什么 → 一周怎么排 → 买菜买多少 → 怎么做，一个 App 闭环。本地存储优先，不上架、无社交、无广告。

## 当前版本

**v1.0.0（首个 Android 版本）** —— 已可在 Android 手机安装使用。

- 今日 / 本周 / 菜谱 / 购物清单 / 我的 五个页面
- 自动排菜（荤素汤主食搭配、忌口硬过滤、同日不重复）
- 换一道、每餐加菜、一周菜单重排
- 菜谱增删改：食材、步骤、步骤建议时长、标签、热量、耗时
- 做饭模式：大字步骤、步骤级计时、屏幕常亮
- 购物清单：同名食材合并、单位归一、按人数换算份量
- 收藏、最近做过、拼音搜索、快捷筛选与排序
- 首次引导（人数 / 忌口）、JSON 导出导入、菜单与清单分享
- 检查更新：启动静默检查 + 「我的 → 检查更新」，可跳过某个版本，内置 6 个下载加速节点
- 日间 A / 夜间 C 双主题，可跟随系统

## 安装（Android）

从 [Releases](../../releases) 下载最新 `daily-menu-*-release.apk` 安装即可；同目录附 `sha256` 校验文件。

> 国内直连 GitHub 下载通常只有几十 KB/s。App 内「立即更新」默认已走加速节点；手动下载可在链接前加镜像前缀，例如 `https://gh-proxy.com/` + 原始下载地址（备用 `https://ghproxy.net/`），下载到的是同一个 APK。

> 应用数据只保存在本机，卸载即清除；换机请先「我的 → 导出数据」备份，再在新机「导入数据」恢复。

## 快速体验原型

`prototype/index.html` 为立项阶段的高保真交互原型（Mock 数据），单文件离线可打开。

## 目录结构

```
02 DailyMenu/
├── .trae/rules/项目规则.md          # 项目规则
├── app/                            # Flutter 工程（lib/ 源码、test/ 测试、android/ 打包配置）
├── prototype/index.html            # 高保真交互原型
├── secrets/                        # 本地签名文件（已在 .gitignore 中，不入库）
└── README.md
```

## 本地构建

```bash
cd app
flutter pub get
flutter analyze && flutter test
flutter build apk --release          # 产物：app/build/app/outputs/flutter-apk/app-release.apk
```

签名配置读取 `app/android/key.properties`（不入库），未配置时会退回 debug 签名并打印警告。

## 项目文档（Obsidian）

`F:\AI Notebook\Obsidian\Learning Notebook\AI 开发笔记\每日菜单 - 家庭菜单应用开发笔记\`

| 文档 | 内容 |
|---|---|
| 00 - 项目概览 | 立项书：评估、技术选型、风险、开发流程 |
| 01 - 功能规划 | P0/P1/P2 功能、迭代计划、验收标准、数据模型草案 |
| 02 - 需求确认清单 | 需求确认与决策记录 |
| 03 - UI设计说明 | AI UI 项目参考、Design Tokens、页面地图 |
| 04 - 开发日志 | 每个迭代的过程记录 |
| 05 - 参考文档比对与对齐 | 外部参考链接的差异分析与取舍 |
| 06 - 配色方案存档 | 9 套配色候选与实际渲染截图 |

## 工程约定（摘要，详见 .trae/rules/项目规则.md）

- 技术栈：Flutter 3.41.x + Provider 6.x + Hive 2.x；
- 流程：立项 → 需求确认 → 原型 → 技术设计 → 迭代 → 测试 → 发版；
- 版本号唯一来源 `app/pubspec.yaml`；
- 签名口令与 keystore 只存本地，仓库内不出现任何明文凭证。
