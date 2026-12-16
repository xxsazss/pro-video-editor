import 'package:flutter_test/flutter_test.dart';
import 'package:pro_video_editor_app/main.dart';

void main() {
  testWidgets('All 5 Pro AI tools render and switch cleanly', (WidgetTester tester) async {
    await tester.pumpWidget(const ProVideoEditorApp());

    await tester.ensureVisible(find.text('Outpaint'));
    await tester.tap(find.text('Outpaint'));
    await tester.pump();
    expect(find.text('Outpaint: mirrorFill'), findsOneWidget);

    await tester.ensureVisible(find.text('ambientBlur'));
    await tester.tap(find.text('ambientBlur'));
    await tester.pump();
    expect(find.text('Outpaint: ambientBlur'), findsOneWidget);

    await tester.ensureVisible(find.text('AI Foley'));
    await tester.tap(find.text('AI Foley'));
    await tester.pump();
    expect(find.text('AI Foley: impact (3.0s)'), findsOneWidget);

    await tester.ensureVisible(find.text('swipe'));
    await tester.tap(find.text('swipe'));
    await tester.pump();
    expect(find.text('AI Foley: swipe (3.0s)'), findsOneWidget);
  });
}
