import 'package:flutter_test/flutter_test.dart';
import 'package:pro_video_editor_app/main.dart';

void main() {
  testWidgets('Puppeteer, Voice Studio, and Smart Roto work', (WidgetTester tester) async {
    await tester.pumpWidget(const ProVideoEditorApp());

    await tester.ensureVisible(find.text('hairWind'));
    await tester.tap(find.text('hairWind'));
    await tester.pump();
    expect(find.text('Puppeteer: hairWind (70%)'), findsOneWidget);

    await tester.ensureVisible(find.text('AI Voice & Dub'));
    await tester.tap(find.text('AI Voice & Dub'));
    await tester.pump();
    expect(find.text('Voice: radioWarm | Lip-Sync: ON'), findsOneWidget);

    await tester.ensureVisible(find.text('studioCrisp'));
    await tester.tap(find.text('studioCrisp'));
    await tester.pump();
    expect(find.text('Voice: studioCrisp | Lip-Sync: ON'), findsOneWidget);

    await tester.ensureVisible(find.text('Smart Roto'));
    await tester.tap(find.text('Smart Roto'));
    await tester.pump();
    expect(find.text('Roto: glow (Feather 30%)'), findsOneWidget);
  });
}
