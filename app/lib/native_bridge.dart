import 'dart:ffi';
import 'dart:io';

typedef _ValidateNative = Int32 Function(Double, Double);
typedef _ValidateDart = int Function(double, double);

class NativeCoreBridge {
  static _ValidateDart? _validateFn;

  static void init() {
    if (_validateFn != null) return;
    try {
      if (Platform.isAndroid) {
        final lib = DynamicLibrary.open('libpro_video_core.so');
        _validateFn = lib.lookupFunction<_ValidateNative, _ValidateDart>('pro_validate_segment');
      }
    } catch (_) {
      _validateFn = null;
    }
  }

  static bool isValidSegment(double startSec, double durationSec) {
    init();
    if (_validateFn != null) {
      return _validateFn!(startSec, durationSec) == 1;
    }
    return startSec >= 0.0 && durationSec >= 0.5 && durationSec <= 5.0;
  }
}
