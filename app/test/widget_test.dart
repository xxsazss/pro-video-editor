import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pro_video_editor_app/curve_editor.dart';
import 'package:pro_video_editor_app/main.dart';
import 'package:pro_video_editor_app/render_pipeline.dart';
import 'package:pro_video_editor_app/timeline_widget.dart';
import 'package:pro_video_editor_app/video_preview.dart';
import 'package:pro_video_editor_app/project_controller.dart';

/// Deterministic playback backend: no platform channels involved.
class _FakeEngine implements PreviewEngine {
  bool _ready = false;
  bool _playing = false;
  Duration _position = Duration.zero;
  Duration _duration = const Duration(seconds: 3);
  final List<VoidCallback> _listeners = <VoidCallback>[];

  @override
  Future<void> load(String source) async => _ready = true;

  @override
  Future<void> play() async {
    _playing = true;
    _notify();
  }

  @override
  Future<void> pause() async {
    _playing = false;
    _notify();
  }

  @override
  Future<void> seek(Duration position) async {
    _position = position;
    _notify();
  }

  @override
  Future<void> dispose() async => _ready = false;

  @override
  Widget buildView() => const ColoredBox(color: Colors.black);

  @override
  Duration get position => _position;

  @override
  Duration get duration => _duration;

  @override
  double get aspectRatio => 16 / 9;

  @override
  bool get isInitialized => _ready;

  @override
  bool get isPlaying => _playing;

  @override
  String? get error => null;

  @override
  void addListener(VoidCallback listener) => _listeners.add(listener);

  @override
  void removeListener(VoidCallback listener) => _listeners.remove(listener);

  void _notify() {
    for (final VoidCallback l in List<VoidCallback>.of(_listeners)) {
      l();
    }
  }

  /// Simulates a playback tick from the decoder.
  void tick(double seconds) {
    _position = Duration(microseconds: (seconds * 1e6).round());
    _notify();
  }
}

/// Simulates a device with no video plugin available.
class _FailingEngine extends _FakeEngine {
  @override
  Future<void> load(String source) async =>
      throw Exception('plugin unavailable');
}

void main() {
  testWidgets('Fallback playback and Bezier Curve Editor work',
      (WidgetTester tester) async {
    final VideoPreviewController controller =
        VideoPreviewController(engine: _FailingEngine());

    await tester.pumpWidget(ProVideoEditorApp(videoController: controller));
    await tester.pumpAndSettle();

    // No plugin -> painted fallback, and the editor ticker drives the playhead.
    expect(controller.isReady, isFalse);
    await tester.tap(find.text('Play'));
    await tester.pump(const Duration(milliseconds: 100));
    expect(find.text('Pause'), findsOneWidget);

    await tester.tap(find.text('Pause'));
    await tester.pump();
    expect(find.text('Play'), findsOneWidget);

    await tester.tap(find.text('Curve'));
    await tester.pumpAndSettle();
    expect(find.text('Bezier Curve Editor (Ease In-Out)'), findsOneWidget);

    await tester.tap(find.text('Elastic'));
    await tester.pumpAndSettle();
    expect(find.text('Bezier Curve Editor (Elastic)'), findsOneWidget);

    await tester.pumpWidget(const SizedBox());
    controller.dispose();
  });

  testWidgets('Real video preview plays and drives the playhead',
      (WidgetTester tester) async {
    final _FakeEngine engine = _FakeEngine();
    final VideoPreviewController controller =
        VideoPreviewController(engine: engine);

    await tester.pumpWidget(ProVideoEditorApp(videoController: controller));
    await tester.pumpAndSettle();

    expect(controller.isReady, isTrue);
    expect(controller.durationSec, 3.0);

    await tester.tap(find.text('Play'));
    await tester.pump();
    expect(controller.isPlaying, isTrue);
    expect(find.text('Pause'), findsOneWidget);

    engine.tick(1.5);
    await tester.pump();
    expect(controller.positionSec, closeTo(1.5, 0.001));
    expect(find.textContaining('1.5s'), findsOneWidget);
    expect(find.textContaining('KF:'), findsOneWidget);

    await tester.tap(find.text('Pause'));
    await tester.pump();
    expect(controller.isPlaying, isFalse);
    expect(find.text('Play'), findsOneWidget);

    await tester.pumpWidget(const SizedBox());
    controller.dispose();
  });

  testWidgets('Timeline tap seeks the playhead', (WidgetTester tester) async {
    double? sought;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: ProjectTimeline(
            project: DartProject.withSampleClip(),
            playheadSec: 0,
            onSeek: (double sec) => sought = sec,
          ),
        ),
      ),
    );

    await tester.tapAt(const Offset(240, 30));
    expect(sought, isNotNull);
    expect(sought!, inInclusiveRange(0.0, 3.0));
  });

  testWidgets('Split button splits the selected clip at the playhead',
      (WidgetTester tester) async {
    final _FakeEngine engine = _FakeEngine();
    final VideoPreviewController controller =
        VideoPreviewController(engine: engine);
    final ProjectController project = ProjectController(
      storageDirectory: '${Directory.systemTemp.path}/pve_widget_split_test',
    );
    await project.init();

    await tester.pumpWidget(
      ProVideoEditorApp(
          videoController: controller, projectController: project),
    );
    await tester.pumpAndSettle();

    expect(project.project.tracks.first.clips.length, 1);
    final Rect timelineRect = tester.getRect(find.byType(ProjectTimeline));
    await tester.tapAt(Offset(
      timelineRect.left + timelineRect.width * 0.6,
      timelineRect.center.dy,
    ));
    await tester.pump();
    await tester.tap(find.text('Split'));
    await tester.pumpAndSettle();

    expect(project.project.tracks.first.clips.length, 2);
    expect(find.text('Undo'), findsOneWidget);
    await tester.tap(find.text('Undo'));
    await tester.pumpAndSettle();
    expect(project.project.tracks.first.clips.length, 1);

    await tester.pumpWidget(const SizedBox());
    controller.dispose();
    project.dispose();
  });

  test('Device tier detection covers low- and high-end phones', () {
    expect(detectDeviceTier(processorCount: 2, widthDp: 412), DeviceTier.low);
    expect(detectDeviceTier(processorCount: 8, widthDp: 320), DeviceTier.low);
    expect(detectDeviceTier(processorCount: 8, widthDp: 412), DeviceTier.high);
  });

  test('Easing presets never leave the 0..1 phase range', () {
    for (final EasingPreset preset in EasingPreset.values) {
      for (int i = 0; i <= 100; i++) {
        final double v = preset.eval(i / 100);
        expect(v, inInclusiveRange(0.0, 1.0), reason: preset.label);
      }
    }
  });

  test('Export pipeline only asks for audio when the clip has it', () {
    const MediaClip withAudio = MediaClip(
      path: 'in.mp4',
      startSec: 0,
      durationSec: 3,
      isVertical: false,
    );
    final List<String> voiced = RenderPipeline.buildCommand(
      clip: withAudio,
      activeTool: 'AI Voice & Dub',
      outputPath: 'out.mp4',
    );
    expect(voiced, contains('-af'));
    expect(voiced, contains('-c:a'));
    expect(voiced, contains('yuv420p'));

    const MediaClip silent = MediaClip(
      path: 'in.mp4',
      startSec: 0,
      durationSec: 3,
      isVertical: false,
      hasAudio: false,
    );
    final List<String> muted = RenderPipeline.buildCommand(
      clip: silent,
      activeTool: 'Outpaint',
      outputPath: 'out.mp4',
    );
    expect(muted, contains('-an'));
    expect(muted, isNot(contains('-af')));
    expect(muted, isNot(contains('-c:a')));
  });
}
