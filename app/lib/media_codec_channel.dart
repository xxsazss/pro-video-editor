import 'package:flutter/services.dart';

class MediaCodecChannel {
  static const MethodChannel _channel =
      MethodChannel('pro_video_editor/media_codec');

  static Future<Map<String, dynamic>> exportVideo({
    required String sourcePath,
    required String outputPath,
    required int width,
    required int height,
    int tier = 0,
    int bitRate = 8000000,
    int frameRate = 30,
  }) async {
    final Map<String, dynamic>? result =
        await _channel.invokeMapMethod<String, dynamic>(
      'exportVideo',
      <String, dynamic>{
        'sourcePath': sourcePath,
        'outputPath': outputPath,
        'width': width,
        'height': height,
        'tier': tier,
        'bitRate': bitRate,
        'frameRate': frameRate,
      },
    );
    return result ?? <String, dynamic>{};
  }
}
