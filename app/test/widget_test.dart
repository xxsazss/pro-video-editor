import 'package:flutter_test/flutter_test.dart';
import 'package:pro_video_editor_app/main.dart';

void main() {
  testWidgets('Editor loads timeline and 5 Pro AI tools', (WidgetTester tester) async {
    await tester.pumpWidget(const ProVideoEditorApp());

    expect(find.text('Pro Editor Studio'), findsOneWidget);
    expect(find.text('Image-to-Motion'), findsOneWidget);
    expect(find.text('AI Voice & Dub'), findsOneWidget);
    expect(find.text('Outpaint'), findsOneWidget);
    expect(find.text('AI Foley'), findsOneWidget);
    expect(find.text('Smart Roto'), findsOneWidget);

    await tester.tap(find.text('Image-to-Motion'));
    await tester.pump();
    expect(find.text('Image-to-Motion (3.0s)'), findsOneWidget);
  });
}
