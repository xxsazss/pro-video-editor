import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';
import 'puppeteer_panel.dart';
import 'roto_panel.dart';
import 'voice_panel.dart';
import 'outpaint_foley_panel.dart';
import 'timeline_widget.dart';
import 'debug_report.dart';
import 'project_controller.dart';
import 'media_codec_channel.dart';
import 'ai_models.dart';
import 'curve_editor.dart';
import 'video_preview.dart';

void main() => runApp(const ProVideoEditorApp());

class ProVideoEditorApp extends StatelessWidget {
  const ProVideoEditorApp(
      {super.key, this.videoController, this.projectController});

  final VideoPreviewController? videoController;
  final ProjectController? projectController;

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Pro Video Editor',
      debugShowCheckedModeBanner: false,
      theme: ThemeData.dark().copyWith(
        scaffoldBackgroundColor: const Color(0xFF0E0F13),
        colorScheme: const ColorScheme.dark(primary: Color(0xFF6C63FF)),
      ),
      home: EditorScreen(
          videoController: videoController,
          projectController: projectController),
    );
  }
}

class EditorScreen extends StatefulWidget {
  const EditorScreen({super.key, this.videoController, this.projectController});

  final VideoPreviewController? videoController;
  final ProjectController? projectController;

  @override
  State<EditorScreen> createState() => _EditorScreenState();
}

class _EditorScreenState extends State<EditorScreen>
    with SingleTickerProviderStateMixin {
  late final AnimationController _ticker;
  late final VideoPreviewController _video;
  late final ProjectController _project;
  bool _ownsVideo = false;
  bool _ownsProject = false;
  bool _scrubbing = false;
  bool _syncingPreview = false;
  String? _previewClipId;
  StreamSubscription<Map<String, dynamic>>? _progressSubscription;

  bool isPlaying = false;
  double playheadSec = 0.0;
  String renderStatus = '';
  String? _lastUiError;
  String? _selectedClipId;

  DeviceTier tier = DeviceTier.high;
  EasingPreset easingPreset = EasingPreset.easeInOut;
  String activeTool = 'Image-to-Motion';
  MotionPreset preset = MotionPreset.headNod;
  double intensity = 0.7;
  RotoEffect rotoEffect = RotoEffect.glow;
  double rotoFeather = 0.3;
  VoiceTone voiceTone = VoiceTone.radioWarm;
  bool lipSyncOn = true;
  OutpaintMode outpaintMode = OutpaintMode.mirrorFill;
  FoleyType foleyType = FoleyType.impact;

  final List<String> proTools = const [
    'Image-to-Motion',
    'AI Voice & Dub',
    'Outpaint',
    'AI Foley',
    'Smart Roto',
  ];

  bool get _realVideo => _video.isReady;

  double get _timelineDuration {
    final double projectDuration = _project.project.durationSec;
    if (projectDuration > 0) return projectDuration;
    if (_video.durationSec > 0) return _video.durationSec;
    return 3.0;
  }

  List<DartClip> get _videoClips {
    final List<DartClip> clips = <DartClip>[];
    for (final DartTrack track in _project.project.tracks) {
      if (track.kind == 'Video') {
        clips.addAll(track.clips);
      }
    }
    clips.sort((DartClip a, DartClip b) => a.startSec.compareTo(b.startSec));
    return clips;
  }

  DartClip? _clipForTimeline(double timelineSec) {
    final List<DartClip> clips = _videoClips;
    for (final DartClip clip in clips) {
      if (timelineSec >= clip.startSec && timelineSec < clip.endSec)
        return clip;
    }
    for (final DartClip clip in clips) {
      if (clip.startSec > timelineSec) return clip;
    }
    if (clips.isNotEmpty) return clips.last;
    return null;
  }

  DartClip? _selectedOrCurrentClip() {
    final String? selected = _selectedClipId;
    if (selected != null) {
      final DartClip? clip = _project.project.clipById(selected);
      if (clip != null) return clip;
    }
    return _clipForTimeline(playheadSec);
  }

  @override
  void initState() {
    super.initState();
    tier = detectDeviceTier(widthDp: screenWidthDp());
    _video = widget.videoController ?? VideoPreviewController(tier: tier);
    _ownsVideo = widget.videoController == null;
    _project = widget.projectController ?? ProjectController();
    _ownsProject = widget.projectController == null;
    _selectedClipId = _videoClips.isEmpty ? null : _videoClips.first.id;
    _previewClipId = _selectedClipId;
    _project.addListener(_onProjectChanged);
    _video.addListener(_onVideoTick);
    _ticker = AnimationController(
      vsync: this,
      duration: Duration(milliseconds: (_timelineDuration * 1000).round()),
    )..addListener(() {
        if (isPlaying && !_realVideo && !_scrubbing) {
          setState(() => playheadSec = (_ticker.value * _timelineDuration)
              .clamp(0.0, _timelineDuration)
              .toDouble());
        }
      });
    _video.load(kSampleAsset);
    unawaited(_project.init().then((_) {
      if (!mounted) return;
      final List<DartClip> clips = _videoClips;
      if (clips.isNotEmpty) {
        _selectedClipId = clips.first.id;
        _previewClipId = clips.first.id;
      }
      if (_project.recoveredAutosave) {
        setState(() => renderStatus = 'Recovered autosave');
      }
      unawaited(_syncPreviewToPlayhead());
    }));
  }

  @override
  void dispose() {
    _progressSubscription?.cancel();
    _ticker.dispose();
    _video.removeListener(_onVideoTick);
    _project.removeListener(_onProjectChanged);
    if (_ownsVideo) _video.dispose();
    if (_ownsProject) _project.dispose();
    super.dispose();
  }

  void _onProjectChanged() {
    if (!mounted) return;
    setState(() {});
    _ticker.duration =
        Duration(milliseconds: (_timelineDuration * 1000).round());
    unawaited(_syncPreviewToPlayhead());
  }

  void _onVideoTick() {
    if (!mounted) return;
    setState(() => isPlaying = _video.isPlaying);
    if (_syncingPreview || !_realVideo || _scrubbing) return;
    final DartClip? previewClip = _previewClipId == null
        ? null
        : _project.project.clipById(_previewClipId!);
    if (previewClip == null) return;
    final double enginePos = _video.positionSec;
    if (enginePos >= previewClip.outSec - 0.02) {
      unawaited(_advanceToNextClip(previewClip));
      return;
    }
    if (enginePos < previewClip.inSec) return;
    final double speed =
        previewClip.speed.abs() < 1e-9 ? 1.0 : previewClip.speed;
    final double timeline =
        previewClip.startSec + (enginePos - previewClip.inSec) / speed;
    setState(
        () => playheadSec = timeline.clamp(0.0, _timelineDuration).toDouble());
  }

  Future<void> _advanceToNextClip(DartClip current) async {
    final List<DartClip> clips = _videoClips;
    final int index = clips.indexWhere((DartClip c) => c.id == current.id);
    if (index < 0 || index + 1 >= clips.length) {
      setState(() {
        playheadSec = current.endSec;
        isPlaying = false;
      });
      await _video.pause();
      return;
    }
    final DartClip next = clips[index + 1];
    final bool wasPlaying = _video.isPlaying;
    setState(() {
      playheadSec = next.startSec;
      _selectedClipId = next.id;
    });
    _syncingPreview = true;
    await _video.load(next.sourcePath);
    _previewClipId = next.id;
    await _video.seek(next.inSec);
    _syncingPreview = false;
    if (wasPlaying) await _video.play();
  }

  Future<void> _syncPreviewToPlayhead() async {
    if (_syncingPreview) return;
    final DartClip? clip = _clipForTimeline(playheadSec);
    if (clip == null) return;
    final bool needsLoad =
        _video.source != clip.sourcePath || _previewClipId != clip.id;
    if (!_realVideo && !needsLoad) return;
    final bool wasPlaying = isPlaying || _video.isPlaying;
    final double speed = clip.speed.abs() < 1e-9 ? 1.0 : clip.speed;
    final double sourceTime =
        (clip.inSec + (playheadSec - clip.startSec) * speed)
            .clamp(clip.inSec, clip.outSec)
            .toDouble();
    _syncingPreview = true;
    try {
      if (needsLoad) {
        await _video.load(clip.sourcePath);
        _previewClipId = clip.id;
      }
      if (_video.isReady) {
        await _video.seek(sourceTime);
        if (wasPlaying && !_video.isPlaying) {
          await _video.play();
        } else if (!wasPlaying && _video.isPlaying) {
          await _video.pause();
        }
      }
    } catch (_) {
    } finally {
      _syncingPreview = false;
    }
  }

  void _togglePlay() {
    if (_realVideo) {
      unawaited(_syncPreviewToPlayhead().then((_) => _video.togglePlay()));
      return;
    }
    setState(() {
      isPlaying = !isPlaying;
      if (isPlaying) {
        final double duration = _timelineDuration;
        final double t = duration > 0
            ? (playheadSec / duration).clamp(0.0, 0.999).toDouble()
            : 0.0;
        _ticker.duration = Duration(milliseconds: (duration * 1000).round());
        _ticker.forward(from: t);
      } else {
        _ticker.stop();
      }
    });
  }

  Future<void> _importVideo() async {
    String? picked;
    try {
      final XFile? file =
          await ImagePicker().pickVideo(source: ImageSource.gallery);
      picked = file?.path;
    } catch (_) {
      picked = null;
    }
    final String source = picked ?? kSampleAsset;
    await _video.load(source);
    if (!mounted) return;
    final double duration = _video.durationSec > 0 ? _video.durationSec : 3.0;
    final bool appended = await _project.appendClip(source, duration);
    if (!mounted) return;
    if (appended) {
      final List<DartClip> clips = _videoClips;
      if (clips.isNotEmpty) {
        final DartClip last = clips.last;
        setState(() {
          _selectedClipId = last.id;
          playheadSec = last.startSec;
          renderStatus = 'Loaded: ${source.split('/').last}';
        });
      }
    } else {
      setState(() => renderStatus = 'Loaded: ${source.split('/').last}');
    }
    unawaited(_syncPreviewToPlayhead());
  }

  void _toggleTier() {
    setState(() {
      tier = tier == DeviceTier.low ? DeviceTier.high : DeviceTier.low;
      _video.tier = tier;
    });
  }

  void _showError(String message) {
    _lastUiError = message;
    if (!mounted) return;
    showDialog<void>(
      context: context,
      builder: (BuildContext dialogContext) => AlertDialog(
        title: const Text('Something went wrong'),
        content: Text(message),
        actions: <Widget>[
          TextButton(
            onPressed: () => Navigator.pop(dialogContext),
            child: const Text('OK'),
          ),
        ],
      ),
    );
  }

  Future<void> _runOp(Future<bool> Function() op, String successMessage) async {
    bool ok = false;
    try {
      ok = await op();
    } catch (error) {
      _lastUiError = error.toString();
    }
    if (!mounted) return;
    if (ok) {
      _lastUiError = null;
      setState(() => renderStatus = successMessage);
    } else {
      _showError(_lastUiError ??
          _project.lastError ??
          'That edit could not be applied.');
    }
    unawaited(_syncPreviewToPlayhead());
  }

  Future<void> _copyDebugLog() async {
    try {
      final String report = await createDebugReport(
        lastError: _lastUiError ?? _project.lastError,
        status: renderStatus,
        storagePath: _project.storageDir,
        clipCount: _videoClips.length,
        trackCount: _project.project.tracks.length,
      );
      await Clipboard.setData(ClipboardData(text: report));
      if (!mounted) return;
      setState(() => renderStatus = 'Debug log copied to clipboard');
    } catch (error) {
      _showError('Could not copy debug log: $error');
    }
  }

  Future<void> _addKeyframe() async {
    final DartClip? clip = _selectedOrCurrentClip();
    if (clip == null) {
      _showError('Import or select a clip first.');
      return;
    }
    final double localTime =
        (playheadSec - clip.startSec).clamp(0.0, clip.durationSec).toDouble();
    await _runOp(
        () => _project.addKeyframeAt(clip.id, localTime), 'Keyframe added');
  }

  Future<void> _startExport() async {
    final List<DartClip> clips = _videoClips;
    if (clips.isEmpty) {
      _showError('Nothing to export: the project has no video clips.');
      return;
    }
    for (final DartClip clip in clips) {
      if (clip.reversed || clip.frozen) {
        _showError(
            'Export does not support reversed or frozen clips yet (${clip.id}). Remove reverse/freeze or use another clip.');
        return;
      }
    }
    if (!Platform.isAndroid) {
      _showError(
          'Native export runs in the Android app. Build and install the APK to export this project.');
      return;
    }
    final bool saved = await _project.save();
    if (!saved) {
      _showError(
          _project.lastError ?? 'The project could not be saved for export.');
      return;
    }
    if (!mounted) return;
    final String dir = '${_project.storageDir}/exports';
    try {
      Directory(dir).createSync(recursive: true);
    } catch (_) {}
    final String outputPath =
        '$dir/pro_export_${DateTime.now().millisecondsSinceEpoch}.mp4';

    final ValueNotifier<double> fractionNotifier = ValueNotifier<double>(0.0);
    final ValueNotifier<String> stageNotifier =
        ValueNotifier<String>('Preparing export');
    await _progressSubscription?.cancel();
    _progressSubscription =
        MediaCodecChannel.progress.listen((Map<String, dynamic> event) {
      final dynamic f = event['fraction'];
      if (f is num) fractionNotifier.value = f.toDouble();
      final dynamic s = event['stage'];
      if (s is String) stageNotifier.value = s;
    });

    if (!mounted) return;
    final BuildContext dialogHostContext = context;
    BuildContext? exportDialogContext;
    unawaited(showDialog<void>(
      context: dialogHostContext,
      barrierDismissible: false,
      builder: (BuildContext dialogContext) {
        exportDialogContext = dialogContext;
        return AlertDialog(
          title: const Text('Exporting video'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              ValueListenableBuilder<String>(
                valueListenable: stageNotifier,
                builder: (BuildContext c, String value, Widget? child) =>
                    Text(value),
              ),
              const SizedBox(height: 10),
              ValueListenableBuilder<double>(
                valueListenable: fractionNotifier,
                builder: (BuildContext c, double value, Widget? child) =>
                    Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    LinearProgressIndicator(value: value > 0 ? value : null),
                    const SizedBox(height: 6),
                    Text('${(value * 100).round()}%'),
                  ],
                ),
              ),
              const SizedBox(height: 12),
              Text(
                'File: ${outputPath.split('/').last}',
                style: const TextStyle(fontSize: 11, color: Colors.white54),
              ),
            ],
          ),
          actions: <Widget>[
            TextButton(
              onPressed: () => unawaited(MediaCodecChannel.cancelExport()),
              child: const Text('Cancel export'),
            ),
          ],
        );
      },
    ));

    void closeExportDialog() {
      final BuildContext? dialogContext = exportDialogContext;
      if (dialogContext != null && Navigator.of(dialogContext).canPop()) {
        Navigator.of(dialogContext).pop();
      }
    }

    await Future<void>.delayed(const Duration(milliseconds: 60));
    try {
      final Map<String, dynamic> result = await MediaCodecChannel.exportProject(
        projectPath: _project.projectPath,
        outputPath: outputPath,
        tier: tier == DeviceTier.low ? 0 : 1,
      );
      await _progressSubscription?.cancel();
      if (!mounted) return;
      closeExportDialog();
      setState(() => renderStatus =
          'Exported: ${result['bytesWritten'] ?? ''} bytes in ${outputPath.split('/').last}');
      fractionNotifier.dispose();
      stageNotifier.dispose();
    } on PlatformException catch (e) {
      await _progressSubscription?.cancel();
      if (!mounted) return;
      closeExportDialog();
      fractionNotifier.dispose();
      stageNotifier.dispose();
      if (e.code == 'EXPORT_CANCELLED') {
        setState(() => renderStatus = 'Export cancelled');
      } else {
        _showError(
            'Export failed (${e.code}): ${e.message ?? 'unknown native error'}');
      }
    } catch (e) {
      await _progressSubscription?.cancel();
      if (!mounted) return;
      closeExportDialog();
      fractionNotifier.dispose();
      stageNotifier.dispose();
      _showError('Export failed: $e');
    }
  }

  CustomPainter _painterFor(String tool, {required bool background}) {
    final double duration = _timelineDuration;
    final double phase = easingPreset.eval(duration > 0
        ? (playheadSec / duration).clamp(0.0, 1.0).toDouble()
        : 0.0);
    switch (tool) {
      case 'Image-to-Motion':
        return PuppeteerMeshPainter(
            preset: preset, intensity: intensity, phase: phase);
      case 'Smart Roto':
        return SmartRotoPainter(
          effect: rotoEffect,
          feather: rotoFeather,
          showBackground: background,
          lowEnd: tier == DeviceTier.low,
        );
      case 'AI Voice & Dub':
        return VoiceStudioPainter(tone: voiceTone, lipSyncEnabled: lipSyncOn);
      case 'Outpaint':
        return OutpaintPreviewPainter(
            mode: outpaintMode, showBackground: background);
      default:
        return FoleyTimelinePainter(selectedFoley: foleyType);
    }
  }

  String _labelFor(String tool) {
    switch (tool) {
      case 'Image-to-Motion':
        return 'Puppeteer: ${preset.name} | ${easingPreset.label}';
      case 'Smart Roto':
        return 'Roto: ${rotoEffect.name} (Feather ${(rotoFeather * 100).round()}%)';
      case 'AI Voice & Dub':
        return 'Voice: ${voiceTone.name} | Lip-Sync: ${lipSyncOn ? "ON" : "OFF"}';
      case 'Outpaint':
        return 'Outpaint: ${outpaintMode.name}';
      default:
        return 'AI Foley: ${foleyType.name} (${_timelineDuration.toStringAsFixed(1)}s)';
    }
  }

  Widget _buildCanvasPreview() {
    return VideoPreview(
      controller: _video,
      fallback: _painterFor(activeTool, background: true),
      overlay: _realVideo ? _painterFor(activeTool, background: false) : null,
      label: _labelFor(activeTool),
    );
  }

  @override
  Widget build(BuildContext context) {
    final DartProject project = _project.project;
    final double duration = _timelineDuration;
    return Scaffold(
      appBar: AppBar(
        title: const Text('Editor'),
        titleSpacing: 8,
        backgroundColor: const Color(0xFF161820),
        actions: [
          IconButton(
            tooltip: tier == DeviceTier.low
                ? 'Lite preview (tap for Pro)'
                : 'Pro preview (tap for Lite)',
            onPressed: _toggleTier,
            icon: Icon(
              tier == DeviceTier.low ? Icons.battery_saver : Icons.high_quality,
              color: tier == DeviceTier.low
                  ? Colors.amberAccent
                  : Colors.greenAccent,
            ),
          ),
          IconButton(
            tooltip: 'Debug log',
            onPressed: _copyDebugLog,
            icon: const Icon(
              Icons.bug_report,
              color: Colors.orangeAccent,
            ),
          ),
          TextButton(
            onPressed: () => showAiModelsSheet(context),
            child:
                const Text('AI', style: TextStyle(color: Colors.greenAccent)),
          ),
          TextButton(
            onPressed: _importVideo,
            child: const Text('Import',
                style: TextStyle(color: Colors.amberAccent)),
          ),
          TextButton(
            onPressed: _startExport,
            child: const Text('Export',
                style: TextStyle(
                    color: Color(0xFF00E5FF), fontWeight: FontWeight.bold)),
          ),
        ],
      ),
      body: Column(
        children: [
          if (renderStatus.isNotEmpty)
            Container(
              width: double.infinity,
              color: const Color(0xFF1B1E28),
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 4),
              child: Text(renderStatus,
                  style:
                      const TextStyle(fontSize: 11, color: Colors.greenAccent)),
            ),
          Expanded(
            child: Center(
              child: AspectRatio(
                aspectRatio: 16 / 9,
                child: Container(
                  margin: const EdgeInsets.all(10),
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: const Color(0xFF1B1E28),
                    borderRadius: BorderRadius.circular(12),
                    border:
                        Border.all(color: const Color(0xFF6C63FF), width: 1.5),
                  ),
                  child: Stack(
                    fit: StackFit.expand,
                    children: <Widget>[
                      _buildCanvasPreview(),
                      const Positioned(
                        top: 8,
                        left: 8,
                        child: Chip(
                          label: Text('AI FX: Coming soon',
                              style: TextStyle(fontSize: 10)),
                          visualDensity: VisualDensity.compact,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
          ProjectTimeline(
            project: project,
            playheadSec: playheadSec,
            selectedClipId: _selectedClipId,
            onSeek: (double sec) {
              setState(() => playheadSec = sec.clamp(0.0, duration).toDouble());
              unawaited(_syncPreviewToPlayhead());
            },
            onSelectClip: (String clipId) {
              setState(() => _selectedClipId = clipId);
            },
            onTrim:
                (String clipId, double newIn, double newOut, double newStart) {
              unawaited(_runOp(
                () => _project.trimClip(clipId,
                    newIn: newIn, newOut: newOut, newStart: newStart),
                'Clip trimmed',
              ));
            },
          ),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
            color: const Color(0xFF161820),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Wrap(
                  spacing: 4,
                  runSpacing: 2,
                  alignment: WrapAlignment.spaceBetween,
                  children: <Widget>[
                    TextButton(
                      onPressed: _project.canUndo
                          ? () =>
                              unawaited(_runOp(() => _project.undo(), 'Undone'))
                          : null,
                      child: const Text('Undo'),
                    ),
                    TextButton(
                      onPressed: _project.canRedo
                          ? () =>
                              unawaited(_runOp(() => _project.redo(), 'Redone'))
                          : null,
                      child: const Text('Redo'),
                    ),
                    TextButton(
                      onPressed: () {
                        final DartClip? clip = _selectedOrCurrentClip();
                        if (clip == null) {
                          _showError('Select a clip to split.');
                          return;
                        }
                        unawaited(_runOp(
                            () => _project.splitClipAt(clip.id, playheadSec),
                            'Clip split'));
                      },
                      child: const Text('Split'),
                    ),
                    TextButton(
                      onPressed: () {
                        final DartClip? clip = _selectedOrCurrentClip();
                        if (clip == null) {
                          _showError('Select a clip to move left.');
                          return;
                        }
                        unawaited(_runOp(() => _project.moveClipBy(clip.id, -1),
                            'Clip moved left'));
                      },
                      child: const Text('Move left'),
                    ),
                    TextButton(
                      onPressed: () {
                        final DartClip? clip = _selectedOrCurrentClip();
                        if (clip == null) {
                          _showError('Select a clip to move right.');
                          return;
                        }
                        unawaited(_runOp(() => _project.moveClipBy(clip.id, 1),
                            'Clip moved right'));
                      },
                      child: const Text('Move right'),
                    ),
                    TextButton(
                      onPressed: () {
                        final DartClip? clip = _selectedOrCurrentClip();
                        if (clip == null) {
                          _showError('Select a clip to delete.');
                          return;
                        }
                        unawaited(_runOp(
                            () => _project.rippleDeleteClip(clip.id),
                            'Clip deleted (ripple)'));
                      },
                      child: const Text('Delete'),
                    ),
                    TextButton(
                      onPressed: () => unawaited(
                          _runOp(() => _project.save(), 'Project saved')),
                      child: const Text('Save'),
                    ),
                  ],
                ),
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    TextButton(
                      onPressed: _togglePlay,
                      child: Text(isPlaying ? 'Pause' : 'Play',
                          style: const TextStyle(color: Colors.greenAccent)),
                    ),
                    Text(
                        '${playheadSec.toStringAsFixed(1)}s | KF:${project.totalKeyframes}',
                        style: const TextStyle(
                            fontSize: 11, color: Colors.white70)),
                    TextButton(
                      onPressed: () => showCurveEditorSheet(
                        context,
                        easingPreset,
                        (e) => setState(() => easingPreset = e),
                      ),
                      child: const Text('Curve'),
                    ),
                    TextButton(
                      onPressed: _addKeyframe,
                      child: const Text('+ KF'),
                    ),
                  ],
                ),
                SizedBox(
                  height: 28,
                  child: Slider(
                    value: playheadSec.clamp(0.0, duration),
                    min: 0.0,
                    max: duration > 0 ? duration : 1.0,
                    onChangeStart: (_) => _scrubbing = true,
                    onChanged: (v) => setState(() => playheadSec = v),
                    onChangeEnd: (v) {
                      _scrubbing = false;
                      setState(() =>
                          playheadSec = v.clamp(0.0, duration).toDouble());
                      unawaited(_syncPreviewToPlayhead());
                    },
                  ),
                ),
                const Text(
                  'AI tools — Coming soon (preview only)',
                  style: TextStyle(fontSize: 11, color: Colors.white54),
                ),
                if (activeTool == 'Image-to-Motion')
                  SingleChildScrollView(
                    scrollDirection: Axis.horizontal,
                    child: Row(
                      children: MotionPreset.values
                          .map((p) => Padding(
                                padding: const EdgeInsets.only(right: 6),
                                child: ChoiceChip(
                                  label: Text(p.name),
                                  selected: preset == p,
                                  onSelected: (_) => setState(() => preset = p),
                                ),
                              ))
                          .toList(),
                    ),
                  ),
                if (activeTool == 'Smart Roto')
                  SingleChildScrollView(
                    scrollDirection: Axis.horizontal,
                    child: Row(
                      children: RotoEffect.values
                          .map((e) => Padding(
                                padding: const EdgeInsets.only(right: 6),
                                child: ChoiceChip(
                                  label: Text(e.name),
                                  selected: rotoEffect == e,
                                  onSelected: (_) =>
                                      setState(() => rotoEffect = e),
                                ),
                              ))
                          .toList(),
                    ),
                  ),
                if (activeTool == 'AI Voice & Dub')
                  SingleChildScrollView(
                    scrollDirection: Axis.horizontal,
                    child: Row(
                      children: [
                        ...VoiceTone.values.map((t) => Padding(
                              padding: const EdgeInsets.only(right: 6),
                              child: ChoiceChip(
                                label: Text(t.name),
                                selected: voiceTone == t,
                                onSelected: (_) =>
                                    setState(() => voiceTone = t),
                              ),
                            )),
                        FilterChip(
                          label: const Text('Lip-Sync'),
                          selected: lipSyncOn,
                          onSelected: (v) => setState(() => lipSyncOn = v),
                        ),
                      ],
                    ),
                  ),
                if (activeTool == 'Outpaint')
                  SingleChildScrollView(
                    scrollDirection: Axis.horizontal,
                    child: Row(
                      children: OutpaintMode.values
                          .map((m) => Padding(
                                padding: const EdgeInsets.only(right: 6),
                                child: ChoiceChip(
                                  label: Text(m.name),
                                  selected: outpaintMode == m,
                                  onSelected: (_) =>
                                      setState(() => outpaintMode = m),
                                ),
                              ))
                          .toList(),
                    ),
                  ),
                if (activeTool == 'AI Foley')
                  SingleChildScrollView(
                    scrollDirection: Axis.horizontal,
                    child: Row(
                      children: FoleyType.values
                          .map((f) => Padding(
                                padding: const EdgeInsets.only(right: 6),
                                child: ChoiceChip(
                                  label: Text(f.name),
                                  selected: foleyType == f,
                                  onSelected: (_) =>
                                      setState(() => foleyType = f),
                                ),
                              ))
                          .toList(),
                    ),
                  ),
                const SizedBox(height: 4),
                SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  child: Row(
                    children: proTools
                        .map((tool) => Padding(
                              padding: const EdgeInsets.only(right: 8),
                              child: ElevatedButton(
                                onPressed: () => setState(() {
                                  activeTool = tool;
                                  renderStatus =
                                      'Coming soon: $tool is a preview only';
                                }),
                                child: Text(tool),
                              ),
                            ))
                        .toList(),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
