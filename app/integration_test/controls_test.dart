import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:pro_video_editor_app/main.dart';
import 'package:pro_video_editor_app/project_controller.dart';
import 'package:pro_video_editor_app/timeline_widget.dart';

Future<ProjectController> freshController() async {
  late final ProjectController controller;
  await (() async {
    final Directory dir = await Directory.systemTemp.createTemp('pve_e2e_');
    controller = ProjectController(storageDirectory: dir.path);
    await controller.init();
  })();
  return controller;
}

Future<void> pumpReal(WidgetTester tester, {int rounds = 4}) async {
  for (int i = 0; i < rounds; i++) {
    await tester.runAsync(() async {
      await Future<void>.delayed(const Duration(milliseconds: 250));
    });
    await tester.pump();
  }
}

Future<bool> waitForText(
  WidgetTester tester,
  String text, {
  int rounds = 40,
}) async {
  for (int i = 0; i < rounds; i++) {
    if (find.textContaining(text).evaluate().isNotEmpty) return true;
    await pumpReal(tester, rounds: 1);
  }
  return find.textContaining(text).evaluate().isNotEmpty;
}

Future<void> launchApp(WidgetTester tester, ProjectController project) async {
  await tester.pumpWidget(ProVideoEditorApp(projectController: project));
  await pumpReal(tester, rounds: 6);
}

Future<void> unmount(WidgetTester tester, ProjectController project) async {
  await tester.pumpWidget(const SizedBox());
  project.dispose();
}

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets(
    'delete removes the clip and enables undo',
    (WidgetTester tester) async {
      final ProjectController project = await freshController();
      await launchApp(tester, project);
      await tester.tap(find.text('Delete'));
      await pumpReal(tester, rounds: 8);
      expect(find.textContaining('deleted'), findsWidgets);
      final TextButton undoButton =
          tester.widget<TextButton>(find.widgetWithText(TextButton, 'Undo'));
      expect(undoButton.onPressed, isNotNull);
      await unmount(tester, project);
    },
    timeout: const Timeout(Duration(minutes: 5)),
  );

  testWidgets(
    'undo restores the deleted clip and enables redo',
    (WidgetTester tester) async {
      final ProjectController project = await freshController();
      await launchApp(tester, project);
      await tester.tap(find.text('Delete'));
      expect(await waitForText(tester, 'deleted'), isTrue);
      await tester.tap(find.text('Undo'));
      expect(await waitForText(tester, 'Undone'), isTrue);
      final TextButton redoButton =
          tester.widget<TextButton>(find.widgetWithText(TextButton, 'Redo'));
      expect(redoButton.onPressed, isNotNull);
      expect(project.project.tracks.first.clips.length, 1);
      await unmount(tester, project);
    },
    timeout: const Timeout(Duration(minutes: 5)),
  );

  testWidgets(
    'redo reapplies the delete',
    (WidgetTester tester) async {
      final ProjectController project = await freshController();
      await launchApp(tester, project);
      await tester.tap(find.text('Delete'));
      expect(await waitForText(tester, 'deleted'), isTrue);
      await tester.tap(find.text('Undo'));
      expect(await waitForText(tester, 'Undone'), isTrue);
      await tester.tap(find.text('Redo'));
      expect(await waitForText(tester, 'Redone'), isTrue);
      expect(project.project.tracks.first.clips.length, 0);
      await unmount(tester, project);
    },
    timeout: const Timeout(Duration(minutes: 5)),
  );

  testWidgets(
    'save shows saved status',
    (WidgetTester tester) async {
      final ProjectController project = await freshController();
      await launchApp(tester, project);
      await tester.tap(find.text('Save'));
      expect(await waitForText(tester, 'Project saved'), isTrue);
      await unmount(tester, project);
    },
    timeout: const Timeout(Duration(minutes: 5)),
  );

  testWidgets(
    'play pause toggle flips the label',
    (WidgetTester tester) async {
      final ProjectController project = await freshController();
      await launchApp(tester, project);
      await tester.tap(find.widgetWithText(TextButton, 'Play'));
      expect(await waitForText(tester, 'Pause', rounds: 60), isTrue);
      await unmount(tester, project);
    },
    timeout: const Timeout(Duration(minutes: 5)),
  );

  testWidgets(
    'split at the start shows a visible error',
    (WidgetTester tester) async {
      final ProjectController project = await freshController();
      await launchApp(tester, project);
      await tester.tap(find.text('Split'));
      expect(await waitForText(tester, 'playhead'), isTrue);
      expect(find.text('Something went wrong'), findsOneWidget);
      await unmount(tester, project);
    },
    timeout: const Timeout(Duration(minutes: 5)),
  );

  testWidgets(
    'move left on a single clip shows a visible error',
    (WidgetTester tester) async {
      final ProjectController project = await freshController();
      await launchApp(tester, project);
      await tester.tap(find.text('Move left'));
      expect(await waitForText(tester, 'Something went wrong'), isTrue);
      await unmount(tester, project);
    },
    timeout: const Timeout(Duration(minutes: 5)),
  );

  testWidgets(
    'move right on a single clip shows a visible error',
    (WidgetTester tester) async {
      final ProjectController project = await freshController();
      await launchApp(tester, project);
      await tester.tap(find.text('Move right'));
      expect(await waitForText(tester, 'Something went wrong'), isTrue);
      await unmount(tester, project);
    },
    timeout: const Timeout(Duration(minutes: 5)),
  );

  testWidgets(
    'split after seeking into the clip succeeds',
    (WidgetTester tester) async {
      final ProjectController project = await freshController();
      await launchApp(tester, project);
      final Rect timelineRect = tester.getRect(find.byType(ProjectTimeline));
      await tester.tapAt(
        Offset(
          timelineRect.left + timelineRect.width * 0.6,
          timelineRect.center.dy,
        ),
      );
      await pumpReal(tester, rounds: 4);
      await tester.tap(find.text('Split'));
      expect(await waitForText(tester, 'Clip split'), isTrue);
      expect(project.project.tracks.first.clips.length, 2);
      await unmount(tester, project);
    },
    timeout: const Timeout(Duration(minutes: 5)),
  );

  testWidgets(
    'tail trim drag shows an outcome',
    (WidgetTester tester) async {
      final ProjectController project = await freshController();
      await launchApp(tester, project);
      final Rect timelineRect = tester.getRect(find.byType(ProjectTimeline));
      await tester.dragFrom(
        Offset(timelineRect.right - 14, timelineRect.center.dy),
        const Offset(-140, 0),
      );
      await pumpReal(tester, rounds: 8);
      final bool trimmed = find.textContaining('trimmed').evaluate().isNotEmpty;
      final bool error =
          find.textContaining('Something went wrong').evaluate().isNotEmpty;
      expect(trimmed || error, isTrue);
      await unmount(tester, project);
    },
    timeout: const Timeout(Duration(minutes: 5)),
  );

  testWidgets(
    'add keyframe shows an outcome',
    (WidgetTester tester) async {
      final ProjectController project = await freshController();
      await launchApp(tester, project);
      await tester.tap(find.text('+ KF'));
      await pumpReal(tester, rounds: 10);
      final bool added = find.textContaining('Keyframe added').evaluate().isNotEmpty;
      final bool error =
          find.textContaining('Something went wrong').evaluate().isNotEmpty;
      expect(added || error, isTrue);
      await unmount(tester, project);
    },
    timeout: const Timeout(Duration(minutes: 5)),
  );

  testWidgets(
    'export shows progress or a visible failure for the sample asset',
    (WidgetTester tester) async {
      final ProjectController project = await freshController();
      await launchApp(tester, project);
      await tester.tap(find.text('Export'));
      bool failed = false;
      bool cancelled = false;
      for (int i = 0; i < 60 && !failed && !cancelled; i++) {
        await pumpReal(tester, rounds: 1);
        if (find.textContaining('Export failed').evaluate().isNotEmpty) {
          failed = true;
          break;
        }
        if (find.textContaining('Exporting video').evaluate().isNotEmpty) {
          await tester.tap(find.text('Cancel export'));
          await pumpReal(tester, rounds: 10);
          cancelled = find.textContaining('cancelled').evaluate().isNotEmpty ||
              find.textContaining('Export failed').evaluate().isNotEmpty;
          failed = find.textContaining('Export failed').evaluate().isNotEmpty;
          break;
        }
      }
      expect(failed || cancelled, isTrue);
      await unmount(tester, project);
    },
    timeout: const Timeout(Duration(minutes: 5)),
  );

  testWidgets(
    'tier toggle flips its tooltip',
    (WidgetTester tester) async {
      final ProjectController project = await freshController();
      await launchApp(tester, project);
      const String liteTip = 'Lite preview (tap for Pro)';
      const String proTip = 'Pro preview (tap for Lite)';
      final bool liteFirst = find.byTooltip(liteTip).evaluate().isNotEmpty;
      expect(
        liteFirst || find.byTooltip(proTip).evaluate().isNotEmpty,
        isTrue,
      );
      await tester.tap(find.byTooltip(liteFirst ? liteTip : proTip));
      await pumpReal(tester, rounds: 4);
      expect(find.byTooltip(liteFirst ? proTip : liteTip), findsOneWidget);
      await unmount(tester, project);
    },
    timeout: const Timeout(Duration(minutes: 5)),
  );

  testWidgets(
    'ai sheet shows the coming soon disclaimer',
    (WidgetTester tester) async {
      final ProjectController project = await freshController();
      await launchApp(tester, project);
      await tester.tap(find.text('AI'));
      expect(await waitForText(tester, 'Coming soon'), isTrue);
      await tester.tap(find.text('Close'));
      await pumpReal(tester, rounds: 4);
      await unmount(tester, project);
    },
    timeout: const Timeout(Duration(minutes: 5)),
  );

  testWidgets(
    'curve sheet opens',
    (WidgetTester tester) async {
      final ProjectController project = await freshController();
      await launchApp(tester, project);
      await tester.tap(find.text('Curve'));
      expect(await waitForText(tester, 'Done'), isTrue);
      await tester.tap(find.text('Done'));
      await pumpReal(tester, rounds: 4);
      await unmount(tester, project);
    },
    timeout: const Timeout(Duration(minutes: 5)),
  );

  testWidgets(
    'copy debug log copies a report to the clipboard',
    (WidgetTester tester) async {
      final ProjectController project = await freshController();
      await launchApp(tester, project);
      await tester.tap(find.text('Debug log'));
      expect(await waitForText(tester, 'copied', rounds: 40), isTrue);
      String? clipText;
      await tester.runAsync(() async {
        final ClipboardData? data =
            await Clipboard.getData(Clipboard.kTextPlain);
        clipText = data?.text;
      });
      expect(clipText ?? '', contains('ABI'));
      expect(clipText ?? '', contains('Native'));
      await unmount(tester, project);
    },
    timeout: const Timeout(Duration(minutes: 5)),
  );
}
