use pro_video_core::project::{snap_time, Clip, Marker, Project, ProjectHistory, ProjectOp, Track, TrackKind};

fn apply_record(history: &mut ProjectHistory, project: &mut Project, op: ProjectOp) {
    op.apply(project).unwrap();
    history.record(op);
}

fn timeline_project() -> Project {
    let mut project = Project::new("Timeline", 1920, 1080, 30.0);
    let track = Track::new("v1", TrackKind::Video, "Video 1");
    project.tracks.push(track);
    let v1 = &mut project.tracks[0].clips;
    v1.push(Clip::new("c1", "a.mp4", 0.0, 0.0, 4.0));
    v1.push(Clip::new("c2", "b.mp4", 4.0, 10.0, 14.0));
    v1.push(Clip::new("c3", "c.mp4", 8.0, 20.0, 24.0));
    project.recompute_duration();
    project
}

fn roll_op(project: &Project, left_index: usize, after_boundary: f64) -> ProjectOp {
    ProjectOp::RollEdit {
        track_id: "v1".to_string(),
        left_index,
        before_boundary_sec: project.tracks[0].clips[left_index].end_sec(),
        after_boundary_sec: after_boundary,
    }
}

fn slide_op(project: &Project, index: usize, delta: f64) -> ProjectOp {
    let clips = &project.tracks[0].clips;
    ProjectOp::SlideClip {
        track_id: "v1".to_string(),
        index,
        before_start_sec: clips[index].start_sec,
        after_start_sec: clips[index].start_sec + delta,
        prev_before_out: if index > 0 { Some(clips[index - 1].out_sec) } else { None },
        next_before_in: if index + 1 < clips.len() { Some(clips[index + 1].in_sec) } else { None },
        next_before_start_sec: if index + 1 < clips.len() { Some(clips[index + 1].start_sec) } else { None },
    }
}

#[test]
fn test_ripple_delete_shifts_following_and_undoes() {
    let mut project = timeline_project();
    let mut history = ProjectHistory::new();
    let clip = project.tracks[0].clips[1].clone();
    apply_record(
        &mut history,
        &mut project,
        ProjectOp::RippleDeleteClip {
            track_id: "v1".to_string(),
            index: 1,
            clip,
        },
    );
    assert_eq!(project.tracks[0].clips.len(), 2);
    assert_eq!(project.tracks[0].clips[1].id, "c3");
    assert_eq!(project.tracks[0].clips[1].start_sec, 4.0);
    assert_eq!(project.duration_sec, 8.0);
    history.undo(&mut project).unwrap();
    assert_eq!(project.tracks[0].clips.len(), 3);
    assert_eq!(project.tracks[0].clips[1].id, "c2");
    assert_eq!(project.tracks[0].clips[2].start_sec, 8.0);
    history.redo(&mut project).unwrap();
    assert_eq!(project.tracks[0].clips[1].start_sec, 4.0);
}

#[test]
fn test_ripple_trim_shifts_following_clips() {
    let mut project = timeline_project();
    let mut history = ProjectHistory::new();
    apply_record(
        &mut history,
        &mut project,
        ProjectOp::RippleTrimClip {
            clip_id: "c1".to_string(),
            before_in: 0.0,
            before_out: 4.0,
            after_in: 0.0,
            after_out: 2.0,
        },
    );
    assert_eq!(project.tracks[0].clips[0].duration_sec(), 2.0);
    assert_eq!(project.tracks[0].clips[1].start_sec, 2.0);
    assert_eq!(project.tracks[0].clips[2].start_sec, 6.0);
    history.undo(&mut project).unwrap();
    assert_eq!(project.tracks[0].clips[0].out_sec, 4.0);
    assert_eq!(project.tracks[0].clips[1].start_sec, 4.0);
    assert_eq!(project.tracks[0].clips[2].start_sec, 8.0);
}

#[test]
fn test_roll_edit_moves_boundary_and_undoes() {
    let mut project = timeline_project();
    let mut history = ProjectHistory::new();
    let op = roll_op(&project, 0, 5.0);
    apply_record(&mut history, &mut project, op);
    assert_eq!(project.tracks[0].clips[0].out_sec, 5.0);
    assert_eq!(project.tracks[0].clips[0].end_sec(), 5.0);
    assert_eq!(project.tracks[0].clips[1].in_sec, 11.0);
    assert_eq!(project.tracks[0].clips[1].start_sec, 5.0);
    assert_eq!(project.tracks[0].clips[1].end_sec(), 8.0);
    history.undo(&mut project).unwrap();
    assert_eq!(project.tracks[0].clips[0].out_sec, 4.0);
    assert_eq!(project.tracks[0].clips[1].in_sec, 10.0);
    assert_eq!(project.tracks[0].clips[1].start_sec, 4.0);
    history.redo(&mut project).unwrap();
    assert_eq!(project.tracks[0].clips[1].start_sec, 5.0);
}

#[test]
fn test_roll_edit_respects_clip_speeds() {
    let mut project = timeline_project();
    project.tracks[0].clips[1].speed = 2.0;
    project.tracks[0].clips[1].out_sec = 18.0;
    project.recompute_duration();
    let mut history = ProjectHistory::new();
    let op = roll_op(&project, 0, 5.0);
    apply_record(&mut history, &mut project, op);
    assert_eq!(project.tracks[0].clips[1].in_sec, 12.0);
    assert_eq!(project.tracks[0].clips[1].duration_sec(), 3.0);
    assert_eq!(project.tracks[0].clips[1].end_sec(), 8.0);
}

#[test]
fn test_roll_edit_rejects_invalid_and_noncontiguous() {
    let mut project = timeline_project();
    let before = project.clone();
    let bad = roll_op(&project, 0, 0.0);
    assert!(bad.apply(&mut project).is_err());
    assert_eq!(project.tracks[0].clips[0].out_sec, before.tracks[0].clips[0].out_sec);
    project.tracks[0].clips[1].start_sec = 4.5;
    let bad = roll_op(&project, 0, 5.0);
    assert!(bad.apply(&mut project).is_err());
}

#[test]
fn test_slip_shifts_source_window_only() {
    let mut project = timeline_project();
    let mut history = ProjectHistory::new();
    apply_record(
        &mut history,
        &mut project,
        ProjectOp::SlipClip {
            clip_id: "c2".to_string(),
            before_in: 10.0,
            before_out: 14.0,
            after_in: 12.0,
            after_out: 16.0,
        },
    );
    let slipped = &project.tracks[0].clips[1];
    assert_eq!(slipped.start_sec, 4.0);
    assert_eq!(slipped.in_sec, 12.0);
    assert_eq!(slipped.out_sec, 16.0);
    assert_eq!(slipped.duration_sec(), 4.0);
    history.undo(&mut project).unwrap();
    assert_eq!(project.tracks[0].clips[1].in_sec, 10.0);
    let bad = ProjectOp::SlipClip {
        clip_id: "c2".to_string(),
        before_in: 10.0,
        before_out: 14.0,
        after_in: 12.0,
        after_out: 15.0,
    };
    assert!(bad.apply(&mut project).is_err());
}

#[test]
fn test_slide_middle_clip_keeps_timeline_contiguous() {
    let mut project = timeline_project();
    let mut history = ProjectHistory::new();
    let op = slide_op(&project, 1, 1.0);
    apply_record(&mut history, &mut project, op);
    assert_eq!(project.tracks[0].clips[0].end_sec(), 5.0);
    assert_eq!(project.tracks[0].clips[1].start_sec, 5.0);
    assert_eq!(project.tracks[0].clips[1].end_sec(), 9.0);
    assert_eq!(project.tracks[0].clips[2].start_sec, 9.0);
    assert_eq!(project.tracks[0].clips[2].in_sec, 21.0);
    assert_eq!(project.tracks[0].clips[2].end_sec(), 12.0);
    history.undo(&mut project).unwrap();
    assert_eq!(project.tracks[0].clips[0].out_sec, 4.0);
    assert_eq!(project.tracks[0].clips[1].start_sec, 4.0);
    assert_eq!(project.tracks[0].clips[2].in_sec, 20.0);
    assert_eq!(project.tracks[0].clips[2].start_sec, 8.0);
}

#[test]
fn test_slide_first_clip_and_invalid_negative() {
    let mut project = timeline_project();
    let mut history = ProjectHistory::new();
    let bad = slide_op(&project, 0, -1.0);
    assert!(bad.apply(&mut project).is_err());
    let op = slide_op(&project, 0, 1.0);
    apply_record(&mut history, &mut project, op);
    assert_eq!(project.tracks[0].clips[0].start_sec, 1.0);
    assert_eq!(project.tracks[0].clips[1].start_sec, 5.0);
    assert_eq!(project.tracks[0].clips[1].in_sec, 11.0);
    assert_eq!(project.tracks[0].clips[1].end_sec(), 8.0);
    history.undo(&mut project).unwrap();
    assert_eq!(project.tracks[0].clips[0].start_sec, 0.0);
    assert_eq!(project.tracks[0].clips[1].in_sec, 10.0);
}

#[test]
fn test_marker_add_remove_undo_redo() {
    let mut project = timeline_project();
    let mut history = ProjectHistory::new();
    let marker = Marker {
        time_sec: 5.0,
        label: "intro".to_string(),
        color: 0xFF0000,
    };
    apply_record(
        &mut history,
        &mut project,
        ProjectOp::AddMarker {
            index: 0,
            marker: marker.clone(),
        },
    );
    assert_eq!(project.markers.len(), 1);
    history.undo(&mut project).unwrap();
    assert!(project.markers.is_empty());
    history.redo(&mut project).unwrap();
    assert_eq!(project.markers.len(), 1);
    apply_record(
        &mut history,
        &mut project,
        ProjectOp::RemoveMarker {
            index: 0,
            marker,
        },
    );
    assert!(project.markers.is_empty());
    history.undo(&mut project).unwrap();
    assert_eq!(project.markers[0].label, "intro");
}

#[test]
fn test_snap_time_to_clip_edges_and_markers() {
    let mut project = timeline_project();
    project.markers.push(Marker {
        time_sec: 5.0,
        label: "beat".to_string(),
        color: 0,
    });
    assert_eq!(snap_time(&project, 4.08, 0.15), 4.0);
    assert_eq!(snap_time(&project, 4.92, 0.15), 5.0);
    assert_eq!(snap_time(&project, 4.4, 0.15), 4.4);
    assert_eq!(snap_time(&project, 4.08, 0.0), 4.08);
    assert_eq!(snap_time(&project, 11.9, 0.15), 12.0);
}

#[test]
fn test_timeline_ops_serde_roundtrip() {
    let ops = vec![
        ProjectOp::RollEdit {
            track_id: "v1".to_string(),
            left_index: 0,
            before_boundary_sec: 4.0,
            after_boundary_sec: 5.0,
        },
        ProjectOp::SlideClip {
            track_id: "v1".to_string(),
            index: 1,
            before_start_sec: 4.0,
            after_start_sec: 5.0,
            prev_before_out: Some(4.0),
            next_before_in: Some(20.0),
            next_before_start_sec: Some(8.0),
        },
        ProjectOp::AddMarker {
            index: 0,
            marker: Marker {
                time_sec: 1.5,
                label: "m".to_string(),
                color: 7,
            },
        },
    ];
    for op in ops {
        let json = serde_json::to_string(&op).unwrap();
        let parsed: ProjectOp = serde_json::from_str(&json).unwrap();
        assert_eq!(parsed, op);
    }
}

#[test]
fn test_roll_edit_through_ffi_history() {
    use pro_video_core::ffi::{pro_history_apply, pro_history_free, pro_history_new, pro_history_undo};

    let project = timeline_project();
    let op = roll_op(&project, 0, 5.0);
    let project_json = project.to_json().unwrap();
    let op_json = serde_json::to_string(&op).unwrap();
    let history = pro_history_new(0);
    assert!(!history.is_null());
    let mut out = vec![0u8; 16384];
    let n = pro_history_apply(
        history,
        project_json.as_ptr(),
        project_json.len(),
        op_json.as_ptr(),
        op_json.len(),
        out.as_mut_ptr(),
        out.len(),
    );
    assert!(n > 0);
    let applied = std::str::from_utf8(&out[..n as usize]).unwrap().to_string();
    let parsed = Project::from_json(&applied).unwrap();
    assert_eq!(parsed.tracks[0].clips[0].out_sec, 5.0);
    assert_eq!(parsed.tracks[0].clips[1].start_sec, 5.0);
    let n = pro_history_undo(history, applied.as_ptr(), applied.len(), out.as_mut_ptr(), out.len());
    assert!(n > 0);
    let undone = Project::from_json(std::str::from_utf8(&out[..n as usize]).unwrap()).unwrap();
    assert_eq!(undone.tracks[0].clips[0].out_sec, 4.0);
    pro_history_free(history);
}

#[test]
fn test_trim_clip_head_tail_and_undo() {
    let mut project = timeline_project();
    let mut history = ProjectHistory::new();
    let clip = project.clip("c2").unwrap().clone();
    let op = ProjectOp::TrimClip {
        clip_id: "c2".to_string(),
        before_in: clip.in_sec,
        before_out: clip.out_sec,
        before_start: clip.start_sec,
        after_in: clip.in_sec + 1.0,
        after_out: clip.out_sec - 0.5,
        after_start: clip.start_sec + 1.0,
    };
    apply_record(&mut history, &mut project, op);
    let trimmed = project.clip("c2").unwrap();
    assert_eq!(trimmed.in_sec, 11.0);
    assert_eq!(trimmed.out_sec, 13.5);
    assert_eq!(trimmed.start_sec, 5.0);
    assert_eq!(trimmed.duration_sec(), 2.5);
    assert_eq!(trimmed.end_sec(), 7.5);
    history.undo(&mut project).unwrap();
    let restored = project.clip("c2").unwrap();
    assert_eq!(restored.in_sec, 10.0);
    assert_eq!(restored.out_sec, 14.0);
    assert_eq!(restored.start_sec, 4.0);
    history.redo(&mut project).unwrap();
    assert_eq!(project.clip("c2").unwrap().start_sec, 5.0);
}

#[test]
fn test_trim_clip_rejects_invalid_range() {
    let mut project = timeline_project();
    let bad = ProjectOp::TrimClip {
        clip_id: "c2".to_string(),
        before_in: 10.0,
        before_out: 14.0,
        before_start: 4.0,
        after_in: 13.0,
        after_out: 12.0,
        after_start: 7.0,
    };
    assert!(bad.apply(&mut project).is_err());
    assert_eq!(project.clip("c2").unwrap().in_sec, 10.0);
    assert_eq!(project.clip("c2").unwrap().start_sec, 4.0);
}

#[test]
fn test_swap_clip_positions_reorders_and_undoes() {
    let mut project = timeline_project();
    let mut history = ProjectHistory::new();
    apply_record(
        &mut history,
        &mut project,
        ProjectOp::SwapClipPositions {
            track_id: "v1".to_string(),
            index_a: 0,
            index_b: 2,
        },
    );
    let ids: Vec<&str> = project.tracks[0].clips.iter().map(|c| c.id.as_str()).collect();
    assert_eq!(ids, vec!["c3", "c2", "c1"]);
    assert_eq!(project.tracks[0].clips[0].start_sec, 0.0);
    assert_eq!(project.tracks[0].clips[2].start_sec, 8.0);
    history.undo(&mut project).unwrap();
    let ids: Vec<&str> = project.tracks[0].clips.iter().map(|c| c.id.as_str()).collect();
    assert_eq!(ids, vec!["c1", "c2", "c3"]);
    history.redo(&mut project).unwrap();
    let ids: Vec<&str> = project.tracks[0].clips.iter().map(|c| c.id.as_str()).collect();
    assert_eq!(ids, vec!["c3", "c2", "c1"]);
}
