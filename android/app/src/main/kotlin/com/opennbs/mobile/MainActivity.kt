package com.opennbs.mobile

import android.app.Activity
import android.content.Intent
import android.media.AudioAttributes
import android.media.AudioFormat
import android.media.AudioTrack
import android.net.Uri
import android.os.Build
import android.provider.OpenableColumns
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import java.io.ByteArrayOutputStream
import java.util.concurrent.Executors

class MainActivity : FlutterActivity() {
    companion object {
        private const val AUDIO_CHANNEL = "com.opennbs.mobile/audio_sink"
        private const val FILE_CHANNEL = "com.opennbs.mobile/file_bridge"
        private const val REQ_OPEN_FILE = 4101
        private const val REQ_SAVE_FILE = 4102
    }

    private var audioTrack: AudioTrack? = null
    private val audioExecutor = Executors.newSingleThreadExecutor()

    private var pendingPickResult: MethodChannel.Result? = null
    private var pendingSaveResult: MethodChannel.Result? = null
    private var pendingSaveBytes: ByteArray? = null

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)

        // 1. Real-time PCM Audio Sink via Android AudioTrack
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, AUDIO_CHANNEL)
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "init" -> {
                        val sampleRate = call.argument<Int>("sampleRate") ?: 44100
                        val channels = call.argument<Int>("channels") ?: 2
                        initAudioTrack(sampleRate, channels)
                        result.success(true)
                    }
                    "start" -> {
                        audioExecutor.execute {
                            try {
                                audioTrack?.play()
                            } catch (_: Exception) {}
                        }
                        result.success(null)
                    }
                    "write" -> {
                        val pcm = call.argument<ByteArray>("data")
                        if (pcm != null) {
                            audioExecutor.execute {
                                try {
                                    val t = audioTrack
                                    if (t != null && t.playState == AudioTrack.PLAYSTATE_PLAYING) {
                                        t.write(pcm, 0, pcm.size, AudioTrack.WRITE_BLOCKING)
                                    }
                                } catch (_: Exception) {}
                            }
                        }
                        result.success(null)
                    }
                    "stop" -> {
                        audioExecutor.execute {
                            try {
                                audioTrack?.pause()
                                audioTrack?.flush()
                            } catch (_: Exception) {}
                        }
                        result.success(null)
                    }
                    "release" -> {
                        audioExecutor.execute {
                            try {
                                audioTrack?.stop()
                                audioTrack?.release()
                                audioTrack = null
                            } catch (_: Exception) {}
                        }
                        result.success(null)
                    }
                    else -> result.notImplemented()
                }
            }

        // 2. Native File Picker & Saver via Android Storage Access Framework (SAF)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, FILE_CHANNEL)
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "getPlatformInfo" -> {
                        result.success("Android ${Build.VERSION.RELEASE} (API ${Build.VERSION.SDK_INT})")
                    }
                    "pickFile" -> {
                        pendingPickResult?.success(null)
                        pendingPickResult = result
                        val intent = Intent(Intent.ACTION_OPEN_DOCUMENT).apply {
                            addCategory(Intent.CATEGORY_OPENABLE)
                            type = "*/*"
                        }
                        startActivityForResult(intent, REQ_OPEN_FILE)
                    }
                    "saveFile" -> {
                        val name = call.argument<String>("name") ?: "song.nbs"
                        val bytes = call.argument<ByteArray>("bytes")
                        val mimeType = call.argument<String>("mimeType") ?: "application/octet-stream"
                        if (bytes == null) {
                            result.success(null)
                            return@setMethodCallHandler
                        }
                        pendingSaveResult?.success(null)
                        pendingSaveResult = result
                        pendingSaveBytes = bytes
                        val intent = Intent(Intent.ACTION_CREATE_DOCUMENT).apply {
                            addCategory(Intent.CATEGORY_OPENABLE)
                            type = mimeType
                            putExtra(Intent.EXTRA_TITLE, name)
                        }
                        startActivityForResult(intent, REQ_SAVE_FILE)
                    }
                    else -> result.notImplemented()
                }
            }
    }

    private fun initAudioTrack(sampleRate: Int, channels: Int) {
        audioExecutor.execute {
            try {
                audioTrack?.release()
                val channelMask = if (channels == 1) {
                    AudioFormat.CHANNEL_OUT_MONO
                } else {
                    AudioFormat.CHANNEL_OUT_STEREO
                }
                val minBuf = AudioTrack.getMinBufferSize(
                    sampleRate,
                    channelMask,
                    AudioFormat.ENCODING_PCM_16BIT
                ).coerceAtLeast(8192)
                val attrs = AudioAttributes.Builder()
                    .setUsage(AudioAttributes.USAGE_MEDIA)
                    .setContentType(AudioAttributes.CONTENT_TYPE_MUSIC)
                    .build()
                val format = AudioFormat.Builder()
                    .setEncoding(AudioFormat.ENCODING_PCM_16BIT)
                    .setSampleRate(sampleRate)
                    .setChannelMask(channelMask)
                    .build()
                audioTrack = AudioTrack.Builder()
                    .setAudioAttributes(attrs)
                    .setAudioFormat(format)
                    .setBufferSizeInBytes(minBuf * 2)
                    .setTransferMode(AudioTrack.MODE_STREAM)
                    .build()
            } catch (_: Exception) {}
        }
    }

    override fun onActivityResult(requestCode: Int, resultCode: Int, data: Intent?) {
        super.onActivityResult(requestCode, resultCode, data)
        val uri: Uri? = if (resultCode == Activity.RESULT_OK) data?.data else null

        if (requestCode == REQ_OPEN_FILE) {
            val cb = pendingPickResult
            pendingPickResult = null
            if (uri == null || cb == null) {
                cb?.success(null)
                return
            }
            try {
                val displayName = queryDisplayName(uri) ?: "file.nbs"
                val out = ByteArrayOutputStream()
                contentResolver.openInputStream(uri)?.use { it.copyTo(out) }
                cb.success(mapOf("name" to displayName, "bytes" to out.toByteArray()))
            } catch (e: Exception) {
                cb.error("READ_ERROR", e.message, null)
            }
        } else if (requestCode == REQ_SAVE_FILE) {
            val cb = pendingSaveResult
            val bytes = pendingSaveBytes
            pendingSaveResult = null
            pendingSaveBytes = null
            if (uri == null || bytes == null || cb == null) {
                cb?.success(null)
                return
            }
            try {
                contentResolver.openOutputStream(uri, "wt")?.use { it.write(bytes) }
                cb.success(queryDisplayName(uri) ?: uri.toString())
            } catch (e: Exception) {
                cb.error("WRITE_ERROR", e.message, null)
            }
        }
    }

    private fun queryDisplayName(uri: Uri): String? {
        contentResolver.query(uri, arrayOf(OpenableColumns.DISPLAY_NAME), null, null, null)?.use { c ->
            if (c.moveToFirst()) {
                val idx = c.getColumnIndex(OpenableColumns.DISPLAY_NAME)
                if (idx >= 0) return c.getString(idx)
            }
        }
        return uri.lastPathSegment
    }

    override fun onDestroy() {
        audioExecutor.execute {
            try {
                audioTrack?.stop()
                audioTrack?.release()
                audioTrack = null
            } catch (_: Exception) {}
        }
        audioExecutor.shutdown()
        super.onDestroy()
    }
}
