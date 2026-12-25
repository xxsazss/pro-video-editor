package com.proeditor.pro_video_editor_app

import android.content.Context
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.embedding.engine.FlutterJNI
import io.flutter.embedding.engine.loader.FlutterLoader
import io.flutter.plugin.common.EventChannel
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {
    private lateinit var flutterJni: FlutterJNI

    override fun provideFlutterEngine(context: Context): FlutterEngine {
        flutterJni = FlutterJNI()
        return FlutterEngine(context, FlutterLoader(), flutterJni)
    }

    @Volatile
    private var eventSink: EventChannel.EventSink? = null

    @Volatile
    private var cancelRequested = false

    @Volatile
    private var exporting = false

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        flutterJni.setSemanticsEnabled(true)
        EventChannel(flutterEngine.dartExecutor.binaryMessenger, "pro_video_editor/media_codec/events")
            .setStreamHandler(object : EventChannel.StreamHandler {
                override fun onListen(arguments: Any?, sink: EventChannel.EventSink?) {
                    eventSink = sink
                }

                override fun onCancel(arguments: Any?) {
                    eventSink = null
                }
            })
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "pro_video_editor/media_codec")
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "exportProject" -> {
                        val projectPath = call.argument<String>("projectPath")
                        val outputPath = call.argument<String>("outputPath")
                        val tier = call.argument<Int>("tier") ?: 0
                        if (projectPath.isNullOrEmpty() || outputPath.isNullOrEmpty()) {
                            result.error("EXPORT_INVALID_ARGS", "projectPath and outputPath are required", null)
                            return@setMethodCallHandler
                        }
                        if (exporting) {
                            result.error("EXPORT_IN_PROGRESS", "An export is already running.", null)
                            return@setMethodCallHandler
                        }
                        exporting = true
                        cancelRequested = false
                        Thread {
                            var accountant: NativeFrameAccountant? = null
                            try {
                                accountant = NativeFrameAccountant.create(tier, 4, 4L * 1024L * 1024L)
                                val exporter = MediaCodecProjectExporter(
                                    projectPath = projectPath,
                                    outputPath = outputPath,
                                    accountant = accountant,
                                    onProgress = { fraction, stage ->
                                        runOnUiThread {
                                            eventSink?.success(
                                                mapOf<String, Any>(
                                                    "fraction" to fraction.toDouble(),
                                                    "stage" to stage
                                                )
                                            )
                                        }
                                    },
                                    isCancelled = { cancelRequested }
                                )
                                val outcome = exporter.export()
                                runOnUiThread {
                                    result.success(
                                        mapOf<String, Any>(
                                            "framesEncoded" to outcome.framesEncoded,
                                            "framesDropped" to outcome.framesDropped,
                                            "bytesWritten" to outcome.bytesWritten,
                                            "durationUs" to outcome.durationUs,
                                            "hasAudio" to outcome.hasAudio
                                        )
                                    )
                                }
                            } catch (e: ExportCancelledException) {
                                runOnUiThread {
                                    result.error("EXPORT_CANCELLED", "Export cancelled.", null)
                                }
                            } catch (t: Throwable) {
                                runOnUiThread {
                                    result.error("EXPORT_FAILED", t.message ?: t.toString(), null)
                                }
                            } finally {
                                try {
                                    accountant?.close()
                                } catch (_: Exception) {
                                }
                                exporting = false
                            }
                        }.start()
                    }
                    "cancelExport" -> {
                        cancelRequested = true
                        result.success(null)
                    }
                    else -> result.notImplemented()
                }
            }
    }
}
