import 'package:flutter/material.dart';
import 'puppeteer_panel.dart';
import 'roto_panel.dart';
import 'voice_panel.dart';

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

class _EditorScreenState extends State<EditorScreen> {
  bool isVertical = false;
  double clipDuration = 3.0;
  String activeTool = 'Image-to-Motion';
  MotionPreset preset = MotionPreset.headNod;
  double intensity = 0.7;
  RotoEffect rotoEffect = RotoEffect.glow;
  double rotoFeather = 0.3;
  VoiceTone voiceTone = VoiceTone.radioWarm;
  bool lipSyncOn = true;

  final List<String> proTools = const [
    'Image-to-Motion',
    'AI Voice & Dub',
    'Outpaint',
    'AI Foley',
    'Smart Roto',
  ];

  Widget _buildCanvasPreview() {
    if (activeTool == 'Image-to-Motion') {
      return CustomPaint(
        painter: PuppeteerMeshPainter(preset: preset, intensity: intensity, phase: 0.35),
        child: Align(
          alignment: Alignment.bottomCenter,
          child: Text(
            'Puppeteer: ${preset.name} (${(intensity * 100).round()}%)',
            style: const TextStyle(fontSize: 12, color: Colors.white70),
          ),
        ),
      );
    }
    if (activeTool == 'Smart Roto') {
      return CustomPaint(
        painter: SmartRotoPainter(effect: rotoEffect, feather: rotoFeather),
        child: Align(
          alignment: Alignment.bottomCenter,
          child: Text(
            'Roto: ${rotoEffect.name} (Feather ${(rotoFeather * 100).round()}%)',
            style: const TextStyle(fontSize: 12, color: Colors.white70),
          ),
        ),
      );
    }
    if (activeTool == 'AI Voice & Dub') {
      return CustomPaint(
        painter: VoiceStudioPainter(tone: voiceTone, lipSyncEnabled: lipSyncOn),
        child: Align(
          alignment: Alignment.bottomCenter,
          child: Text(
            'Voice: ${voiceTone.name} | Lip-Sync: ${lipSyncOn ? "ON" : "OFF"}',
            style: const TextStyle(fontSize: 12, color: Colors.white70),
          ),
        ),
      );
    }
    return Center(
      child: Text('$activeTool (${clipDuration.toStringAsFixed(1)}s)',
          style: const TextStyle(fontSize: 15, color: Colors.white70)),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Pro Editor Studio'),
        backgroundColor: const Color(0xFF161820),
        actions: [
          TextButton(
            onPressed: () => setState(() => isVertical = !isVertical),
            child: Text(isVertical ? '9:16' : '16:9',
                style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold)),
          ),
        ],
      ),
      body: Column(
        children: [
          Expanded(
            flex: 3,
            child: Center(
              child: AspectRatio(
                aspectRatio: isVertical ? 9 / 16 : 16 / 9,
                child: Container(
                  margin: const EdgeInsets.all(14),
                  padding: const EdgeInsets.all(12),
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
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
            color: const Color(0xFF161820),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (activeTool == 'Image-to-Motion') ...[
                  SingleChildScrollView(
                    scrollDirection: Axis.horizontal,
                    child: Row(
                      children: MotionPreset.values.map((p) {
                        return Padding(
                          padding: const EdgeInsets.only(right: 6),
                          child: ChoiceChip(
                            label: Text(p.name),
                            selected: preset == p,
                            onSelected: (_) => setState(() => preset = p),
                          ),
                        );
                      }).toList(),
                    ),
                  ),
                  Slider(
                    value: intensity,
                    min: 0.0,
                    max: 1.0,
                    onChanged: (v) => setState(() => intensity = v),
                  ),
                ],
                if (activeTool == 'Smart Roto') ...[
                  SingleChildScrollView(
                    scrollDirection: Axis.horizontal,
                    child: Row(
                      children: RotoEffect.values.map((e) {
                        return Padding(
                          padding: const EdgeInsets.only(right: 6),
                          child: ChoiceChip(
                            label: Text(e.name),
                            selected: rotoEffect == e,
                            onSelected: (_) => setState(() => rotoEffect = e),
                          ),
                        );
                      }).toList(),
                    ),
                  ),
                  Slider(
                    value: rotoFeather,
                    min: 0.0,
                    max: 1.0,
                    onChanged: (v) => setState(() => rotoFeather = v),
                  ),
                ],
                if (activeTool == 'AI Voice & Dub') ...[
                  SingleChildScrollView(
                    scrollDirection: Axis.horizontal,
                    child: Row(
                      children: [
                        ...VoiceTone.values.map((t) {
                          return Padding(
                            padding: const EdgeInsets.only(right: 6),
                            child: ChoiceChip(
                              label: Text(t.name),
                              selected: voiceTone == t,
                              onSelected: (_) => setState(() => voiceTone = t),
                            ),
                          );
                        }),
                        FilterChip(
                          label: const Text('Lip-Sync'),
                          selected: lipSyncOn,
                          onSelected: (v) => setState(() => lipSyncOn = v),
                        ),
                      ],
                    ),
                  ),
                ],
                Text('Selection Segment: ${clipDuration.toStringAsFixed(1)}s',
                    style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600)),
                Slider(
                  value: clipDuration,
                  min: 0.5,
                  max: 5.0,
                  divisions: 9,
                  onChanged: (v) => setState(() => clipDuration = v),
                ),
                SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  child: Row(
                    children: proTools.map((tool) {
                      return Padding(
                        padding: const EdgeInsets.only(right: 8),
                        child: ElevatedButton(
                          onPressed: () => setState(() => activeTool = tool),
                          child: Text(tool),
                        ),
                      );
                    }).toList(),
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
