import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:pro_video_editor_app/project_controller.dart';

Future<ProjectController> _freshController(String tag) async {
  final Directory dir =
      await Directory.systemTemp.createTemp('pve_ctrl_${tag}_');
  final ProjectController controller =
      ProjectController(storageDirectory: dir.path);
  await controller.init();
  return controller;
}

void main() {
  test('trim split reorder ripple delete undo and redo through the controller',
      () async {
    final ProjectController controller = await _freshController('ops');
    addTearDown(controller.dispose);
    DartProject project = controller.project;
    expect(project.tracks.first.clips.length, 1);

    expect(await controller.splitClipAt('sample-1', 1.5), isTrue);
    project = controller.project;
    expect(project.tracks.first.clips.length, 2);
    expect(project.tracks.first.clips[0].outSec, 1.5);
    expect(project.tracks.first.clips[1].startSec, 1.5);
    expect(project.tracks.first.clips[1].inSec, 1.5);

    expect(
        await controller.trimClip(project.tracks.first.clips[1].id,
            newOut: 2.5),
        isTrue);
    project = controller.project;
    expect(project.tracks.first.clips[1].outSec, 2.5);
    expect(project.durationSec, 2.5);

    expect(await controller.undo(), isTrue);
    expect(controller.project.tracks.first.clips[1].outSec, 3.0);
    expect(await controller.redo(), isTrue);
    expect(controller.project.tracks.first.clips[1].outSec, 2.5);

    final String secondId = controller.project.tracks.first.clips[1].id;
    expect(await controller.moveClipBy(secondId, -1), isTrue);
    project = controller.project;
    expect(project.tracks.first.clips[0].id, secondId);

    expect(await controller.rippleDeleteClip(secondId), isTrue);
    project = controller.project;
    expect(project.tracks.first.clips.length, 1);
    expect(project.tracks.first.clips[0].startSec, 0.0);

    expect(await controller.undo(), isTrue);
    expect(controller.project.tracks.first.clips.length, 2);
  });

  test('autosave recovers the latest edit in a fresh controller', () async {
    final Directory dir =
        await Directory.systemTemp.createTemp('pve_ctrl_recover_');
    final ProjectController first =
        ProjectController(storageDirectory: dir.path);
    await first.init();
    expect(await first.splitClipAt('sample-1', 1.0), isTrue);
    expect(await first.saveAutosave(), isTrue);
    first.dispose();

    final ProjectController second =
        ProjectController(storageDirectory: dir.path);
    addTearDown(second.dispose);
    await second.init();
    expect(second.recoveredAutosave, isTrue);
    expect(second.project.tracks.first.clips.length, 2);
    expect(second.project.tracks.first.clips[1].startSec, 1.0);
  });

  test('save writes a project file the native core can load', () async {
    final ProjectController controller = await _freshController('save');
    addTearDown(controller.dispose);
    expect(
        await controller.appendClip(
            '/data/user/0/app/cache/imported_clip.mp4', 4.25),
        isTrue);
    expect(controller.project.tracks.first.clips.length, 2);
    expect(controller.project.tracks.first.clips[1].startSec, 3.0);
    expect(controller.project.tracks.first.clips[1].outSec, 4.25);
    expect(await controller.save(), isTrue);
    final File saved = File(controller.projectPath);
    expect(await saved.exists(), isTrue);
    expect(await saved.readAsString(), contains('"schema_version":1'));
  });
}
