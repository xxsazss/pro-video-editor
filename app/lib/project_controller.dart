import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';

import 'native_bridge.dart';
import 'video_preview.dart';

class DartKeyframe {
  DartKeyframe(
      {required this.timeSec, required this.value, this.easing = 'Linear'});

  double timeSec;
  double value;
  String easing;

  factory DartKeyframe.fromJson(Map<String, dynamic> json) {
    return DartKeyframe(
      timeSec: (json['time_sec'] as num).toDouble(),
      value: (json['value'] as num).toDouble(),
      easing: json['easing'] as String? ?? 'Linear',
    );
  }

  Map<String, dynamic> toJson() => <String, dynamic>{
        'time_sec': timeSec,
        'value': value,
        'easing': easing,
      };
}

class DartClip {
  DartClip({
    required this.id,
    required this.sourcePath,
    this.proxyPath,
    required this.startSec,
    required this.inSec,
    required this.outSec,
    this.speed = 1.0,
    this.reversed = false,
    this.frozen = false,
    this.opacity = 1.0,
    List<DartKeyframe>? keyframes,
  }) : keyframes = keyframes ?? <DartKeyframe>[];

  String id;
  String sourcePath;
  String? proxyPath;
  double startSec;
  double inSec;
  double outSec;
  double speed;
  bool reversed;
  bool frozen;
  double opacity;
  List<DartKeyframe> keyframes;

  double get durationSec {
    if (frozen) return 0.0;
    final double src = (outSec - inSec).abs();
    if (speed.abs() < 1e-9) return src;
    return src / speed.abs();
  }

  double get endSec => startSec + durationSec;

  DartClip cloneWith({
    String? id,
    double? startSec,
    double? inSec,
    double? outSec,
  }) {
    return DartClip(
      id: id ?? this.id,
      sourcePath: sourcePath,
      proxyPath: proxyPath,
      startSec: startSec ?? this.startSec,
      inSec: inSec ?? this.inSec,
      outSec: outSec ?? this.outSec,
      speed: speed,
      reversed: reversed,
      frozen: frozen,
      opacity: opacity,
      keyframes: keyframes
          .map((DartKeyframe k) => DartKeyframe(
              timeSec: k.timeSec, value: k.value, easing: k.easing))
          .toList(),
    );
  }

  factory DartClip.fromJson(Map<String, dynamic> json) {
    final List<dynamic> rawKeyframes =
        json['keyframes'] as List<dynamic>? ?? <dynamic>[];
    return DartClip(
      id: json['id'] as String,
      sourcePath: json['source_path'] as String,
      proxyPath: json['proxy_path'] as String?,
      startSec: (json['start_sec'] as num).toDouble(),
      inSec: (json['in_sec'] as num).toDouble(),
      outSec: (json['out_sec'] as num).toDouble(),
      speed: (json['speed'] as num).toDouble(),
      reversed: json['reversed'] as bool? ?? false,
      frozen: json['frozen'] as bool? ?? false,
      opacity: (json['opacity'] as num).toDouble(),
      keyframes: rawKeyframes
          .map((dynamic k) => DartKeyframe.fromJson(k as Map<String, dynamic>))
          .toList(),
    );
  }

  Map<String, dynamic> toJson() => <String, dynamic>{
        'id': id,
        'source_path': sourcePath,
        'proxy_path': proxyPath,
        'start_sec': startSec,
        'in_sec': inSec,
        'out_sec': outSec,
        'speed': speed,
        'reversed': reversed,
        'frozen': frozen,
        'opacity': opacity,
        'keyframes': keyframes.map((DartKeyframe k) => k.toJson()).toList(),
      };
}

class DartTrack {
  DartTrack({
    required this.id,
    required this.kind,
    required this.name,
    this.muted = false,
    this.locked = false,
    List<DartClip>? clips,
  }) : clips = clips ?? <DartClip>[];

  String id;
  String kind;
  String name;
  bool muted;
  bool locked;
  List<DartClip> clips;

  factory DartTrack.fromJson(Map<String, dynamic> json) {
    final List<dynamic> rawClips =
        json['clips'] as List<dynamic>? ?? <dynamic>[];
    return DartTrack(
      id: json['id'] as String,
      kind: json['kind'] as String,
      name: json['name'] as String,
      muted: json['muted'] as bool? ?? false,
      locked: json['locked'] as bool? ?? false,
      clips: rawClips
          .map((dynamic c) => DartClip.fromJson(c as Map<String, dynamic>))
          .toList(),
    );
  }

  Map<String, dynamic> toJson() => <String, dynamic>{
        'id': id,
        'kind': kind,
        'name': name,
        'muted': muted,
        'locked': locked,
        'clips': clips.map((DartClip c) => c.toJson()).toList(),
      };
}

class DartMarker {
  DartMarker({required this.timeSec, required this.label, this.color = 0});

  double timeSec;
  String label;
  int color;

  factory DartMarker.fromJson(Map<String, dynamic> json) {
    return DartMarker(
      timeSec: (json['time_sec'] as num).toDouble(),
      label: json['label'] as String,
      color: (json['color'] as num).toInt(),
    );
  }

  Map<String, dynamic> toJson() => <String, dynamic>{
        'time_sec': timeSec,
        'label': label,
        'color': color,
      };
}

class DartProject {
  DartProject({
    required this.schemaVersion,
    required this.id,
    required this.name,
    required this.width,
    required this.height,
    required this.frameRate,
    required this.durationSec,
    required this.tracks,
    required this.markers,
    required this.createdAtUnixMs,
    required this.updatedAtUnixMs,
  });

  int schemaVersion;
  String id;
  String name;
  int width;
  int height;
  double frameRate;
  double durationSec;
  List<DartTrack> tracks;
  List<DartMarker> markers;
  int createdAtUnixMs;
  int updatedAtUnixMs;

  factory DartProject.empty(
      {int width = 1280, int height = 720, double frameRate = 30.0}) {
    final int now = DateTime.now().millisecondsSinceEpoch;
    final DartProject project = DartProject(
      schemaVersion: 1,
      id: 'prj-$now',
      name: 'Untitled',
      width: width,
      height: height,
      frameRate: frameRate,
      durationSec: 0.0,
      tracks: <DartTrack>[
        DartTrack(id: 'v1', kind: 'Video', name: 'Video 1'),
      ],
      markers: <DartMarker>[],
      createdAtUnixMs: now,
      updatedAtUnixMs: now,
    );
    return project;
  }

  factory DartProject.withSampleClip() {
    final DartProject project = DartProject.empty();
    project.tracks.single.clips.add(DartClip(
      id: 'sample-1',
      sourcePath: kSampleAsset,
      startSec: 0.0,
      inSec: 0.0,
      outSec: 3.0,
    ));
    project.recomputeDuration();
    return project;
  }

  void recomputeDuration() {
    double end = 0.0;
    for (final DartTrack track in tracks) {
      for (final DartClip clip in track.clips) {
        if (clip.endSec > end) end = clip.endSec;
      }
    }
    durationSec = end;
  }

  DartClip? clipById(String clipId) {
    for (final DartTrack track in tracks) {
      for (final DartClip clip in track.clips) {
        if (clip.id == clipId) return clip;
      }
    }
    return null;
  }

  ({int trackIndex, int clipIndex})? locateClip(String clipId) {
    for (int ti = 0; ti < tracks.length; ti++) {
      for (int ci = 0; ci < tracks[ti].clips.length; ci++) {
        if (tracks[ti].clips[ci].id == clipId) {
          return (trackIndex: ti, clipIndex: ci);
        }
      }
    }
    return null;
  }

  int get totalKeyframes {
    int count = 0;
    for (final DartTrack track in tracks) {
      for (final DartClip clip in track.clips) {
        count += clip.keyframes.length;
      }
    }
    return count;
  }

  factory DartProject.fromJson(Map<String, dynamic> json) {
    final List<dynamic> rawTracks =
        json['tracks'] as List<dynamic>? ?? <dynamic>[];
    final List<dynamic> rawMarkers =
        json['markers'] as List<dynamic>? ?? <dynamic>[];
    return DartProject(
      schemaVersion: (json['schema_version'] as num).toInt(),
      id: json['id'] as String,
      name: json['name'] as String,
      width: (json['width'] as num).toInt(),
      height: (json['height'] as num).toInt(),
      frameRate: (json['frame_rate'] as num).toDouble(),
      durationSec: (json['duration_sec'] as num).toDouble(),
      tracks: rawTracks
          .map((dynamic t) => DartTrack.fromJson(t as Map<String, dynamic>))
          .toList(),
      markers: rawMarkers
          .map((dynamic m) => DartMarker.fromJson(m as Map<String, dynamic>))
          .toList(),
      createdAtUnixMs: (json['created_at_unix_ms'] as num).toInt(),
      updatedAtUnixMs: (json['updated_at_unix_ms'] as num).toInt(),
    );
  }

  Map<String, dynamic> toJson() => <String, dynamic>{
        'schema_version': schemaVersion,
        'id': id,
        'name': name,
        'width': width,
        'height': height,
        'frame_rate': frameRate,
        'duration_sec': durationSec,
        'tracks': tracks.map((DartTrack t) => t.toJson()).toList(),
        'markers': markers.map((DartMarker m) => m.toJson()).toList(),
        'created_at_unix_ms': createdAtUnixMs,
        'updated_at_unix_ms': updatedAtUnixMs,
      };
}

class ProjectController extends ChangeNotifier {
  ProjectController({String? storageDirectory, DartProject? initialProject})
      : _storageDirectory = storageDirectory,
        _project = initialProject ?? DartProject.withSampleClip();

  DartProject _project;
  final String? _storageDirectory;
  NativeProjectHistory? _history;
  bool _nativeChecked = false;
  bool _nativeAvailable = false;
  final List<String> _undoStack = <String>[];
  final List<String> _redoStack = <String>[];
  Timer? _autosaveTimer;
  int _idCounter = 0;

  String? lastError;
  bool recoveredAutosave = false;

  DartProject get project => _project;
  String get projectJson => jsonEncode(_project.toJson());

  bool get nativeAvailable {
    if (!_nativeChecked) {
      _nativeChecked = true;
      try {
        _nativeAvailable = NativeCoreBridge.schemaVersion() == 1;
      } catch (_) {
        _nativeAvailable = false;
      }
    }
    return _nativeAvailable;
  }

  bool get canUndo {
    if (nativeAvailable) {
      try {
        _history ??= NativeProjectHistory.unlimited();
        return _history!.canUndo();
      } catch (_) {
        // History queries run during build(); never let an FFI error escape
        // into the widget tree. The snapshot stack remains available.
        return _undoStack.isNotEmpty;
      }
    }
    return _undoStack.isNotEmpty;
  }

  bool get canRedo {
    if (nativeAvailable) {
      try {
        _history ??= NativeProjectHistory.unlimited();
        return _history!.canRedo();
      } catch (_) {
        return _redoStack.isNotEmpty;
      }
    }
    return _redoStack.isNotEmpty;
  }

  String get storageDir {
    final String? provided = _storageDirectory;
    if (provided != null) return provided;
    return '${Directory.systemTemp.path}/pro_video_editor';
  }

  String get projectPath => '$storageDir/project.pve.json';
  String get autosavePath => '$projectPath.autosave';

  Future<void> init() async {
    try {
      Directory(storageDir).createSync(recursive: true);
    } catch (_) {}
    String? recovered;
    if (nativeAvailable) {
      try {
        recovered = NativeCoreBridge.recoverProject(storageDir);
      } catch (_) {
        recovered = null;
      }
    }
    recovered ??= _readFileOrNull(autosavePath);
    if (recovered != null && recovered.isNotEmpty) {
      try {
        final DartProject parsed = DartProject.fromJson(
          jsonDecode(recovered) as Map<String, dynamic>,
        );
        if (parsed.schemaVersion == 1 && parsed.tracks.isNotEmpty) {
          _project = parsed;
          recoveredAutosave = true;
        }
      } catch (_) {}
    }
    notifyListeners();
  }

  String? _readFileOrNull(String path) {
    try {
      final File file = File(path);
      if (file.existsSync()) return file.readAsStringSync();
    } catch (_) {}
    return null;
  }

  bool _reject(String message) {
    lastError = message;
    notifyListeners();
    return false;
  }

  void _recordUndo(String snapshot, {bool clearRedo = true}) {
    _undoStack.add(snapshot);
    if (_undoStack.length > 200) _undoStack.removeAt(0);
    if (clearRedo) _redoStack.clear();
  }

  void _recordRedo(String snapshot) {
    _redoStack.add(snapshot);
    if (_redoStack.length > 200) _redoStack.removeAt(0);
  }

  Future<bool> applyOp(Map<String, dynamic> op) async {
    final String previous = projectJson;
    final String opJson;
    try {
      opJson = jsonEncode(op);
    } catch (error) {
      return _reject('The edit could not be serialized: $error');
    }
    if (nativeAvailable) {
      try {
        _history ??= NativeProjectHistory.unlimited();
        final String? result = _history!.apply(previous, opJson);
        if (result == null) {
          return _reject('The native core rejected that edit.');
        }
        final DartProject updated =
            DartProject.fromJson(jsonDecode(result) as Map<String, dynamic>);
        _project = updated;
        _recordUndo(previous);
        lastError = null;
        _afterChange();
        return true;
      } catch (error) {
        return _reject('The native core could not apply that edit: $error');
      }
    }
    try {
      _applyOpFallback(op);
    } catch (error) {
      // A fallback operation can fail after partially mutating the model.
      // Restore the snapshot so a visible error never leaves a half-edit.
      try {
        _project =
            DartProject.fromJson(jsonDecode(previous) as Map<String, dynamic>);
      } catch (_) {}
      return _reject('The edit could not be applied: $error');
    }
    _recordUndo(previous);
    lastError = null;
    _afterChange();
    return true;
  }

  Future<bool> undo() async {
    final String previous = projectJson;
    if (nativeAvailable) {
      try {
        _history ??= NativeProjectHistory.unlimited();
        final String? result = _history!.undo(previous);
        if (result == null) return _reject('Nothing to undo.');
        _project =
            DartProject.fromJson(jsonDecode(result) as Map<String, dynamic>);
        if (_undoStack.isNotEmpty) _undoStack.removeLast();
        _recordRedo(previous);
        lastError = null;
        _afterChange();
        return true;
      } catch (error) {
        return _reject('The native core could not undo that edit: $error');
      }
    }
    if (_undoStack.isEmpty) return _reject('Nothing to undo.');
    try {
      _recordRedo(previous);
      _project = DartProject.fromJson(
          jsonDecode(_undoStack.removeLast()) as Map<String, dynamic>);
      lastError = null;
      _afterChange();
      return true;
    } catch (error) {
      return _reject('The edit could not be undone: $error');
    }
  }

  Future<bool> redo() async {
    final String previous = projectJson;
    if (nativeAvailable) {
      try {
        _history ??= NativeProjectHistory.unlimited();
        final String? result = _history!.redo(previous);
        if (result == null) return _reject('Nothing to redo.');
        _project =
            DartProject.fromJson(jsonDecode(result) as Map<String, dynamic>);
        if (_redoStack.isNotEmpty) _redoStack.removeLast();
        _recordUndo(previous, clearRedo: false);
        lastError = null;
        _afterChange();
        return true;
      } catch (error) {
        return _reject('The native core could not redo that edit: $error');
      }
    }
    if (_redoStack.isEmpty) return _reject('Nothing to redo.');
    try {
      _recordUndo(previous, clearRedo: false);
      _project = DartProject.fromJson(
          jsonDecode(_redoStack.removeLast()) as Map<String, dynamic>);
      lastError = null;
      _afterChange();
      return true;
    } catch (error) {
      return _reject('The edit could not be redone: $error');
    }
  }

  void _afterChange() {
    _project.recomputeDuration();
    _project.updatedAtUnixMs = DateTime.now().millisecondsSinceEpoch;
    _scheduleAutosave();
    notifyListeners();
  }

  void _scheduleAutosave() {
    _autosaveTimer?.cancel();
    _autosaveTimer = Timer(const Duration(milliseconds: 700), () {
      unawaited(saveAutosave());
    });
  }

  Future<bool> save() => _writeProject(projectPath);

  Future<bool> saveAutosave() => _writeProject(autosavePath);

  Future<bool> _writeProject(String path) async {
    try {
      Directory(storageDir).createSync(recursive: true);
      if (nativeAvailable) {
        final bool ok = NativeCoreBridge.saveProject(path, projectJson);
        if (!ok) {
          lastError = 'The native core could not save the project.';
          notifyListeners();
        }
        return ok;
      }
      await File(path).writeAsString(projectJson);
      return true;
    } catch (e) {
      lastError = e.toString();
      notifyListeners();
      return false;
    }
  }

  String _uniqueClipId(String base) {
    final Set<String> existing = <String>{};
    for (final DartTrack track in _project.tracks) {
      for (final DartClip clip in track.clips) {
        existing.add(clip.id);
      }
    }
    String candidate = base;
    int suffix = 1;
    while (existing.contains(candidate)) {
      suffix += 1;
      candidate = '$base-$suffix';
    }
    return candidate;
  }

  Future<bool> trimClip(String clipId,
      {double? newIn, double? newOut, double? newStart}) {
    final DartClip? clip = _project.clipById(clipId);
    if (clip == null) {
      return Future<bool>.value(_reject('Select a clip to trim.'));
    }
    return applyOp(<String, dynamic>{
      'TrimClip': <String, dynamic>{
        'clip_id': clipId,
        'before_in': clip.inSec,
        'before_out': clip.outSec,
        'before_start': clip.startSec,
        'after_in': newIn ?? clip.inSec,
        'after_out': newOut ?? clip.outSec,
        'after_start': newStart ?? clip.startSec,
      },
    });
  }

  Future<bool> splitClipAt(String clipId, double timelineSec) {
    final DartClip? clip = _project.clipById(clipId);
    final ({int trackIndex, int clipIndex})? location =
        _project.locateClip(clipId);
    if (clip == null || location == null) {
      return Future<bool>.value(_reject('Select a clip to split.'));
    }
    if (timelineSec <= clip.startSec + 0.05 ||
        timelineSec >= clip.endSec - 0.05) {
      lastError = 'Move the playhead inside the clip to split it.';
      notifyListeners();
      return Future<bool>.value(false);
    }
    final double splitSrc =
        clip.inSec + (timelineSec - clip.startSec) * clip.speed;
    final DartClip left = clip.cloneWith(outSec: splitSrc);
    final DartClip right = clip.cloneWith(
      id: _uniqueClipId('${clip.id}_r'),
      inSec: splitSrc,
      startSec: timelineSec,
    );
    return applyOp(<String, dynamic>{
      'SplitClip': <String, dynamic>{
        'track_id': _project.tracks[location.trackIndex].id,
        'index': location.clipIndex,
        'original': clip.toJson(),
        'left': left.toJson(),
        'right': right.toJson(),
      },
    });
  }

  Future<bool> rippleDeleteClip(String clipId) {
    final DartClip? clip = _project.clipById(clipId);
    final ({int trackIndex, int clipIndex})? location =
        _project.locateClip(clipId);
    if (clip == null || location == null) {
      return Future<bool>.value(_reject('Select a clip to delete.'));
    }
    return applyOp(<String, dynamic>{
      'RippleDeleteClip': <String, dynamic>{
        'track_id': _project.tracks[location.trackIndex].id,
        'index': location.clipIndex,
        'clip': clip.toJson(),
      },
    });
  }

  Future<bool> moveClipBy(String clipId, int direction) {
    final ({int trackIndex, int clipIndex})? location =
        _project.locateClip(clipId);
    if (location == null) {
      return Future<bool>.value(_reject('Select a clip to move.'));
    }
    final int target = location.clipIndex + direction;
    final DartTrack track = _project.tracks[location.trackIndex];
    if (target < 0 || target >= track.clips.length) {
      final String message = direction < 0
          ? 'Move left with nowhere to move.'
          : 'Move right with nowhere to move.';
      return Future<bool>.value(_reject(message));
    }
    return applyOp(<String, dynamic>{
      'SwapClipPositions': <String, dynamic>{
        'track_id': track.id,
        'index_a': location.clipIndex,
        'index_b': target,
      },
    });
  }

  Future<bool> addKeyframeAt(String clipId, double timeSec) async {
    final DartClip? clip = _project.clipById(clipId);
    if (clip == null) return _reject('Select a clip to add a keyframe.');
    for (int i = 0; i < clip.keyframes.length; i++) {
      if ((clip.keyframes[i].timeSec - timeSec).abs() < 0.05) {
        final Map<String, dynamic> remove = <String, dynamic>{
          'RemoveKeyframe': <String, dynamic>{
            'clip_id': clipId,
            'index': i,
            'keyframe': clip.keyframes[i].toJson(),
          },
        };
        if (!await applyOp(remove)) return false;
        break;
      }
    }
    return applyOp(<String, dynamic>{
      'AddKeyframe': <String, dynamic>{
        'clip_id': clipId,
        'keyframe': <String, dynamic>{
          'time_sec': timeSec,
          'value': 0.0,
          'easing': 'Linear',
        },
      },
    });
  }

  Future<bool> appendClip(String sourcePath, double durationSec) {
    DartTrack? videoTrack;
    for (final DartTrack track in _project.tracks) {
      if (track.kind == 'Video') {
        videoTrack = track;
        break;
      }
    }
    final String trackId = videoTrack?.id ?? 'v1';
    final double start =
        (_project.durationSec) > 0 ? _project.durationSec : 0.0;
    final String clipId = _uniqueClipId(
        'clip-${DateTime.now().millisecondsSinceEpoch}-${_idCounter++}');
    final DartClip clip = DartClip(
      id: clipId,
      sourcePath: sourcePath,
      startSec: videoTrack == null ? 0.0 : start,
      inSec: 0.0,
      outSec: durationSec > 0 ? durationSec : 3.0,
    );
    final Map<String, dynamic> op = <String, dynamic>{
      'AddClip': <String, dynamic>{
        'track_id': trackId,
        'index': (videoTrack?.clips.length ?? 0),
        'clip': clip.toJson(),
      },
    };
    if (videoTrack == null) {
      return applyOp(<String, dynamic>{
        'AddTrack': <String, dynamic>{
          'index': _project.tracks.length,
          'track':
              DartTrack(id: trackId, kind: 'Video', name: 'Video 1').toJson(),
        },
      }).then((bool added) async {
        if (!added) return false;
        return applyOp(op);
      });
    }
    return applyOp(op);
  }

  void _applyOpFallback(Map<String, dynamic> op) {
    final String kind = op.keys.single;
    final Map<String, dynamic> body = op[kind] as Map<String, dynamic>;
    switch (kind) {
      case 'TrimClip':
        final DartClip clip = _requireClip(body['clip_id'] as String);
        final double newIn = (body['after_in'] as num).toDouble();
        final double newOut = (body['after_out'] as num).toDouble();
        final double newStart = (body['after_start'] as num).toDouble();
        if (newIn < 0 || newOut <= newIn || newStart < 0) {
          throw StateError('invalid trim range');
        }
        clip.inSec = newIn;
        clip.outSec = newOut;
        clip.startSec = newStart;
        break;
      case 'SplitClip':
        final DartTrack track = _requireTrack(body['track_id'] as String);
        final int index = (body['index'] as num).toInt();
        track.clips.removeAt(index);
        track.clips.insert(
            index, DartClip.fromJson(body['right'] as Map<String, dynamic>));
        track.clips.insert(
            index, DartClip.fromJson(body['left'] as Map<String, dynamic>));
        break;
      case 'RippleDeleteClip':
        final DartTrack track = _requireTrack(body['track_id'] as String);
        final int index = (body['index'] as num).toInt();
        final double duration = track.clips[index].durationSec;
        track.clips.removeAt(index);
        for (int i = index; i < track.clips.length; i++) {
          track.clips[i].startSec -= duration;
        }
        break;
      case 'SwapClipPositions':
        final DartTrack track = _requireTrack(body['track_id'] as String);
        final int a = (body['index_a'] as num).toInt();
        final int b = (body['index_b'] as num).toInt();
        double cursor = track.clips.isEmpty ? 0.0 : track.clips.first.startSec;
        final DartClip held = track.clips[a];
        track.clips[a] = track.clips[b];
        track.clips[b] = held;
        for (final DartClip clip in track.clips) {
          clip.startSec = cursor;
          cursor += clip.durationSec;
        }
        break;
      case 'AddClip':
        final DartTrack track = _requireTrack(body['track_id'] as String);
        int index = (body['index'] as num).toInt();
        if (index > track.clips.length) index = track.clips.length;
        track.clips.insert(
            index, DartClip.fromJson(body['clip'] as Map<String, dynamic>));
        break;
      case 'AddTrack':
        _project.tracks
            .add(DartTrack.fromJson(body['track'] as Map<String, dynamic>));
        break;
      case 'AddKeyframe':
        final DartClip clip = _requireClip(body['clip_id'] as String);
        clip.keyframes.add(
            DartKeyframe.fromJson(body['keyframe'] as Map<String, dynamic>));
        clip.keyframes.sort(
            (DartKeyframe x, DartKeyframe y) => x.timeSec.compareTo(y.timeSec));
        break;
      case 'RemoveKeyframe':
        final DartClip clip = _requireClip(body['clip_id'] as String);
        clip.keyframes.removeAt((body['index'] as num).toInt());
        break;
      default:
        throw StateError('unsupported op in fallback: $kind');
    }
  }

  DartClip _requireClip(String clipId) {
    final DartClip? clip = _project.clipById(clipId);
    if (clip == null) throw StateError('clip not found: $clipId');
    return clip;
  }

  DartTrack _requireTrack(String trackId) {
    for (final DartTrack track in _project.tracks) {
      if (track.id == trackId) return track;
    }
    throw StateError('track not found: $trackId');
  }

  @override
  void dispose() {
    _autosaveTimer?.cancel();
    _history?.dispose();
    super.dispose();
  }
}
