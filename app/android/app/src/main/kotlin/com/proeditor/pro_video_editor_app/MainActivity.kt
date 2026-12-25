package com.proeditor.pro_video_editor_app

import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {
    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "pro_video_editor/media_codec")
            .setMethodCallHandler { call, result ->
                if (call.method == "exportVideo") {
                    val sourcePath = call.argument<String>("sourcePath")
                    val outputPath = call.argument<String>("outputPath")
                    val width = call.argument<Int>("width")
                    val height = call.argument<Int>("height")
                    val tier = call.argument<Int>("tier") ?: 0
                    val bitRate = call.argument<Int>("bitRate") ?: 8_000_000
                    val frameRate = call.argument<Int>("frameRate") ?: 30
                    if (sourcePath.isNullOrEmpty() || outputPath.isNullOrEmpty() || width == null || height == null) {
                        result.error("EXPORT_INVALID_ARGS", "sourcePath, outputPath, width and height are required", null)
                        return@setMethodCallHandler
                    }
                    Thread {
                        try {
                            val slotBytes = width.toLong() * height.toLong() * 4L
                            val accountant = NativeFrameAccountant.create(tier, 4, slotBytes)
                            val outcome = try {
                                MediaCodecFrameExporter(
                                    sourcePath = sourcePath,
                                    outputPath = outputPath,
                                    accountant = accountant,
                                    width = width,
                                    height = height,
                                    bitRate = bitRate,
                                    frameRate = frameRate
                                ).export()
                            } finally {
                                accountant.close()
                            }
                            runOnUiThread {
                                result.success(
                                    mapOf(
                                        "framesEncoded" to outcome.framesEncoded,
                                        "framesDropped" to outcome.framesDropped,
                                        "bytesWritten" to outcome.bytesWritten,
                                        "durationUs" to outcome.durationUs
                                    )
                                )
                            }
                        } catch (t: Throwable) {
                            runOnUiThread {
                                result.error("EXPORT_FAILED", t.message, null)
                            }
                        }
                    }.start()
                } else {
                    result.notImplemented()
                }
            }
    }
}
