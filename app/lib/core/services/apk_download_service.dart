/// APK 应用内下载服务的平台分发入口。
///
/// WHY: 条件导入让 Web 端完全不编译 `dart:io` 与 `open_filex`，
/// 保证 `flutter build web` 能通过；调用方只依赖本文件。
library;

export 'apk_download_service_stub.dart'
    if (dart.library.io) 'apk_download_service_io.dart';
