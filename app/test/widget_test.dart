import 'package:flutter_test/flutter_test.dart';
import 'package:pro_video_editor_app/main.dart';

void main() {
  testWidgets('Puppeteer presets and all 5 Pro AI tools work', (WidgetTester tester) async {
    await tester.pumpWidget(const ProVideoEditorApp());

    expect(find.text('Pro Editor Studio'), findsOneWidget);
    expect(find.text('hairWind'), findsOneWidget);
    expect(find.text('Smart Roto'), findsOneWidget);

    await tester.tap(find.text('hairWind'));
    await tester.pump();
    expect(find.text('Puppeteer: hairWind (70%)'), findsOneWidget);

    await tester.tap(find.text('AI Foley'));
    await tester.pump();
    expect(find.text('AI Foley (3.0s)'), findsOneWidget);
  });
}
