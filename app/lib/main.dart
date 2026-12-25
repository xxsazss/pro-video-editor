import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'puppeteer_panel.dart';
import 'roto_panel.dart';
import 'voice_panel.dart';
import 'outpaint_foley_panel.dart';
import 'timeline_widget.dart';
import 'native_bridge.dart';
import 'render_pipeline.dart';
import 'ai_models.dart';
import 'curve_editor.dart';
import 'video_preview.dart';

void main() => runApp(const ProVideoEditorApp());

class ProVideoEditorApp extends StatelessWidget {
  const ProVideoEditorApp({super.key, this.videoController});

  /// Injected by widget tests so playback can be exercised without a plugin.
  final VideoPreviewController? videoController;

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Pro Video Editor',
      debugShowCheckedModeBanner: false,
      theme: ThemeData.dark().copyWith(
        scaffoldBackgroundColor: const Color(0xFF0E0F13),
        colorScheme: const ColorScheme.dark(primary: Color(0xFF6C63FF)),
      ),
      home: EditorScreen(videoController: videoController),
    );
  }
}

class EditorScreen extends StatefulWidget {
  const EditorScreen({super.key, this.videoController});

  /// Injected by widget tests. When null the screen owns a real controller.
  final VideoPreviewController? videoController;

  @override
  State<EditorScreen> createState() => _EditorScreenState();
}

class _EditorScreenState extends State<EditorScreen> with SingleTickerProviderStateMixin {
  late final AnimationController _ticker;
  late final VideoPreviewController _video;
  bool _ownsVideo = false;
  bool _scrubbing = false;

  bool isPlaying = false;
  bool isVertical = false;
  double clipDuration = 3.0;
  double playheadSec = 0.0;
  String renderStatus = '';
  List<double> keyframes = <double>[0.5, 1.5, 2.5];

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

  @override
  void initState() {
    super.initState();
    tier = detectDeviceTier(widthDp: screenWidthDp());
    _video = widget.videoController ?? VideoPreviewController(tier: tier);
    _ownsVideo = widget.videoController == null;
    _video.addListener(_onVideoTick);
    _ticker = AnimationController(
      vsync: this,
      duration: Duration(milliseconds: (clipDuration * 1000).round()),
    )..addListener(() {
        if (isPlaying && !_realVideo && !_scrubbing) {
          setState(() => playheadSec = (_ticker.value * clipDuration).clamp(0.0, clipDuration));
        }
      });
    // Show the bundled clip right away so the preview is never empty.
    _video.load(kSampleAsset);
  }

  @override
  void dispose() {
    _ticker.dispose();
    _video.removeListener(_onVideoTick);
    if (_ownsVideo) _video.dispose();
    super.dispose();
  }

  void _onVideoTick() {
    if (!mounted) return;
    setState(() {
      isPlaying = _video.isPlaying;
      if (_video.durationSec > 0) {
        clipDuration = _video.durationSec;
        _ticker.duration = Duration(milliseconds: (clipDuration * 1000).round());
      }
      if (!_scrubbing) {
        playheadSec = _video.positionSec.clamp(0.0, clipDuration);
      }
    });
  }

  void _togglePlay() {
    if (_realVideo) {
      _video.togglePlay();
      return;
    }
    setState(() {
      isPlaying = !isPlaying;
      if (isPlaying) {
        final double t = clipDuration > 0 ? (playheadSec / clipDuration).clamp(0.0, 0.999) : 0.0;
        _ticker.forward(from: t);
      } else {
        _ticker.stop();
      }
    });
  }

  Future<void> _importVideo() async {
    String? picked;
    try {
      final XFile? file = await ImagePicker().pickVideo(source: ImageSource.gallery);
      picked = file?.path;
    } catch (_) {
      // Picker unavailable (widget tests / desktop): fall back to the bundle.
      picked = null;
    }
    final String source = picked ?? kSampleAsset;
    await _video.load(source);
    if (!mounted) return;
    setState(() => renderStatus = 'Loaded: ${source.split('/').last}');
  }

  void _toggleTier() {
    setState(() {
      tier = tier == DeviceTier.low ? DeviceTier.high : DeviceTier.low;
      _video.tier = tier;
    });
  }

  void _addKeyframe() {
    setState(() {
      final double t = playheadSec;
      keyframes.removeWhere((double k) => (k - t).abs() < 0.05);
      keyframes.add(t);
      keyframes.sort();
    });
  }

  void _openExportSheet() {
    // The core rule: pro effects run on a 0.5s-5.0s selection, so the export
    // never exceeds the native limit even for long imported clips.
    final double segment = clipDuration.clamp(0.5, 5.0);
    final valid = NativeCoreBridge.isValidSegment(0.0, segment);
    final clip = MediaClip(
      path: _video.source ?? '/storage/emulated/0/Movies/raw_clip.mp4',
      startSec: 0.0,
      durationSec: segment,
      isVertical: isVertical,
      hasAudio: true,
    );
    final cmd = RenderPipeline.buildCommand(
      clip: clip,
      activeTool: activeTool,
      outputPath: '/storage/emulated/0/Movies/pro_export.mp4',
    );

    showModalBottomSheet(
      context: context,
      backgroundColor: const Color(0xFF161820),
      builder: (_) => Padding(
        padding: const EdgeInsets.all(18),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text('Export Selection Clip',
                style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
            const SizedBox(height: 8),
            Text('Tool: $activeTool | Curve: ${easingPreset.label}'),
            Text('Clip: ${clipDuration.toStringAsFixed(1)}s | Segment: ${segment.toStringAsFixed(1)}s | Keyframes: ${keyframes.length}'),
            Text('Core Check: ${valid ? "READY (Native Fast Slice)" : "INVALID"}'),
            const SizedBox(height: 6),
            Text('Pipeline: ffmpeg ${cmd.take(6).join(" ")} ...',
                style: const TextStyle(fontSize: 11, color: Colors.white54)),
            const SizedBox(height: 12),
            SizedBox(
              width: double.infinity,
              child: ElevatedButton(
                onPressed: () {
                  setState(() => renderStatus = 'Queued: pro_export.mp4');
                  Navigator.pop(context);
                },
                child: const Text('Start Render'),
              ),
            ),
          ],
        ),
      ),
    );
  }

  CustomPainter _painterFor(String tool, {required bool background}) {
    final double phase = easingPreset.eval((playheadSec / clipDuration).clamp(0.0, 1.0));
    switch (tool) {
      case 'Image-to-Motion':
        return PuppeteerMeshPainter(preset: preset, intensity: intensity, phase: phase);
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
        return OutpaintPreviewPainter(mode: outpaintMode, showBackground: background);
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
        return 'AI Foley: ${foleyType.name} (${clipDuration.toStringAsFixed(1)}s)';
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
    return Scaffold(
      appBar: AppBar(
        title: const Text('Editor'),
        titleSpacing: 8,
        backgroundColor: const Color(0xFF161820),
        actions: [
          IconButton(
            tooltip: tier == DeviceTier.low ? 'Lite preview (tap for Pro)' : 'Pro preview (tap for Lite)',
            onPressed: _toggleTier,
            icon: Icon(
              tier == DeviceTier.low ? Icons.battery_saver : Icons.high_quality,
              color: tier == DeviceTier.low ? Colors.amberAccent : Colors.greenAccent,
            ),
          ),
          TextButton(
            onPressed: () => showAiModelsSheet(context),
            child: const Text('AI', style: TextStyle(color: Colors.greenAccent)),
          ),
          TextButton(
            onPressed: _importVideo,
            child: const Text('Import', style: TextStyle(color: Colors.amberAccent)),
          ),
          TextButton(
            onPressed: () => setState(() => isVertical = !isVertical),
            child: Text(isVertical ? '9:16' : '16:9',
                style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold)),
          ),
          TextButton(
            onPressed: _openExportSheet,
            child: const Text('Export',
                style: TextStyle(color: Color(0xFF00E5FF), fontWeight: FontWeight.bold)),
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
              child: Text(renderStatus, style: const TextStyle(fontSize: 11, color: Colors.greenAccent)),
            ),
          Expanded(
            child: Center(
              child: AspectRatio(
                aspectRatio: isVertical ? 9 / 16 : 16 / 9,
                child: Container(
                  margin: const EdgeInsets.all(10),
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: const Color(0xFF1B1E28),
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: const Color(0xFF6C63FF), width: 1.5),
                  ),
                  child: _buildCanvasPreview(),
                ),
              ),
            ),
          ),
          MultiTrackTimeline(
            playheadSec: playheadSec,
            maxDurationSec: clipDuration,
            keyframes: keyframes,
            onSeek: (double sec) {
              setState(() => playheadSec = sec);
              if (_realVideo) _video.seek(sec);
            },
          ),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
            color: const Color(0xFF161820),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    TextButton(
                      onPressed: _togglePlay,
                      child: Text(isPlaying ? 'Pause' : 'Play',
                          style: const TextStyle(color: Colors.greenAccent)),
                    ),
                    Text('${playheadSec.toStringAsFixed(1)}s | KF:${keyframes.length}',
                        style: const TextStyle(fontSize: 11, color: Colors.white70)),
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
                    value: playheadSec.clamp(0.0, clipDuration),
                    min: 0.0,
                    max: clipDuration > 0 ? clipDuration : 1.0,
                    onChangeStart: (_) => _scrubbing = true,
                    onChanged: (v) => setState(() => playheadSec = v),
                    onChangeEnd: (v) {
                      _scrubbing = false;
                      setState(() => playheadSec = v);
                      if (_realVideo) _video.seek(v);
                    },
                  ),
                ),
                if (activeTool == 'Image-to-Motion')
                  SingleChildScrollView(
                    scrollDirection: Axis.horizontal,
                    child: Row(
                      children: MotionPreset.values.map((p) => Padding(
                        padding: const EdgeInsets.only(right: 6),
                        child: ChoiceChip(
                          label: Text(p.name),
                          selected: preset == p,
                          onSelected: (_) => setState(() => preset = p),
                        ),
                      )).toList(),
                    ),
                  ),
                if (activeTool == 'Smart Roto')
                  SingleChildScrollView(
                    scrollDirection: Axis.horizontal,
                    child: Row(
                      children: RotoEffect.values.map((e) => Padding(
                        padding: const EdgeInsets.only(right: 6),
                        child: ChoiceChip(
                          label: Text(e.name),
                          selected: rotoEffect == e,
                          onSelected: (_) => setState(() => rotoEffect = e),
                        ),
                      )).toList(),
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
                            onSelected: (_) => setState(() => voiceTone = t),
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
                      children: OutpaintMode.values.map((m) => Padding(
                        padding: const EdgeInsets.only(right: 6),
                        child: ChoiceChip(
                          label: Text(m.name),
                          selected: outpaintMode == m,
                          onSelected: (_) => setState(() => outpaintMode = m),
                        ),
                      )).toList(),
                    ),
                  ),
                if (activeTool == 'AI Foley')
                  SingleChildScrollView(
                    scrollDirection: Axis.horizontal,
                    child: Row(
                      children: FoleyType.values.map((f) => Padding(
                        padding: const EdgeInsets.only(right: 6),
                        child: ChoiceChip(
                          label: Text(f.name),
                          selected: foleyType == f,
                          onSelected: (_) => setState(() => foleyType = f),
                        ),
                      )).toList(),
                    ),
                  ),
                const SizedBox(height: 4),
                SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  child: Row(
                    children: proTools.map((tool) => Padding(
                      padding: const EdgeInsets.only(right: 8),
                      child: ElevatedButton(
                        onPressed: () => setState(() => activeTool = tool),
                        child: Text(tool),
                      ),
                    )).toList(),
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
