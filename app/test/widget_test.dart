import 'package:flutter_test/flutter_test.dart';
import 'package:pro_video_editor_app/main.dart';

void main() {
  testWidgets('Play/Pause and Bezier Curve Editor work', (WidgetTester tester) async {
    await tester.pumpWidget(const ProVideoEditorApp());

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
  });
}
