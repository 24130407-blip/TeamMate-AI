package vn.teammate.teammate_ai

import android.Manifest
import android.app.Activity
import android.content.pm.PackageManager
import android.media.MediaPlayer
import android.media.MediaRecorder
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.MethodChannel
import java.io.File

class VoiceNotes(private val activity: Activity) {
    private var recording: MediaRecorder? = null
    private var playing: MediaPlayer? = null
    private var file: File? = null
    private var waiting: MethodChannel.Result? = null

    fun register(messenger: BinaryMessenger) {
        MethodChannel(messenger, "vn.teammate/voice").setMethodCallHandler { call, result ->
            try {
                when (call.method) {
                    "start" -> {
                        if (waiting != null) result.error("busy", "Đang xin quyền micro.", null)
                        else if (activity.checkSelfPermission(Manifest.permission.RECORD_AUDIO) != PackageManager.PERMISSION_GRANTED) {
                            waiting = result
                            activity.requestPermissions(arrayOf(Manifest.permission.RECORD_AUDIO), 75)
                        } else begin(result)
                    }
                    "finish" -> {
                        val recorder = recording ?: error("No recording")
                        recorder.stop()
                        val data = file!!.readBytes()
                        close()
                        result.success(data)
                    }
                    "play" -> {
                        close()
                        val data = call.argument<ByteArray>("bytes") ?: error("Missing audio")
                        val output = File.createTempFile("voice-", ".m4a", activity.cacheDir)
                        file = output
                        output.writeBytes(data)
                        val player = MediaPlayer()
                        playing = player
                        player.setDataSource(output.absolutePath)
                        player.setOnCompletionListener { close() }
                        player.prepare()
                        player.start()
                        result.success(player.duration)
                    }
                    "close" -> {
                        close()
                        result.success(null)
                    }
                    else -> result.notImplemented()
                }
            } catch (_: Exception) {
                close()
                result.error("audio", "Không xử lý được âm thanh. Hãy thử lại.", null)
            }
        }
    }

    fun permission(granted: Boolean) {
        val callback = waiting ?: return
        waiting = null
        if (granted && !activity.isFinishing) begin(callback)
        else callback.error("permission","Cần cho phép micro để ghi âm.",null)
    }

    @Suppress("DEPRECATION")
    private fun begin(callback: MethodChannel.Result) {
        close()
        try {
            val destination = File.createTempFile("voice-", ".m4a",activity.cacheDir)
            file = destination
            val recorder = MediaRecorder()
            recording = recorder
            recorder.setAudioSource(MediaRecorder.AudioSource.MIC)
            recorder.setOutputFormat(MediaRecorder.OutputFormat.MPEG_4)
            recorder.setAudioEncoder(MediaRecorder.AudioEncoder.AAC)
            recorder.setAudioSamplingRate(44100)
            recorder.setAudioEncodingBitRate(64000)
            recorder.setMaxDuration(65000)
            recorder.setOutputFile(destination.absolutePath)
            recorder.prepare()
            recorder.start()
            callback.success(true)
        } catch (_: Exception) {
            close()
            callback.error("record","Không thể bật micro. Hãy thử trên điện thoại.",null)
        }
    }

    fun close() {
        runCatching { recording?.release() }
        runCatching { playing?.release() }
        recording = null
        playing = null
        file?.delete()
        file = null
    }
}
