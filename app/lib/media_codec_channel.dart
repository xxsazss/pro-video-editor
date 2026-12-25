import 'package:flutter/services.dart';

class MediaCodecChannel {
  static const MethodChannel _methods =
      MethodChannel('pro_video_editor/media_codec');
  static const EventChannel _events =
      EventChannel('pro_video_editor/media_codec/events');

  static Stream<Map<String, dynamic>> get progress {
    return _events.receiveBroadcastStream().map((dynamic event) {
      if (event is Map) {
        return event.map((dynamic k, dynamic v) =>
            MapEntry<String, dynamic>(k.toString(), v));
      }
      return <String, dynamic>{};
    });
  }

  static Future<Map<String, dynamic>> exportProject({
    required String projectPath,
    required String outputPath,
    int tier = 0,
  }) async {
    final Map<String, dynamic>? result =
        await _methods.invokeMapMethod<String, dynamic>(
      'exportProject',
      <String, dynamic>{
        'projectPath': projectPath,
        'outputPath': outputPath,
        'tier': tier,
      },
    );
    return result ?? <String, dynamic>{};
  }

  static Future<void> cancelExport() async {
    await _methods.invokeMethod<void>('cancelExport');
  }
}
