import 'dart:convert';
import 'dart:ffi';
import 'dart:io';

import 'package:ffi/ffi.dart';

typedef _ValidateNative = Int32 Function(Double, Double);
typedef _ValidateDart = int Function(double, double);
typedef _BezierNative = Double Function(Double, Double, Double);
typedef _BezierDart = double Function(double, double, double);
typedef _SchemaNative = Uint32 Function();
typedef _SchemaDart = int Function();
typedef _MemNewNative = Pointer<Void> Function(Int32);
typedef _MemNewDart = Pointer<Void> Function(int);
typedef _MemFreeNative = Void Function(Pointer<Void>);
typedef _MemFreeDart = void Function(Pointer<Void>);
typedef _MemAllocNative = Int32 Function(Pointer<Void>, Uint64);
typedef _MemAllocDart = int Function(Pointer<Void>, int);
typedef _MemReleaseNative = Void Function(Pointer<Void>, Uint64);
typedef _MemReleaseDart = void Function(Pointer<Void>, int);
typedef _MemU64Native = Uint64 Function(Pointer<Void>);
typedef _MemU64Dart = int Function(Pointer<Void>);
typedef _MemResultNative = Int32 Function(Pointer<Void>);
typedef _MemResultDart = int Function(Pointer<Void>);
typedef _MemLevelNative = Int32 Function(Pointer<Void>, Int32);
typedef _MemLevelDart = int Function(Pointer<Void>, int);
typedef _MemLoadNative = Int32 Function(
    Pointer<Void>, Pointer<Uint8>, IntPtr, Uint64);
typedef _MemLoadDart = int Function(Pointer<Void>, Pointer<Uint8>, int, int);
typedef _MemNameNative = Int32 Function(Pointer<Void>, Pointer<Uint8>, IntPtr);
typedef _MemNameDart = int Function(Pointer<Void>, Pointer<Uint8>, int);
typedef _PoolNewNative = Pointer<Void> Function(Uint32, Uint64);
typedef _PoolNewDart = Pointer<Void> Function(int, int);
typedef _PoolAcquireNative = Int32 Function(Pointer<Void>, Pointer<Uint64>);
typedef _PoolAcquireDart = int Function(Pointer<Void>, Pointer<Uint64>);
typedef _PoolReleaseNative = Int32 Function(Pointer<Void>, Uint64);
typedef _PoolReleaseDart = int Function(Pointer<Void>, int);
typedef _PoolCountNative = Uint32 Function(Pointer<Void>);
typedef _PoolCountDart = int Function(Pointer<Void>);
typedef _PoolGrowNative = Int32 Function(Pointer<Void>, Uint32, Uint64);
typedef _PoolGrowDart = int Function(Pointer<Void>, int, int);
typedef _ProjectSaveNative = Int32 Function(
    Pointer<Uint8>, IntPtr, Pointer<Uint8>, IntPtr);
typedef _ProjectSaveDart = int Function(
    Pointer<Uint8>, int, Pointer<Uint8>, int);
typedef _ProjectLoadNative = Int32 Function(
    Pointer<Uint8>, IntPtr, Pointer<Uint8>, IntPtr);
typedef _ProjectLoadDart = int Function(
    Pointer<Uint8>, int, Pointer<Uint8>, int);
typedef _HistNewNative = Pointer<Void> Function(Uint32);
typedef _HistNewDart = Pointer<Void> Function(int);
typedef _HistApplyNative = Int32 Function(Pointer<Void>, Pointer<Uint8>, IntPtr,
    Pointer<Uint8>, IntPtr, Pointer<Uint8>, IntPtr);
typedef _HistApplyDart = int Function(Pointer<Void>, Pointer<Uint8>, int,
    Pointer<Uint8>, int, Pointer<Uint8>, int);
typedef _HistStepNative = Int32 Function(
    Pointer<Void>, Pointer<Uint8>, IntPtr, Pointer<Uint8>, IntPtr);
typedef _HistStepDart = int Function(
    Pointer<Void>, Pointer<Uint8>, int, Pointer<Uint8>, int);

const int _projectBufferBytes = 4 * 1024 * 1024;

String _libraryFileName() {
  if (Platform.isMacOS) return 'libpro_video_core.dylib';
  return 'libpro_video_core.so';
}

List<String> _candidatePaths() {
  final String fileName = _libraryFileName();
  final List<String> candidates = <String>[];
  final String? override = Platform.environment['PVE_NATIVE_LIB'];
  if (override != null && override.isNotEmpty) {
    candidates.add(override);
  }
  if (Platform.isAndroid) {
    candidates.add(fileName);
    return candidates;
  }
  final String? ldPath = Platform.environment['LD_LIBRARY_PATH'];
  if (ldPath != null) {
    for (final String dir in ldPath.split(':')) {
      if (dir.isNotEmpty) candidates.add('$dir/$fileName');
    }
  }
  candidates.add(fileName);
  Directory dir = Directory.current;
  for (int depth = 0; depth < 6; depth++) {
    candidates.add('${dir.path}/target/debug/$fileName');
    candidates.add('${dir.path}/target/release/$fileName');
    candidates.add('${dir.path}/$fileName');
    final Directory? parent = dir.parent.existsSync() ? dir.parent : null;
    if (parent == null || parent.path == dir.path) break;
    dir = parent;
  }
  return candidates;
}

DynamicLibrary? _openCoreLibrary() {
  for (final String path in _candidatePaths()) {
    try {
      return DynamicLibrary.open(path);
    } catch (_) {}
  }
  return null;
}

class _CoreLib {
  static DynamicLibrary? _lib;
  static bool _tried = false;

  static DynamicLibrary? get lib {
    if (!_tried) {
      _tried = true;
      _lib = _openCoreLibrary();
    }
    return _lib;
  }

  static bool get isAvailable => lib != null;

  static T? lookup<T>(T Function(DynamicLibrary) resolve) {
    final DynamicLibrary? library = lib;
    if (library == null) return null;
    try {
      return resolve(library);
    } catch (_) {
      return null;
    }
  }
}

(Pointer<Uint8>, int) _utf8Bytes(String value) {
  final List<int> bytes = utf8.encode(value);
  final Pointer<Uint8> ptr = calloc<Uint8>(bytes.length);
  ptr.asTypedList(bytes.length).setAll(0, bytes);
  return (ptr, bytes.length);
}

String _readCString(Pointer<Uint8> ptr) {
  final List<int> bytes = <int>[];
  int index = 0;
  while (ptr[index] != 0) {
    bytes.add(ptr[index]);
    index++;
  }
  return utf8.decode(bytes);
}

String? _runOutBuffer(int Function(Pointer<Uint8>, int) call) {
  final Pointer<Uint8> out = calloc<Uint8>(_projectBufferBytes);
  try {
    final int result = call(out, _projectBufferBytes);
    if (result <= 0) return null;
    return _readCString(out);
  } finally {
    calloc.free(out);
  }
}

class NativeCoreBridge {
  static bool get isAvailable => _CoreLib.isAvailable;

  static bool isValidSegment(double startSec, double durationSec) {
    final _ValidateDart? fn = _CoreLib.lookup((lib) =>
        lib.lookupFunction<_ValidateNative, _ValidateDart>(
            'pro_validate_segment'));
    if (fn != null) {
      return fn(startSec, durationSec) == 1;
    }
    return startSec >= 0.0 && durationSec >= 0.5 && durationSec <= 5.0;
  }

  static double bezierEase(double t, double p1, double p2) {
    final _BezierDart? fn = _CoreLib.lookup((lib) =>
        lib.lookupFunction<_BezierNative, _BezierDart>('pro_bezier_ease'));
    if (fn == null) {
      throw StateError('native core unavailable');
    }
    return fn(t, p1, p2);
  }

  static int schemaVersion() {
    final _SchemaDart? fn = _CoreLib.lookup((lib) =>
        lib.lookupFunction<_SchemaNative, _SchemaDart>('pro_schema_version'));
    if (fn == null) {
      throw StateError('native core unavailable');
    }
    return fn();
  }

  static bool saveProject(String path, String projectJson) {
    final _ProjectSaveDart? fn = _CoreLib.lookup((lib) =>
        lib.lookupFunction<_ProjectSaveNative, _ProjectSaveDart>(
            'pro_project_save'));
    if (fn == null) {
      throw StateError('native core unavailable');
    }
    final (Pointer<Uint8> pathPtr, int pathLen) = _utf8Bytes(path);
    final (Pointer<Uint8> jsonPtr, int jsonLen) = _utf8Bytes(projectJson);
    try {
      return fn(pathPtr, pathLen, jsonPtr, jsonLen) == 1;
    } finally {
      calloc.free(pathPtr);
      calloc.free(jsonPtr);
    }
  }

  static String? loadProject(String path) {
    final _ProjectLoadDart? fn = _CoreLib.lookup((lib) =>
        lib.lookupFunction<_ProjectLoadNative, _ProjectLoadDart>(
            'pro_project_load'));
    if (fn == null) {
      throw StateError('native core unavailable');
    }
    final (Pointer<Uint8> pathPtr, int pathLen) = _utf8Bytes(path);
    try {
      return _runOutBuffer(
          (Pointer<Uint8> out, int cap) => fn(pathPtr, pathLen, out, cap));
    } finally {
      calloc.free(pathPtr);
    }
  }

  static String? recoverProject(String dir) {
    final _ProjectLoadDart? fn = _CoreLib.lookup((lib) =>
        lib.lookupFunction<_ProjectLoadNative, _ProjectLoadDart>(
            'pro_project_recover'));
    if (fn == null) {
      throw StateError('native core unavailable');
    }
    final (Pointer<Uint8> pathPtr, int pathLen) = _utf8Bytes(dir);
    try {
      return _runOutBuffer(
          (Pointer<Uint8> out, int cap) => fn(pathPtr, pathLen, out, cap));
    } finally {
      calloc.free(pathPtr);
    }
  }
}

class NativeMemoryGovernor {
  Pointer<Void>? _ptr;

  NativeMemoryGovernor(int tier) {
    final _MemNewDart? fn = _CoreLib.lookup((lib) =>
        lib.lookupFunction<_MemNewNative, _MemNewDart>('pro_memory_new'));
    if (fn == null) {
      throw StateError('native core unavailable');
    }
    _ptr = fn(tier);
    if (_ptr == null || _ptr!.address == 0) {
      throw StateError('native memory governor allocation failed');
    }
  }

  NativeMemoryGovernor.low() : this(0);

  NativeMemoryGovernor.high() : this(1);

  static bool get isAvailable => _CoreLib.isAvailable;

  Pointer<Void> get _handle {
    final Pointer<Void>? ptr = _ptr;
    if (ptr == null) {
      throw StateError('memory governor already disposed');
    }
    return ptr;
  }

  bool tryAllocate(int bytes) {
    final _MemAllocDart? fn = _CoreLib.lookup((lib) =>
        lib.lookupFunction<_MemAllocNative, _MemAllocDart>(
            'pro_memory_try_allocate'));
    if (fn == null) throw StateError('native core unavailable');
    return fn(_handle, bytes) == 1;
  }

  void release(int bytes) {
    final _MemReleaseDart? fn = _CoreLib.lookup((lib) =>
        lib.lookupFunction<_MemReleaseNative, _MemReleaseDart>(
            'pro_memory_release'));
    if (fn == null) throw StateError('native core unavailable');
    fn(_handle, bytes);
  }

  int liveBytes() {
    final _MemU64Dart? fn = _CoreLib.lookup((lib) => lib
        .lookupFunction<_MemU64Native, _MemU64Dart>('pro_memory_live_bytes'));
    if (fn == null) throw StateError('native core unavailable');
    return fn(_handle);
  }

  int headroom() {
    final _MemU64Dart? fn = _CoreLib.lookup((lib) =>
        lib.lookupFunction<_MemU64Native, _MemU64Dart>('pro_memory_headroom'));
    if (fn == null) throw StateError('native core unavailable');
    return fn(_handle);
  }

  int budgetAppPeakBytes() {
    final _MemU64Dart? fn = _CoreLib.lookup((lib) =>
        lib.lookupFunction<_MemU64Native, _MemU64Dart>(
            'pro_memory_budget_app_peak'));
    if (fn == null) throw StateError('native core unavailable');
    return fn(_handle);
  }

  bool setPressure(int level) {
    final _MemLevelDart? fn = _CoreLib.lookup((lib) =>
        lib.lookupFunction<_MemLevelNative, _MemLevelDart>(
            'pro_memory_set_pressure'));
    if (fn == null) throw StateError('native core unavailable');
    return fn(_handle, level) == 1;
  }

  int recommendQuality() {
    final _MemResultDart? fn = _CoreLib.lookup((lib) =>
        lib.lookupFunction<_MemResultNative, _MemResultDart>(
            'pro_memory_recommend_quality'));
    if (fn == null) throw StateError('native core unavailable');
    return fn(_handle);
  }

  bool loadAiModel(String name, int bytes) {
    final _MemLoadDart? fn = _CoreLib.lookup((lib) =>
        lib.lookupFunction<_MemLoadNative, _MemLoadDart>(
            'pro_memory_load_ai_model'));
    if (fn == null) throw StateError('native core unavailable');
    final (Pointer<Uint8> namePtr, int nameLen) = _utf8Bytes(name);
    try {
      return fn(_handle, namePtr, nameLen, bytes) == 1;
    } finally {
      calloc.free(namePtr);
    }
  }

  bool unloadAiModel() {
    final _MemResultDart? fn = _CoreLib.lookup((lib) =>
        lib.lookupFunction<_MemResultNative, _MemResultDart>(
            'pro_memory_unload_ai_model'));
    if (fn == null) throw StateError('native core unavailable');
    return fn(_handle) == 1;
  }

  String aiModel() {
    final _MemNameDart? fn = _CoreLib.lookup((lib) => lib
        .lookupFunction<_MemNameNative, _MemNameDart>('pro_memory_ai_model'));
    if (fn == null) throw StateError('native core unavailable');
    final Pointer<Uint8> out = calloc<Uint8>(256);
    try {
      final int result = fn(_handle, out, 256);
      if (result < 0) return '';
      return _readCString(out);
    } finally {
      calloc.free(out);
    }
  }

  bool onMemoryPressure(int level) {
    final _MemLevelDart? fn = _CoreLib.lookup((lib) =>
        lib.lookupFunction<_MemLevelNative, _MemLevelDart>(
            'pro_memory_on_pressure'));
    if (fn == null) throw StateError('native core unavailable');
    final int result = fn(_handle, level);
    if (result < 0) {
      throw ArgumentError.value(
          level, 'level', 'invalid memory pressure level');
    }
    return result == 1;
  }

  void dispose() {
    final Pointer<Void>? ptr = _ptr;
    if (ptr == null) return;
    _ptr = null;
    final _MemFreeDart? fn = _CoreLib.lookup((lib) =>
        lib.lookupFunction<_MemFreeNative, _MemFreeDart>('pro_memory_free'));
    fn?.call(ptr);
  }
}

class NativeFramePool {
  Pointer<Void>? _ptr;

  NativeFramePool(int capacity, int slotBytes) {
    final _PoolNewDart? fn = _CoreLib.lookup((lib) =>
        lib.lookupFunction<_PoolNewNative, _PoolNewDart>('pro_frame_pool_new'));
    if (fn == null) {
      throw StateError('native core unavailable');
    }
    _ptr = fn(capacity, slotBytes);
    if (_ptr == null || _ptr!.address == 0) {
      throw StateError('native frame pool allocation failed');
    }
  }

  static bool get isAvailable => _CoreLib.isAvailable;

  Pointer<Void> get _handle {
    final Pointer<Void>? ptr = _ptr;
    if (ptr == null) {
      throw StateError('frame pool already disposed');
    }
    return ptr;
  }

  int? acquire() {
    final _PoolAcquireDart? fn = _CoreLib.lookup((lib) =>
        lib.lookupFunction<_PoolAcquireNative, _PoolAcquireDart>(
            'pro_frame_pool_acquire'));
    if (fn == null) throw StateError('native core unavailable');
    final Pointer<Uint64> out = calloc<Uint64>();
    try {
      if (fn(_handle, out) != 1) return null;
      return out.value;
    } finally {
      calloc.free(out);
    }
  }

  bool release(int handle) {
    final _PoolReleaseDart? fn = _CoreLib.lookup((lib) =>
        lib.lookupFunction<_PoolReleaseNative, _PoolReleaseDart>(
            'pro_frame_pool_release'));
    if (fn == null) throw StateError('native core unavailable');
    return fn(_handle, handle) == 1;
  }

  int usedCount() {
    final _PoolCountDart? fn = _CoreLib.lookup((lib) =>
        lib.lookupFunction<_PoolCountNative, _PoolCountDart>(
            'pro_frame_pool_used'));
    if (fn == null) throw StateError('native core unavailable');
    return fn(_handle);
  }

  int capacity() {
    final _PoolCountDart? fn = _CoreLib.lookup((lib) =>
        lib.lookupFunction<_PoolCountNative, _PoolCountDart>(
            'pro_frame_pool_capacity'));
    if (fn == null) throw StateError('native core unavailable');
    return fn(_handle);
  }

  int totalBytes() {
    final _MemU64Dart? fn = _CoreLib.lookup((lib) =>
        lib.lookupFunction<_MemU64Native, _MemU64Dart>(
            'pro_frame_pool_total_bytes'));
    if (fn == null) throw StateError('native core unavailable');
    return fn(_handle);
  }

  bool tryGrow(int extra, int maxTotalBytes) {
    final _PoolGrowDart? fn = _CoreLib.lookup((lib) =>
        lib.lookupFunction<_PoolGrowNative, _PoolGrowDart>(
            'pro_frame_pool_try_grow'));
    if (fn == null) throw StateError('native core unavailable');
    return fn(_handle, extra, maxTotalBytes) == 1;
  }

  void dispose() {
    final Pointer<Void>? ptr = _ptr;
    if (ptr == null) return;
    _ptr = null;
    final _MemFreeDart? fn = _CoreLib.lookup((lib) => lib
        .lookupFunction<_MemFreeNative, _MemFreeDart>('pro_frame_pool_free'));
    fn?.call(ptr);
  }
}

class NativeProjectHistory {
  Pointer<Void>? _ptr;

  NativeProjectHistory(int limit) {
    final _HistNewDart? fn = _CoreLib.lookup((lib) =>
        lib.lookupFunction<_HistNewNative, _HistNewDart>('pro_history_new'));
    if (fn == null) {
      throw StateError('native core unavailable');
    }
    _ptr = fn(limit);
    if (_ptr == null || _ptr!.address == 0) {
      throw StateError('native history allocation failed');
    }
  }

  NativeProjectHistory.unlimited() : this(0);

  static bool get isAvailable => _CoreLib.isAvailable;

  Pointer<Void> get _handle {
    final Pointer<Void>? ptr = _ptr;
    if (ptr == null) {
      throw StateError('history already disposed');
    }
    return ptr;
  }

  bool canUndo() {
    final _MemResultDart? fn = _CoreLib.lookup((lib) =>
        lib.lookupFunction<_MemResultNative, _MemResultDart>(
            'pro_history_can_undo'));
    if (fn == null) throw StateError('native core unavailable');
    return fn(_handle) == 1;
  }

  bool canRedo() {
    final _MemResultDart? fn = _CoreLib.lookup((lib) =>
        lib.lookupFunction<_MemResultNative, _MemResultDart>(
            'pro_history_can_redo'));
    if (fn == null) throw StateError('native core unavailable');
    return fn(_handle) == 1;
  }

  int length() {
    final _PoolCountDart? fn = _CoreLib.lookup((lib) => lib
        .lookupFunction<_PoolCountNative, _PoolCountDart>('pro_history_len'));
    if (fn == null) throw StateError('native core unavailable');
    return fn(_handle);
  }

  String? apply(String projectJson, String opJson) {
    final _HistApplyDart? fn = _CoreLib.lookup((lib) => lib
        .lookupFunction<_HistApplyNative, _HistApplyDart>('pro_history_apply'));
    if (fn == null) throw StateError('native core unavailable');
    final (Pointer<Uint8> projectPtr, int projectLen) = _utf8Bytes(projectJson);
    final (Pointer<Uint8> opPtr, int opLen) = _utf8Bytes(opJson);
    try {
      return _runOutBuffer((Pointer<Uint8> out, int cap) =>
          fn(_handle, projectPtr, projectLen, opPtr, opLen, out, cap));
    } finally {
      calloc.free(projectPtr);
      calloc.free(opPtr);
    }
  }

  String? undo(String projectJson) {
    return _step(projectJson, 'pro_history_undo');
  }

  String? redo(String projectJson) {
    return _step(projectJson, 'pro_history_redo');
  }

  String? _step(String projectJson, String symbol) {
    final _HistStepDart? fn = _CoreLib.lookup(
        (lib) => lib.lookupFunction<_HistStepNative, _HistStepDart>(symbol));
    if (fn == null) throw StateError('native core unavailable');
    final (Pointer<Uint8> projectPtr, int projectLen) = _utf8Bytes(projectJson);
    try {
      return _runOutBuffer((Pointer<Uint8> out, int cap) =>
          fn(_handle, projectPtr, projectLen, out, cap));
    } finally {
      calloc.free(projectPtr);
    }
  }

  void dispose() {
    final Pointer<Void>? ptr = _ptr;
    if (ptr == null) return;
    _ptr = null;
    final _MemFreeDart? fn = _CoreLib.lookup((lib) =>
        lib.lookupFunction<_MemFreeNative, _MemFreeDart>('pro_history_free'));
    fn?.call(ptr);
  }
}
