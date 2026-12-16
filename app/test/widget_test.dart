import 'package:flutter_test/flutter_test.dart';
import 'package:pro_video_editor_app/main.dart';
import 'package:pro_video_editor_app/render_pipeline.dart';

void main() {
  test('RenderPipeline builds selection-based FFmpeg commands', () {
    const clip = MediaClip(path: 'in.mp4', startSec: 1.0, durationSec: 3.0, isVertical: true);
    final cmd = RenderPipeline.buildCommand(clip: clip, activeTool: 'Outpaint', outputPath: 'out.mp4');
    expect(cmd.contains('3.00'), true);
    expect(cmd.any((s) => s.contains('boxblur')), true);
  });

  testWidgets('Import, Export, and Start Render flow works', (WidgetTester tester) async {
    await tester.pumpWidget(const ProVideoEditorApp());

    await tester.tap(find.text('Import'));
    await tester.pump();
    expect(find.text('Loaded: raw_clip.mp4'), findsOneWidget);

    await tester.tap(find.text('Export'));
    await tester.pumpAndSettle();
    expect(find.text('Export Selection Clip'), findsOneWidget);

    await tester.tap(find.text('Start Render'));
    await tester.pumpAndSettle();
    expect(find.text('Queued: pro_export.mp4'), findsOneWidget);
  });
}
