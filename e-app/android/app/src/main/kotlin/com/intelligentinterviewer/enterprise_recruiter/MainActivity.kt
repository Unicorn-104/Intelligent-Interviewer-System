package com.intelligentinterviewer.enterprise_recruiter

import android.content.ContentValues
import android.os.Build
import android.os.Environment
import android.provider.MediaStore
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {
    private val channelName = "com.intelligentinterviewer.enterprise_recruiter/media"

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, channelName)
            .setMethodCallHandler { call, result ->
                if (call.method != "saveImageToGallery") {
                    result.notImplemented()
                    return@setMethodCallHandler
                }
                val bytes = call.argument<ByteArray>("bytes")
                val fileName = call.argument<String>("fileName")
                val mimeType = call.argument<String>("mimeType") ?: "image/jpeg"
                if (bytes == null || bytes.isEmpty() || fileName.isNullOrBlank()) {
                    result.error("invalid_argument", "图片数据为空", null)
                    return@setMethodCallHandler
                }
                if (Build.VERSION.SDK_INT < Build.VERSION_CODES.Q) {
                    result.error("unsupported", "当前系统版本不支持保存到相册", null)
                    return@setMethodCallHandler
                }
                saveToGallery(bytes, fileName, mimeType, result)
            }
    }

    private fun saveToGallery(
        bytes: ByteArray,
        rawFileName: String,
        mimeType: String,
        result: MethodChannel.Result,
    ) {
        val fileName = rawFileName.replace(Regex("[^A-Za-z0-9._-]"), "_")
        val values = ContentValues().apply {
            put(MediaStore.Images.Media.DISPLAY_NAME, fileName)
            put(MediaStore.Images.Media.MIME_TYPE, mimeType)
            put(
                MediaStore.Images.Media.RELATIVE_PATH,
                "${Environment.DIRECTORY_PICTURES}/企业招聘",
            )
            put(MediaStore.Images.Media.IS_PENDING, 1)
        }
        val resolver = contentResolver
        val uri = try {
            resolver.insert(MediaStore.Images.Media.EXTERNAL_CONTENT_URI, values)
        } catch (error: Exception) {
            result.error("gallery_failed", "无法写入系统相册", null)
            return
        }
        if (uri == null) {
            result.error("gallery_failed", "无法创建相册文件", null)
            return
        }
        try {
            val output = resolver.openOutputStream(uri)
                ?: throw IllegalStateException("openOutputStream returned null")
            output.use { it.write(bytes) }
            val ready = ContentValues().apply {
                put(MediaStore.Images.Media.IS_PENDING, 0)
            }
            resolver.update(uri, ready, null, null)
            result.success(uri.toString())
        } catch (error: Exception) {
            runCatching { resolver.delete(uri, null, null) }
            result.error("gallery_failed", "保存图片失败，请稍后重试", null)
        }
    }
}
