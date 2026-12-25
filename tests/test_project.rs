use pro_video_core::project::{
    Clip, Easing, Keyframe, Marker, Project, ProjectHistory, ProjectOp, ProjectStore, Track,
    TrackKind, SCHEMA_VERSION,
};
use std::path::PathBuf;

fn sample_project() -> Project {
    let mut project = Project::new("Demo", 1920, 1080, 30.0);
    project.tracks.push(Track::new("v1", TrackKind::Video, "Video 1"));
    project.tracks.push(Track::new("a1", TrackKind::Audio, "Audio 1"));
    project.tracks[0].clips.push(Clip::new(
        "c1",
        "/storage/emulated/0/Movies/raw.mp4",
        0.0,
        0.0,
        3.0,
    ));
    project.recompute_duration();
    project
}

fn temp_dir(tag: &str) -> PathBuf {
    let dir = std::env::temp_dir().join(format!("pve-{tag}-{}", std::process::id()));
    let _ = std::fs::remove_dir_all(&dir);
    std::fs::create_dir_all(&dir).unwrap();
    dir
}

#[test]
fn test_project_json_roundtrip() {
    let project = sample_project();
    let json = project.to_json().unwrap();
    let parsed = Project::from_json(&json).unwrap();
    assert_eq!(parsed, project);
}

#[test]
fn test_schema_version_is_enforced() {
    let mut project = sample_project();
    project.schema_version = SCHEMA_VERSION + 1;
    let json = project.to_json().unwrap();
    assert!(Project::from_json(&json).is_err());
}

#[test]
fn test_clip_duration_speed_and_freeze() {
    let mut clip = Clip::new("c", "src.mp4", 1.0, 0.0, 4.0);
    assert_eq!(clip.duration_sec(), 4.0);
    assert_eq!(clip.end_sec(), 5.0);
    clip.speed = 2.0;
    assert_eq!(clip.duration_sec(), 2.0);
    clip.frozen = true;
    assert_eq!(clip.duration_sec(), 0.0);
}

#[test]
fn test_edits_are_non_destructive() {
    let mut project = sample_project();
    let before = project.tracks[0].clips[0].source_path.clone();
    project.tracks[0].clips[0].in_sec = 1.0;
    project.tracks[0].clips[0].out_sec = 2.0;
    project.tracks[0].clips[0].speed = 1.5;
    project.tracks[0].clips[0].reversed = true;
    project.recompute_duration();
    assert_eq!(project.tracks[0].clips[0].source_path, before);
}

#[test]
fn test_recompute_duration_uses_latest_clip_end() {
    let mut project = sample_project();
    project.recompute_duration();
    assert_eq!(project.duration_sec, 3.0);
    project.tracks[0].clips.push(Clip::new("c2", "src.mp4", 10.0, 0.0, 2.0));
    project.recompute_duration();
    assert_eq!(project.duration_sec, 12.0);
}

#[test]
fn test_add_and_remove_track_undo() {
    let mut project = sample_project();
    let mut history = ProjectHistory::new();
    let track = Track::new("t2", TrackKind::Text, "Title");
    let op = ProjectOp::AddTrack {
        index: project.tracks.len(),
        track: track.clone(),
    };
    op.apply(&mut project).unwrap();
    history.record(op);
    assert_eq!(project.tracks.len(), 3);
    history.undo(&mut project).unwrap();
    assert_eq!(project.tracks.len(), 2);
    history.redo(&mut project).unwrap();
    assert_eq!(project.tracks.len(), 3);
}

#[test]
fn test_remove_track_restores_contents() {
    let mut project = sample_project();
    let mut history = ProjectHistory::new();
    let removed = project.tracks[0].clone();
    let op = ProjectOp::RemoveTrack {
        index: 0,
        track: removed.clone(),
    };
    op.apply(&mut project).unwrap();
    history.record(op);
    assert_eq!(project.tracks.len(), 1);
    history.undo(&mut project).unwrap();
    assert_eq!(project.tracks[0], removed);
}

#[test]
fn test_add_and_remove_clip_undo() {
    let mut project = sample_project();
    let mut history = ProjectHistory::new();
    let clip = Clip::new("c9", "src2.mp4", 0.0, 0.0, 1.0);
    let op = ProjectOp::AddClip {
        track_id: "v1".to_string(),
        index: 1,
        clip: clip.clone(),
    };
    op.apply(&mut project).unwrap();
    history.record(op);
    assert_eq!(project.tracks[0].clips.len(), 2);
    history.undo(&mut project).unwrap();
    assert_eq!(project.tracks[0].clips.len(), 1);
    history.redo(&mut project).unwrap();
    assert_eq!(project.tracks[0].clips[1], clip);
}

#[test]
fn test_move_clip_between_tracks() {
    let mut project = sample_project();
    let mut history = ProjectHistory::new();
    let op = ProjectOp::MoveClip {
        clip_id: "c1".to_string(),
        from_track_id: "v1".to_string(),
        from_start_sec: 0.0,
        to_track_id: "a1".to_string(),
        to_start_sec: 5.0,
    };
    op.apply(&mut project).unwrap();
    history.record(op);
    assert!(project.track("v1").unwrap().clips.is_empty());
    assert_eq!(project.track("a1").unwrap().clips.len(), 1);
    history.undo(&mut project).unwrap();
    assert_eq!(project.track("v1").unwrap().clips.len(), 1);
    assert!(project.track("a1").unwrap().clips.is_empty());
    assert_eq!(project.track("v1").unwrap().clips[0].start_sec, 0.0);
}

#[test]
fn test_split_clip_undo_restores_original() {
    let mut project = sample_project();
    let mut history = ProjectHistory::new();
    let original = project.tracks[0].clips[0].clone();
    let mut left = original.clone();
    left.id = "c1-left".to_string();
    left.out_sec = 1.5;
    let mut right = original.clone();
    right.id = "c1-right".to_string();
    right.start_sec = 1.5;
    right.in_sec = 1.5;
    let op = ProjectOp::SplitClip {
        track_id: "v1".to_string(),
        index: 0,
        original: original.clone(),
        left: left.clone(),
        right: right.clone(),
    };
    op.apply(&mut project).unwrap();
    history.record(op);
    assert_eq!(project.tracks[0].clips.len(), 2);
    assert_eq!(project.tracks[0].clips[0].id, "c1-left");
    assert_eq!(project.tracks[0].clips[1].id, "c1-right");
    history.undo(&mut project).unwrap();
    assert_eq!(project.tracks[0].clips.len(), 1);
    assert_eq!(project.tracks[0].clips[0], original);
}

#[test]
fn test_trim_and_speed_undo() {
    let mut project = sample_project();
    let mut history = ProjectHistory::new();
    let trim = ProjectOp::SetClipRange {
        clip_id: "c1".to_string(),
        before_in: 0.0,
        before_out: 3.0,
        after_in: 0.5,
        after_out: 2.5,
    };
    trim.apply(&mut project).unwrap();
    history.record(trim);
    let speed = ProjectOp::SetClipSpeed {
        clip_id: "c1".to_string(),
        before: 1.0,
        after: 2.0,
    };
    speed.apply(&mut project).unwrap();
    history.record(speed);
    assert_eq!(project.clip("c1").unwrap().in_sec, 0.5);
    assert_eq!(project.clip("c1").unwrap().speed, 2.0);
    history.undo(&mut project).unwrap();
    assert_eq!(project.clip("c1").unwrap().speed, 1.0);
    history.undo(&mut project).unwrap();
    assert_eq!(project.clip("c1").unwrap().in_sec, 0.0);
    assert_eq!(project.clip("c1").unwrap().out_sec, 3.0);
}

#[test]
fn test_keyframe_add_remove_undo() {
    let mut project = sample_project();
    let mut history = ProjectHistory::new();
    let keyframe = Keyframe {
        time_sec: 1.0,
        value: 0.5,
        easing: Easing::EaseInOut,
    };
    let add = ProjectOp::AddKeyframe {
        clip_id: "c1".to_string(),
        keyframe: keyframe.clone(),
    };
    add.apply(&mut project).unwrap();
    history.record(add);
    assert_eq!(project.clip("c1").unwrap().keyframes.len(), 1);
    let remove = ProjectOp::RemoveKeyframe {
        clip_id: "c1".to_string(),
        index: 0,
        keyframe: keyframe.clone(),
    };
    remove.apply(&mut project).unwrap();
    history.record(remove);
    assert!(project.clip("c1").unwrap().keyframes.is_empty());
    history.undo(&mut project).unwrap();
    assert_eq!(project.clip("c1").unwrap().keyframes.len(), 1);
    history.undo(&mut project).unwrap();
    assert!(project.clip("c1").unwrap().keyframes.is_empty());
}

#[test]
fn test_new_record_clears_redo() {
    let mut project = sample_project();
    let mut history = ProjectHistory::new();
    let op = ProjectOp::AddTrack {
        index: 2,
        track: Track::new("t3", TrackKind::Video, "V3"),
    };
    op.apply(&mut project).unwrap();
    history.record(op);
    history.undo(&mut project).unwrap();
    assert!(history.can_redo());
    let op = ProjectOp::AddTrack {
        index: 2,
        track: Track::new("t4", TrackKind::Video, "V4"),
    };
    op.apply(&mut project).unwrap();
    history.record(op);
    assert!(!history.can_redo());
    assert!(project.tracks.iter().any(|t| t.id == "t4"));
    assert!(!project.tracks.iter().any(|t| t.id == "t3"));
}

#[test]
fn test_failed_undo_keeps_history() {
    let mut project = sample_project();
    let mut history = ProjectHistory::new();
    history.record(ProjectOp::AddTrack {
        index: 2,
        track: Track::new("t3", TrackKind::Video, "V3"),
    });
    assert!(history.undo(&mut project).is_err());
    assert!(history.can_undo());
    assert!(!history.can_redo());
}

#[test]
fn test_history_limit_drops_oldest() {
    let mut project = Project::new("Limited", 100, 100, 30.0);
    let mut history = ProjectHistory::with_limit(2);
    for i in 0..3 {
        let track = Track::new(&format!("t{i}"), TrackKind::Video, "V");
        let op = ProjectOp::AddTrack {
            index: project.tracks.len(),
            track,
        };
        op.apply(&mut project).unwrap();
        history.record(op);
    }
    assert_eq!(history.len(), 2);
    assert_eq!(project.tracks.len(), 3);
    history.undo(&mut project).unwrap();
    history.undo(&mut project).unwrap();
    assert!(!history.can_undo());
    assert_eq!(project.tracks.len(), 1);
}

#[test]
fn test_history_empty_errors() {
    let mut project = sample_project();
    let mut history = ProjectHistory::new();
    assert!(history.undo(&mut project).is_err());
    assert!(history.redo(&mut project).is_err());
    assert!(history.is_empty());
}

#[test]
fn test_store_save_load_and_clear() {
    let dir = temp_dir("store");
    let path = dir.join("project.pve");
    let store = ProjectStore::new(&path);
    let mut project = sample_project();
    project.markers.push(Marker {
        time_sec: 1.0,
        label: "intro".to_string(),
        color: 0xFF00FF,
    });
    store.save(&mut project).unwrap();
    assert!(path.exists());
    assert!(!dir.join("project.tmp").exists());
    let loaded = store.load().unwrap();
    assert_eq!(loaded.markers.len(), 1);
    assert_eq!(loaded.tracks.len(), 2);
    store.clear_autosave().unwrap();
    let _ = std::fs::remove_dir_all(&dir);
}

#[test]
fn test_autosave_recovery_after_crash() {
    let dir = temp_dir("crash");
    let path = dir.join("project.pve");
    let store = ProjectStore::new(&path);
    let project = sample_project();
    store.save(&project).unwrap();
    store.save_autosave(&project).unwrap();
    let autosave = store.autosave_path();
    assert!(autosave.exists());
    let recovered = ProjectStore::recover_latest(&dir).unwrap();
    assert_eq!(recovered.tracks.len(), 2);
    store.clear_autosave().unwrap();
    assert!(!autosave.exists());
    assert!(ProjectStore::recover_latest(&dir).is_none());
    let _ = std::fs::remove_dir_all(&dir);
}

#[test]
fn test_save_is_atomic_no_partial_file() {
    let dir = temp_dir("atomic");
    let path = dir.join("project.pve");
    let store = ProjectStore::new(&path);
    let project = sample_project();
    store.save(&project).unwrap();
    let entries: Vec<_> = std::fs::read_dir(&dir)
        .unwrap()
        .filter_map(|e| e.ok())
        .map(|e| e.file_name().to_string_lossy().to_string())
        .collect();
    assert_eq!(entries, vec!["project.pve".to_string()]);
    let _ = std::fs::remove_dir_all(&dir);
}

#[test]
fn test_load_rejects_bad_json() {
    let dir = temp_dir("badjson");
    let path = dir.join("project.pve");
    std::fs::write(&path, "{ not json").unwrap();
    let store = ProjectStore::new(&path);
    assert!(store.load().is_err());
    let _ = std::fs::remove_dir_all(&dir);
}
