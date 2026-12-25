import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:pro_video_editor_app/native_bridge.dart';

const String _projectJson =
    '{"schema_version":1,"id":"prj-test","name":"DartBridge","width":1280,"height":720,"frame_rate":30.0,"duration_sec":0.0,"tracks":[],"markers":[],"created_at_unix_ms":0,"updated_at_unix_ms":0}';

const String _addTrackOp =
    '{"AddTrack":{"index":0,"track":{"id":"t3","kind":"Video","name":"V3","muted":false,"locked":false,"clips":[]}}}';

void _requireNativeCore() {
  expect(
    NativeCoreBridge.isAvailable,
    isTrue,
    reason: 'libpro_video_core not loaded. Build it first with `cargo build` '
        'at the repo root, or set PVE_NATIVE_LIB to its path. The FFI tests '
        'must fail, never skip, when the library is missing.',
  );
}

void main() {
  test('native bridge loads the Rust core library', () {
    _requireNativeCore();
    expect(NativeCoreBridge.schemaVersion(), 1);
    expect(NativeCoreBridge.bezierEase(0.0, 0.42, 0.58), closeTo(0.0, 1e-9));
    expect(NativeCoreBridge.bezierEase(1.0, 0.42, 0.58), closeTo(1.0, 1e-9));
    expect(NativeCoreBridge.isValidSegment(0.0, 3.0), isTrue);
    expect(NativeCoreBridge.isValidSegment(0.0, 30.0), isFalse);
  });

  test('memory governor enforces budget and single resident model', () {
    _requireNativeCore();
    final NativeMemoryGovernor governor = NativeMemoryGovernor.low();
    try {
      expect(governor.budgetAppPeakBytes(), 350 * 1024 * 1024);
      expect(governor.tryAllocate(1024 * 1024), isTrue);
      expect(governor.liveBytes(), 1024 * 1024);
      expect(governor.tryAllocate(600 * 1024 * 1024), isFalse);
      expect(governor.recommendQuality(), 1);
      expect(governor.loadAiModel('whisper-tiny', 40 * 1024 * 1024), isTrue);
      expect(governor.aiModel(), 'whisper-tiny');
      expect(governor.loadAiModel('other-model', 1024), isFalse);
      expect(governor.onMemoryPressure(2), isTrue);
      expect(governor.aiModel(), '');
      expect(governor.recommendQuality(), 0);
      governor.release(1024 * 1024);
      expect(governor.liveBytes(), 0);
    } finally {
      governor.dispose();
    }
  });

  test('frame pool rejects stale handles through FFI', () {
    _requireNativeCore();
    final NativeFramePool pool = NativeFramePool(1, 512);
    try {
      final int? first = pool.acquire();
      expect(first, isNotNull);
      expect(pool.acquire(), isNull);
      expect(pool.release(first!), isTrue);
      final int? second = pool.acquire();
      expect(second, isNotNull);
      expect(pool.release(first), isFalse);
      expect(pool.release(second!), isTrue);
      expect(pool.usedCount(), 0);
    } finally {
      pool.dispose();
    }
  });

  test('project history applies and undoes ops through FFI', () {
    _requireNativeCore();
    final NativeProjectHistory history = NativeProjectHistory.unlimited();
    try {
      final String? applied = history.apply(_projectJson, _addTrackOp);
      expect(applied, isNotNull);
      expect(applied, contains('"t3"'));
      expect(history.canUndo(), isTrue);
      final String? undone = history.undo(applied!);
      expect(undone, isNotNull);
      expect(undone, isNot(contains('"t3"')));
      expect(history.canRedo(), isTrue);
      final String? redone = history.redo(undone!);
      expect(redone, contains('"t3"'));
    } finally {
      history.dispose();
    }
  });

  test('project save and load roundtrip through FFI', () async {
    _requireNativeCore();
    final Directory dir = await Directory.systemTemp.createTemp('pve_bridge_');
    try {
      final String path = '${dir.path}/project.pve.json';
      expect(NativeCoreBridge.saveProject(path, _projectJson), isTrue);
      final String? loaded = NativeCoreBridge.loadProject(path);
      expect(loaded, isNotNull);
      expect(loaded, contains('"DartBridge"'));
    } finally {
      await dir.delete(recursive: true);
    }
  });
}
