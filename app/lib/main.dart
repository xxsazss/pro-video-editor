import 'package:flutter/material.dart';
import 'puppeteer_panel.dart';
import 'roto_panel.dart';
import 'voice_panel.dart';
import 'outpaint_foley_panel.dart';
import 'timeline_widget.dart';
import 'native_bridge.dart';
import 'render_pipeline.dart';
import 'ai_models.dart';
import 'curve_editor.dart';

void main() => runApp(const ProVideoEditorApp());

class ProVideoEditorApp extends StatelessWidget {
  const ProVideoEditorApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Pro Video Editor',
      debugShowCheckedModeBanner: false,
      theme: ThemeData.dark().copyWith(
        scaffoldBackgroundColor: const Color(0xFF0E0F13),
        colorScheme: const ColorScheme.dark(primary: Color(0xFF6C63FF)),
      ),
      home: const EditorScreen(),
    );
  }
}

class EditorScreen extends StatefulWidget {
  const EditorScreen({super.key});

  @override
  State<EditorScreen> createState() => _EditorScreenState();
}

class _EditorScreenState extends State<EditorScreen> with SingleTickerProviderStateMixin {
  late final AnimationController _ticker;
  bool isPlaying = false;
  bool isVertical = false;
  double clipDuration = 3.0;
  double playheadSec = 1.2;
  String? importedClipPath;
  String renderStatus = '';
  final List<double> keyframes = [0.5, 1.5, 2.5];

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

  @override
  void initState() {
    super.initState();
    _ticker = AnimationController(vsync: this, duration: const Duration(seconds: 3))
      ..addListener(() {
        if (isPlaying) {
          setState(() => playheadSec = _ticker.value * clipDuration);
        }
      });
  }

  @override
  void dispose() {
    _ticker.dispose();
    super.dispose();
  }

  void _togglePlay() {
    setState(() {
      isPlaying = !isPlaying;
      if (isPlaying) {
        _ticker.repeat();
      } else {
        _ticker.stop();
      }
    });
  }

  void _importSampleClip() {
    setState(() {
      importedClipPath = '/storage/emulated/0/Movies/raw_clip.mp4';
      renderStatus = 'Loaded: raw_clip.mp4';
    });
  }

  void _openExportSheet() {
    final valid = NativeCoreBridge.isValidSegment(0.0, clipDuration);
    final clip = MediaClip(
      path: importedClipPath ?? '/storage/emulated/0/Movies/raw_clip.mp4',
      startSec: 0.0,
      durationSec: clipDuration,
      isVertical: isVertical,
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
            Text('Segment: ${clipDuration.toStringAsFixed(1)}s | Keyframes: ${keyframes.length}'),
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

  Widget _buildCanvasPreview() {
    if (activeTool == 'Image-to-Motion') {
      final rawPhase = (playheadSec / clipDuration).clamp(0.0, 1.0);
      return CustomPaint(
        painter: PuppeteerMeshPainter(
          preset: preset,
          intensity: intensity,
          phase: easingPreset.eval(rawPhase),
        ),
        child: Align(
          alignment: Alignment.bottomCenter,
          child: Text('Puppeteer: ${preset.name} | ${easingPreset.label}',
              style: const TextStyle(fontSize: 12, color: Colors.white70)),
        ),
      );
    }
    if (activeTool == 'Smart Roto') {
      return CustomPaint(
        painter: SmartRotoPainter(effect: rotoEffect, feather: rotoFeather),
        child: Align(
          alignment: Alignment.bottomCenter,
          child: Text('Roto: ${rotoEffect.name} (Feather ${(rotoFeather * 100).round()}%)',
              style: const TextStyle(fontSize: 12, color: Colors.white70)),
        ),
      );
    }
    if (activeTool == 'AI Voice & Dub') {
      return CustomPaint(
        painter: VoiceStudioPainter(tone: voiceTone, lipSyncEnabled: lipSyncOn),
        child: Align(
          alignment: Alignment.bottomCenter,
          child: Text('Voice: ${voiceTone.name} | Lip-Sync: ${lipSyncOn ? "ON" : "OFF"}',
              style: const TextStyle(fontSize: 12, color: Colors.white70)),
        ),
      );
    }
    if (activeTool == 'Outpaint') {
      return CustomPaint(
        painter: OutpaintPreviewPainter(mode: outpaintMode),
        child: Align(
          alignment: Alignment.bottomCenter,
          child: Text('Outpaint: ${outpaintMode.name}',
              style: const TextStyle(fontSize: 12, color: Colors.white70)),
        ),
      );
    }
    return CustomPaint(
      painter: FoleyTimelinePainter(selectedFoley: foleyType),
      child: Align(
        alignment: Alignment.bottomCenter,
        child: Text('AI Foley: ${foleyType.name} (${clipDuration.toStringAsFixed(1)}s)',
            style: const TextStyle(fontSize: 12, color: Colors.white70)),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Editor'),
        backgroundColor: const Color(0xFF161820),
        actions: [
          TextButton(
            onPressed: () => showAiModelsSheet(context),
            child: const Text('AI', style: TextStyle(color: Colors.greenAccent)),
          ),
          TextButton(
            onPressed: _importSampleClip,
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
                      onPressed: () => setState(() => keyframes.add(playheadSec)),
                      child: const Text('+ KF'),
                    ),
                  ],
                ),
                SizedBox(
                  height: 28,
                  child: Slider(
                    value: playheadSec.clamp(0.0, clipDuration),
                    min: 0.0,
                    max: clipDuration,
                    onChanged: (v) => setState(() => playheadSec = v),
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
