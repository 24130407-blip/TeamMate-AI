package vn.teammate.teammate_ai

import android.app.Activity
import android.content.ActivityNotFoundException
import android.content.Intent
import android.net.Uri
import android.provider.OpenableColumns
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.MethodChannel
import java.io.ByteArrayOutputStream
import java.io.IOException

internal class ChatFiles(private val activity: Activity) {
    private val pickRequest = 72
    private val saveRequest = 73
    private val limit = 20 * 1024 * 1024
    private var pending: MethodChannel.Result? = null
    private var pendingBytes: ByteArray? = null

    @Suppress("DEPRECATION")
    fun register(messenger: BinaryMessenger) {
        MethodChannel(messenger, "vn.teammate/chat_files").setMethodCallHandler { call, result ->
            if (pending != null) {
                result.error("busy", "Đang xử lý một tệp khác.", null)
                return@setMethodCallHandler
            }
            val intent: Intent
            val request: Int
            when (call.method) {
                "share", "open", "link" -> {
                    try {
                        val preview = when(call.method) {
                            "share" -> Intent.createChooser(Intent(Intent.ACTION_SEND).setType("text/plain")
                                .putExtra(Intent.EXTRA_TEXT, call.argument<String>("text")), "Chia sẻ")
                            "link" -> {
                                val uri = Uri.parse(call.argument<String>("url") ?: "")
                                require(uri.scheme in listOf("https", "http"))
                                Intent(Intent.ACTION_VIEW, uri)
                            }
                            else -> {
                                val bytes = requireNotNull(call.argument<ByteArray>("bytes"))
                                require(bytes.size in 1..limit)
                                val dir = java.io.File(activity.cacheDir, "previews")
                                dir.mkdirs()
                                val name = java.io.File(call.argument<String>("name") ?: "tep.txt").name
                                val file = java.io.File(dir, java.util.UUID.randomUUID().toString() + "-" + name)
                                file.writeBytes(bytes)
                                val uri = androidx.core.content.FileProvider.getUriForFile(activity, activity.packageName + ".files", file)
                                Intent(Intent.ACTION_VIEW).setDataAndType(uri,call.argument<String>("mime") ?: "application/octet-stream")
                                    .addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION)
                            }
                        }
                        activity.startActivity(preview)
                        result.success(true)
                    } catch (_: Exception) {
                        result.error("no_viewer","Không có ứng dụng phù hợp. Hãy lưu tệp vào máy.",null)
                    }
                    return@setMethodCallHandler
                }
                "pick" -> {
                    intent = Intent(Intent.ACTION_OPEN_DOCUMENT).setType("*/*")
                    request = pickRequest
                }
                "save" -> {
                    val bytes = call.argument<ByteArray>("bytes")
                    if (bytes == null || bytes.isEmpty() || bytes.size > limit) {
                        result.error("invalid_file", "Nội dung tệp không hợp lệ.", null)
                        return@setMethodCallHandler
                    }
                    pendingBytes = bytes
                    intent = Intent(Intent.ACTION_CREATE_DOCUMENT)
                        .setType("application/octet-stream")
                        .putExtra(Intent.EXTRA_TITLE, call.argument<String>("name") ?: "tep-dinh-kem")
                    request = saveRequest
                }
                else -> {
                    result.notImplemented()
                    return@setMethodCallHandler
                }
            }
            pending = result
            try {
                activity.startActivityForResult(intent.addCategory(Intent.CATEGORY_OPENABLE), request)
            } catch (_: ActivityNotFoundException) {
                pending = null
                pendingBytes = null
                result.error("no_picker", "Thiết bị chưa có trình quản lý tệp.", null)
            }
        }
    }

    fun onActivityResult(request: Int, resultCode: Int, uri: Uri?): Boolean {
        if (request != pickRequest && request != saveRequest) return false
        val result = pending ?: return true
        val bytes = pendingBytes
        pendingBytes = null
        if (resultCode != Activity.RESULT_OK || uri == null) {
            pending = null
            result.success(null)
            return true
        }
        Thread {
            try {
                val response = if (request == pickRequest) {
                    read(uri)
                } else {
                    val output = activity.contentResolver.openOutputStream(uri)
                        ?: throw IOException()
                    output.use { it.write(bytes ?: throw IOException()) }
                    true
                }
                finish { result.success(response) }
            } catch (_: FileTooLarge) {
                finish { result.error("too_large", "Tệp đính kèm tối đa 20 MB.", null) }
            } catch (_: Exception) {
                finish { result.error("file_error", "Không thể đọc hoặc lưu tệp này.", null) }
            }
        }.start()
        return true
    }

    private fun finish(respond: () -> Unit) {
        activity.runOnUiThread {
            pending = null
            respond()
        }
    }

    private fun read(uri: Uri): Map<String, Any> {
        val resolver = activity.contentResolver
        val name = resolver.query(uri, arrayOf(OpenableColumns.DISPLAY_NAME), null, null, null)
            ?.use { if (it.moveToFirst()) it.getString(0) else null } ?: "tep-dinh-kem"
        val input = resolver.openInputStream(uri) ?: throw IOException()
        val output = ByteArrayOutputStream()
        input.use {
            val buffer = ByteArray(8192)
            while (true) {
                val count = it.read(buffer)
                if (count == -1) break
                if (output.size() + count > limit) throw FileTooLarge()
                output.write(buffer, 0, count)
            }
        }
        if (output.size() == 0) throw IOException()
        return mapOf("name" to name.take(180), "bytes" to output.toByteArray())
    }

    private class FileTooLarge : IOException()
}