import 'package:flutter_test/flutter_test.dart';
import 'package:pro_video_editor_app/main.dart';

void main() {
  testWidgets('Puppeteer and Smart Roto tools work', (WidgetTester tester) async {
    await tester.pumpWidget(const ProVideoEditorApp());

    expect(find.text('Pro Editor Studio'), findsOneWidget);

    await tester.ensureVisible(find.text('hairWind'));
    await tester.tap(find.text('hairWind'));
    await tester.pump();
    expect(find.text('Puppeteer: hairWind (70%)'), findsOneWidget);

    await tester.ensureVisible(find.text('Smart Roto'));
    await tester.tap(find.text('Smart Roto'));
    await tester.pump();
    expect(find.text('Roto: glow (Feather 30%)'), findsOneWidget);

    await tester.ensureVisible(find.text('motionTrail'));
    await tester.tap(find.text('motionTrail'));
    await tester.pump();
    expect(find.text('Roto: motionTrail (Feather 30%)'), findsOneWidget);
  });
}
