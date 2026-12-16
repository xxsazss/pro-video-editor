import 'package:flutter/material.dart';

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
  String activeTool = 'Ready (Select 0.5s - 5.0s clip)';

  final List<String> proTools = const [
    'Image-to-Motion',
    'AI Voice & Dub',
    'Outpaint',
    'AI Foley',
    'Smart Roto',
  ];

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
                  margin: const EdgeInsets.all(16),
                  decoration: BoxDecoration(
                    color: const Color(0xFF1B1E28),
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: const Color(0xFF6C63FF), width: 1.5),
                  ),
                  child: Center(
                    child: Text(activeTool,
                        textAlign: TextAlign.center,
                        style: const TextStyle(fontSize: 15, color: Colors.white70)),
                  ),
                ),
              ),
            ),
          ),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
            color: const Color(0xFF161820),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('Selection Segment: ${clipDuration.toStringAsFixed(1)}s',
                    style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600)),
                Slider(
                  value: clipDuration,
                  min: 0.5,
                  max: 5.0,
                  divisions: 9,
                  onChanged: (v) => setState(() => clipDuration = v),
                ),
                SizedBox(
                  height: 46,
                  child: ListView.separated(
                    scrollDirection: Axis.horizontal,
                    itemCount: proTools.length,
                    separatorBuilder: (_, __) => const SizedBox(width: 8),
                    itemBuilder: (context, i) {
                      final tool = proTools[i];
                      return ElevatedButton(
                        onPressed: () => setState(() =>
                            activeTool = '$tool (${clipDuration.toStringAsFixed(1)}s)'),
                        child: Text(tool),
                      );
                    },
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
