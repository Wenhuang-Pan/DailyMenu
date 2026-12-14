package com.family.daily_menu

import android.app.DownloadManager
import android.content.Context
import android.database.Cursor
import android.net.Uri
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)

        // WHY: 应用内更新改用系统 DownloadManager——下载由系统进程执行，
        // 应用退后台/被杀均不中断，且自带断点续传与通知栏进度，
        // 解决 Dart 层 http 下载退后台即中断、无法安装的问题
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, CHANNEL_NAME)
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "enqueueApkDownload" -> handleEnqueueDownload(call, result)
                    "queryApkDownloadStatus" -> handleQueryDownload(call, result)
                    "cancelApkDownload" -> handleCancelDownload(call, result)
                    else -> result.notImplemented()
                }
            }
    }

    private fun getDownloadManager(): DownloadManager =
        getSystemService(Context.DOWNLOAD_SERVICE) as DownloadManager

    private fun argumentToLong(call: MethodCall, key: String): Long =
        (call.argument<Any>(key) as? Number)?.toLong() ?: -1L

    /**
     * 创建系统下载任务下载 APK。
     *
     * WHY: 系统下载器独立于应用进程，用户离开应用后下载依然继续，
     * 因此这里只负责入队并回传任务 ID，进度由 Dart 侧轮询查询。
     *
     * @param call 含 url 参数（APK 下载地址，已由 Dart 侧套好加速节点前缀）。
     * @param result 回传任务 ID（Long）；参数缺失或入队异常时回传错误码。
     */
    private fun handleEnqueueDownload(call: MethodCall, result: MethodChannel.Result) {
        try {
            val url = call.argument<String>("url")
            if (url.isNullOrEmpty()) {
                result.error("INVALID_PARAM", "url 缺失", null)
                return
            }
            val request = DownloadManager.Request(Uri.parse(url))
                .setTitle("每日菜单更新包")
                .setDescription("新版本安装包下载")
                .setMimeType("application/vnd.android.package-archive")
                .setNotificationVisibility(
                    DownloadManager.Request.VISIBILITY_VISIBLE_NOTIFY_COMPLETED
                )
                // WHY: 应用私有外部目录免存储权限；下载完成后 open_filex 的
                // FileProvider 可直接读取该路径调起系统安装器
                .setDestinationInExternalFilesDir(this, null, APK_FILE_NAME)
            result.success(getDownloadManager().enqueue(request))
        } catch (e: Exception) {
            result.error("ENQUEUE_FAILED", "创建下载任务失败: ${e.message}", null)
        }
    }

    /**
     * 查询系统下载任务的状态与进度。
     *
     * @param call 含 downloadId 参数。
     * @param result 回传 Map：status（running/paused/pending/successful/failed）、
     *               bytesSoFar、totalBytes、filePath（仅成功时非空，用于调起安装器）；
     *               任务不存在时回传 null。
     */
    private fun handleQueryDownload(call: MethodCall, result: MethodChannel.Result) {
        val id = argumentToLong(call, "downloadId")
        if (id <= 0L) {
            result.success(null)
            return
        }
        var cursor: Cursor? = null
        try {
            cursor = getDownloadManager().query(DownloadManager.Query().setFilterById(id))
            if (cursor == null || !cursor.moveToFirst()) {
                result.success(null)
                return
            }
            val status = cursor.getInt(cursor.getColumnIndexOrThrow(DownloadManager.COLUMN_STATUS))
            val statusName = when (status) {
                DownloadManager.STATUS_SUCCESSFUL -> "successful"
                DownloadManager.STATUS_FAILED -> "failed"
                DownloadManager.STATUS_PAUSED -> "paused"
                DownloadManager.STATUS_PENDING -> "pending"
                else -> "running"
            }
            val bytesSoFar =
                cursor.getLong(cursor.getColumnIndexOrThrow(DownloadManager.COLUMN_BYTES_DOWNLOADED_SO_FAR))
            val totalBytes =
                cursor.getLong(cursor.getColumnIndexOrThrow(DownloadManager.COLUMN_TOTAL_SIZE_BYTES))
            var filePath: String? = null
            if (status == DownloadManager.STATUS_SUCCESSFUL) {
                // WHY: 完成任务的本地路径供 Dart 侧调起安装器，file:// URI 直接取 path
                val localUri =
                    cursor.getString(cursor.getColumnIndexOrThrow(DownloadManager.COLUMN_LOCAL_URI))
                filePath = localUri?.let { Uri.parse(it).path }
            }
            result.success(
                mapOf(
                    "status" to statusName,
                    "bytesSoFar" to bytesSoFar,
                    "totalBytes" to totalBytes,
                    "filePath" to filePath
                )
            )
        } catch (e: Exception) {
            result.error("QUERY_FAILED", "查询下载状态失败: ${e.message}", null)
        } finally {
            cursor?.close()
        }
    }

    /**
     * 取消系统下载任务并删除已下载内容。
     *
     * @param call 含 downloadId 参数。
     * @param result 回传 true 表示任务存在且已移除。
     */
    private fun handleCancelDownload(call: MethodCall, result: MethodChannel.Result) {
        try {
            val id = argumentToLong(call, "downloadId")
            val removed = if (id > 0L) getDownloadManager().remove(id) else 0
            result.success(removed > 0)
        } catch (e: Exception) {
            result.error("CANCEL_FAILED", "取消下载任务失败: ${e.message}", null)
        }
    }

    companion object {
        // WHY: 通道名需与 lib/core/services/apk_download_service_io.dart 保持一致
        private const val CHANNEL_NAME = "daily_menu/system_downloader/methods"
        // WHY: 文件名固定，重装时覆盖旧包，避免私有目录里堆积多个 APK
        private const val APK_FILE_NAME = "daily_menu_update.apk"
    }
}
