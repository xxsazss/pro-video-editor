import 'package:flutter_test/flutter_test.dart';
import 'package:pro_video_editor_app/main.dart';

void main() {
  testWidgets('Multi-track timeline and Keyframe button work', (WidgetTester tester) async {
    await tester.pumpWidget(const ProVideoEditorApp());

    expect(find.text('Video'), findsOneWidget);
    expect(find.text('AI FX'), findsOneWidget);
    expect(find.text('Audio'), findsOneWidget);
    expect(find.text('KF: 3'), findsOneWidget);

    await tester.tap(find.text('+ Keyframe'));
    await tester.pump();
    expect(find.text('KF: 4'), findsOneWidget);

    await tester.ensureVisible(find.text('Outpaint'));
    await tester.tap(find.text('Outpaint'));
    await tester.pump();
    expect(find.text('Outpaint: mirrorFill'), findsOneWidget);
  });
}
