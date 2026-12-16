import 'package:flutter_test/flutter_test.dart';
import 'package:pro_video_editor_app/main.dart';

void main() {
  testWidgets('Full editor, timeline, and Export sheet work', (WidgetTester tester) async {
    await tester.pumpWidget(const ProVideoEditorApp());

    await tester.tap(find.text('+ Keyframe'));
    await tester.pump();
    expect(find.text('KF: 4'), findsOneWidget);

    await tester.tap(find.text('Export'));
    await tester.pumpAndSettle();
    expect(find.text('Export Selection Clip'), findsOneWidget);
    expect(find.text('Core Check: READY (Native Fast Slice)'), findsOneWidget);
  });
}
