import 'dart:io';

import 'package:flutter/services.dart';

import 'native_bridge.dart';

const MethodChannel _debugDeviceChannel =
    MethodChannel('pro_video_editor/debug');

String _errorText(Object error) {
  final String text = error.toString().replaceAll('\n', ' ').trim();
  return text.length > 600 ? '${text.substring(0, 600)}…' : text;
}

/// Builds a report that is safe to copy to the clipboard for a support request.
///
/// Android ABI and JNI status come from the platform side. The Dart FFI check is
/// deliberately separate: a library can load through JNI while a Dart symbol
/// lookup still fails, and both pieces of information are useful when debugging.
Future<String> createDebugReport({
  String? lastError,
  String? status,
  String? storagePath,
  int? clipCount,
  int? trackCount,
}) async {
  String model = 'unavailable';
  String abi = 'unavailable';
  String nativeProbe = 'not requested';

  if (Platform.isAndroid) {
    try {
      final Map<String, dynamic>? info =
          await _debugDeviceChannel.invokeMapMethod<String, dynamic>(
        'getDeviceInfo',
      );
      if (info != null) {
        model = info['model']?.toString() ?? model;
        abi = info['abi']?.toString() ?? abi;
        nativeProbe = info['native']?.toString() ?? nativeProbe;
      }
    } catch (error) {
      nativeProbe = 'unavailable: ${_errorText(error)}';
    }
  }

  String dartNativeStatus;
  try {
    final int schema = NativeCoreBridge.schemaVersion();
    dartNativeStatus = 'available (schema $schema)';
  } catch (error) {
    dartNativeStatus = 'unavailable: ${_errorText(error)}';
  }

  final StringBuffer report = StringBuffer()
    ..writeln('Pro Video Editor debug report')
    ..writeln('Generated: ${DateTime.now().toIso8601String()}')
    ..writeln(
        'Device: ${Platform.operatingSystem} ${Platform.operatingSystemVersion}')
    ..writeln('Model: $model')
    ..writeln('ABI: $abi')
    ..writeln('Native status (JNI): $nativeProbe')
    ..writeln('Native status (Dart FFI): $dartNativeStatus')
    ..writeln('Processors: ${Platform.numberOfProcessors}')
    ..writeln('Storage: ${storagePath ?? Directory.systemTemp.path}')
    ..writeln('Project tracks: ${trackCount ?? 'unknown'}')
    ..writeln('Project clips: ${clipCount ?? 'unknown'}')
    ..writeln('Status: ${status ?? 'none'}')
    ..writeln('Last error: ${lastError ?? 'none'}');
  return report.toString();
}
