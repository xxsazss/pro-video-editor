use serde::{Deserialize, Serialize};
use std::fs;
use std::path::{Path, PathBuf};

pub const SCHEMA_VERSION: u32 = 1;

#[derive(Debug, Clone, Copy, PartialEq, Eq, Serialize, Deserialize)]
pub enum TrackKind {
    Video,
    Audio,
    Text,
    Sticker,
}

#[derive(Debug, Clone, Copy, PartialEq, Eq, Serialize, Deserialize)]
pub enum Easing {
    Linear,
    EaseIn,
    EaseOut,
    EaseInOut,
    Elastic,
}

#[derive(Debug, Clone, PartialEq, Serialize, Deserialize)]
pub struct Keyframe {
    pub time_sec: f64,
    pub value: f64,
    pub easing: Easing,
}

#[derive(Debug, Clone, PartialEq, Serialize, Deserialize)]
pub struct Clip {
    pub id: String,
    pub source_path: String,
    pub proxy_path: Option<String>,
    pub start_sec: f64,
    pub in_sec: f64,
    pub out_sec: f64,
    pub speed: f64,
    pub reversed: bool,
    pub frozen: bool,
    pub opacity: f64,
    pub keyframes: Vec<Keyframe>,
}

impl Clip {
    pub fn new(id: &str, source_path: &str, start_sec: f64, in_sec: f64, out_sec: f64) -> Self {
        Clip {
            id: id.to_string(),
            source_path: source_path.to_string(),
            proxy_path: None,
            start_sec,
            in_sec,
            out_sec,
            speed: 1.0,
            reversed: false,
            frozen: false,
            opacity: 1.0,
            keyframes: Vec::new(),
        }
    }

    pub fn duration_sec(&self) -> f64 {
        if self.frozen {
            return 0.0;
        }
        let src = (self.out_sec - self.in_sec).abs();
        if self.speed.abs() < 1e-9 {
            src
        } else {
            src / self.speed.abs()
        }
    }

    pub fn end_sec(&self) -> f64 {
        self.start_sec + self.duration_sec()
    }
}

#[derive(Debug, Clone, PartialEq, Serialize, Deserialize)]
pub struct Track {
    pub id: String,
    pub kind: TrackKind,
    pub name: String,
    pub muted: bool,
    pub locked: bool,
    pub clips: Vec<Clip>,
}

impl Track {
    pub fn new(id: &str, kind: TrackKind, name: &str) -> Self {
        Track {
            id: id.to_string(),
            kind,
            name: name.to_string(),
            muted: false,
            locked: false,
            clips: Vec::new(),
        }
    }
}

#[derive(Debug, Clone, PartialEq, Serialize, Deserialize)]
pub struct Marker {
    pub time_sec: f64,
    pub label: String,
    pub color: u32,
}

#[derive(Debug, Clone, PartialEq, Serialize, Deserialize)]
pub struct Project {
    pub schema_version: u32,
    pub id: String,
    pub name: String,
    pub width: u32,
    pub height: u32,
    pub frame_rate: f64,
    pub duration_sec: f64,
    pub tracks: Vec<Track>,
    pub markers: Vec<Marker>,
    pub created_at_unix_ms: i64,
    pub updated_at_unix_ms: i64,
}

impl Project {
    pub fn new(name: &str, width: u32, height: u32, frame_rate: f64) -> Self {
        let now = now_unix_ms();
        Project {
            schema_version: SCHEMA_VERSION,
            id: format!("prj-{now}"),
            name: name.to_string(),
            width,
            height,
            frame_rate,
            duration_sec: 0.0,
            tracks: Vec::new(),
            markers: Vec::new(),
            created_at_unix_ms: now,
            updated_at_unix_ms: now,
        }
    }

    pub fn touch(&mut self) {
        self.updated_at_unix_ms = now_unix_ms();
    }

    pub fn recompute_duration(&mut self) {
        let mut end = 0.0f64;
        for track in &self.tracks {
            for clip in &track.clips {
                if clip.end_sec() > end {
                    end = clip.end_sec();
                }
            }
        }
        self.duration_sec = end;
    }

    pub fn track(&self, id: &str) -> Option<&Track> {
        self.tracks.iter().find(|t| t.id == id)
    }

    pub fn track_mut(&mut self, id: &str) -> Result<&mut Track, String> {
        self.tracks
            .iter_mut()
            .find(|t| t.id == id)
            .ok_or_else(|| format!("track not found: {id}"))
    }

    pub fn clip(&self, id: &str) -> Option<&Clip> {
        self.tracks.iter().find_map(|t| t.clips.iter().find(|c| c.id == id))
    }

    pub fn clip_mut(&mut self, id: &str) -> Result<&mut Clip, String> {
        for track in &mut self.tracks {
            if let Some(pos) = track.clips.iter().position(|c| c.id == id) {
                return Ok(&mut track.clips[pos]);
            }
        }
        Err(format!("clip not found: {id}"))
    }

    pub fn clip_location(&self, id: &str) -> Option<(usize, usize)> {
        for (ti, track) in self.tracks.iter().enumerate() {
            if let Some(ci) = track.clips.iter().position(|c| c.id == id) {
                return Some((ti, ci));
            }
        }
        None
    }

    pub fn to_json(&self) -> Result<String, String> {
        serde_json::to_string(self).map_err(|e| e.to_string())
    }

    pub fn from_json(json: &str) -> Result<Self, String> {
        let project: Project = serde_json::from_str(json).map_err(|e| e.to_string())?;
        if project.schema_version != SCHEMA_VERSION {
            return Err(format!(
                "unsupported schema version {} (expected {SCHEMA_VERSION})",
                project.schema_version
            ));
        }
        Ok(project)
    }
}

fn now_unix_ms() -> i64 {
    use std::time::{SystemTime, UNIX_EPOCH};
    SystemTime::now()
        .duration_since(UNIX_EPOCH)
        .map(|d| d.as_millis() as i64)
        .unwrap_or(0)
}

#[derive(Debug, Clone, PartialEq, Serialize, Deserialize)]
pub enum ProjectOp {
    AddTrack {
        index: usize,
        track: Track,
    },
    RemoveTrack {
        index: usize,
        track: Track,
    },
    AddClip {
        track_id: String,
        index: usize,
        clip: Clip,
    },
    RemoveClip {
        track_id: String,
        index: usize,
        clip: Clip,
    },
    MoveClip {
        clip_id: String,
        from_track_id: String,
        from_start_sec: f64,
        to_track_id: String,
        to_start_sec: f64,
    },
    SplitClip {
        track_id: String,
        index: usize,
        original: Clip,
        left: Clip,
        right: Clip,
    },
    SetClipRange {
        clip_id: String,
        before_in: f64,
        before_out: f64,
        after_in: f64,
        after_out: f64,
    },
    SetClipSpeed {
        clip_id: String,
        before: f64,
        after: f64,
    },
    AddKeyframe {
        clip_id: String,
        keyframe: Keyframe,
    },
    RemoveKeyframe {
        clip_id: String,
        index: usize,
        keyframe: Keyframe,
    },
}

impl ProjectOp {
    pub fn label(&self) -> &'static str {
        match self {
            ProjectOp::AddTrack { .. } => "add track",
            ProjectOp::RemoveTrack { .. } => "remove track",
            ProjectOp::AddClip { .. } => "add clip",
            ProjectOp::RemoveClip { .. } => "remove clip",
            ProjectOp::MoveClip { .. } => "move clip",
            ProjectOp::SplitClip { .. } => "split clip",
            ProjectOp::SetClipRange { .. } => "trim clip",
            ProjectOp::SetClipSpeed { .. } => "speed change",
            ProjectOp::AddKeyframe { .. } => "add keyframe",
            ProjectOp::RemoveKeyframe { .. } => "remove keyframe",
        }
    }

    pub fn apply(&self, project: &mut Project) -> Result<(), String> {
        match self {
            ProjectOp::AddTrack { index, track } => {
                let index = (*index).min(project.tracks.len());
                project.tracks.insert(index, track.clone());
            }
            ProjectOp::RemoveTrack { index, track } => {
                let pos = project
                    .tracks
                    .iter()
                    .position(|t| t.id == track.id)
                    .ok_or_else(|| format!("track not found: {}", track.id))?;
                if pos != *index {
                    return Err("track index drift".to_string());
                }
                project.tracks.remove(pos);
            }
            ProjectOp::AddClip { track_id, index, clip } => {
                let track = project.track_mut(track_id)?;
                let index = (*index).min(track.clips.len());
                track.clips.insert(index, clip.clone());
            }
            ProjectOp::RemoveClip { track_id, index, clip } => {
                let track = project.track_mut(track_id)?;
                if *index >= track.clips.len() || track.clips[*index].id != clip.id {
                    return Err("clip index drift".to_string());
                }
                track.clips.remove(*index);
            }
            ProjectOp::MoveClip {
                clip_id,
                to_track_id,
                to_start_sec,
                ..
            } => {
                let (from_track, from_index) = project
                    .clip_location(clip_id)
                    .ok_or_else(|| format!("clip not found: {clip_id}"))?;
                let mut clip = project.tracks[from_track].clips.remove(from_index);
                clip.start_sec = *to_start_sec;
                let to_track = project.track_mut(to_track_id)?;
                let insert_at = to_track
                    .clips
                    .iter()
                    .position(|c| c.start_sec > clip.start_sec)
                    .unwrap_or(to_track.clips.len());
                to_track.clips.insert(insert_at, clip);
            }
            ProjectOp::SplitClip { track_id, index, left, right, .. } => {
                let track = project.track_mut(track_id)?;
                if *index >= track.clips.len() {
                    return Err("split index out of range".to_string());
                }
                track.clips.remove(*index);
                track.clips.insert(*index, left.clone());
                track.clips.insert(*index + 1, right.clone());
            }
            ProjectOp::SetClipRange { clip_id, after_in, after_out, .. } => {
                let clip = project.clip_mut(clip_id)?;
                clip.in_sec = *after_in;
                clip.out_sec = *after_out;
            }
            ProjectOp::SetClipSpeed { clip_id, after, .. } => {
                let clip = project.clip_mut(clip_id)?;
                clip.speed = *after;
            }
            ProjectOp::AddKeyframe { clip_id, keyframe } => {
                let clip = project.clip_mut(clip_id)?;
                clip.keyframes.push(keyframe.clone());
                clip.keyframes.sort_by(|a, b| a.time_sec.partial_cmp(&b.time_sec).unwrap());
            }
            ProjectOp::RemoveKeyframe { clip_id, index, keyframe } => {
                let clip = project.clip_mut(clip_id)?;
                if *index >= clip.keyframes.len() || clip.keyframes[*index].time_sec != keyframe.time_sec {
                    return Err("keyframe index drift".to_string());
                }
                clip.keyframes.remove(*index);
            }
        }
        project.recompute_duration();
        Ok(())
    }

    pub fn invert(&self, project: &mut Project) -> Result<(), String> {
        match self {
            ProjectOp::AddTrack { index, track } => {
                ProjectOp::RemoveTrack {
                    index: *index,
                    track: track.clone(),
                }
                .apply(project)
            }
            ProjectOp::RemoveTrack { index, track } => ProjectOp::AddTrack {
                index: *index,
                track: track.clone(),
            }
            .apply(project),
            ProjectOp::AddClip { track_id, index, clip } => ProjectOp::RemoveClip {
                track_id: track_id.clone(),
                index: *index,
                clip: clip.clone(),
            }
            .apply(project),
            ProjectOp::RemoveClip { track_id, index, clip } => ProjectOp::AddClip {
                track_id: track_id.clone(),
                index: *index,
                clip: clip.clone(),
            }
            .apply(project),
            ProjectOp::MoveClip {
                clip_id,
                from_track_id,
                from_start_sec,
                ..
            } => ProjectOp::MoveClip {
                clip_id: clip_id.clone(),
                from_track_id: String::new(),
                from_start_sec: 0.0,
                to_track_id: from_track_id.clone(),
                to_start_sec: *from_start_sec,
            }
            .apply(project),
            ProjectOp::SplitClip { track_id, index, original, left, right } => {
                let track = project.track_mut(track_id)?;
                if track.clips.len() < *index + 2
                    || track.clips[*index].id != left.id
                    || track.clips[*index + 1].id != right.id
                {
                    return Err("split undo drift".to_string());
                }
                track.clips.remove(*index + 1);
                track.clips[*index] = original.clone();
                project.recompute_duration();
                Ok(())
            }
            ProjectOp::SetClipRange { clip_id, before_in, before_out, .. } => {
                ProjectOp::SetClipRange {
                    clip_id: clip_id.clone(),
                    before_in: 0.0,
                    before_out: 0.0,
                    after_in: *before_in,
                    after_out: *before_out,
                }
                .apply(project)
            }
            ProjectOp::SetClipSpeed { clip_id, before, .. } => ProjectOp::SetClipSpeed {
                clip_id: clip_id.clone(),
                before: 0.0,
                after: *before,
            }
            .apply(project),
            ProjectOp::AddKeyframe { clip_id, keyframe } => {
                let clip = project.clip_mut(clip_id)?;
                let index = clip
                    .keyframes
                    .iter()
                    .position(|k| k.time_sec == keyframe.time_sec)
                    .ok_or_else(|| "keyframe missing for undo".to_string())?;
                ProjectOp::RemoveKeyframe {
                    clip_id: clip_id.clone(),
                    index,
                    keyframe: keyframe.clone(),
                }
                .apply(project)
            }
            ProjectOp::RemoveKeyframe { clip_id, keyframe, .. } => ProjectOp::AddKeyframe {
                clip_id: clip_id.clone(),
                keyframe: keyframe.clone(),
            }
            .apply(project),
        }
    }
}

pub struct ProjectHistory {
    done: Vec<(ProjectOp, &'static str)>,
    undone: Vec<(ProjectOp, &'static str)>,
    limit: usize,
}

impl Default for ProjectHistory {
    fn default() -> Self {
        Self::new()
    }
}

impl ProjectHistory {
    pub fn new() -> Self {
        ProjectHistory {
            done: Vec::new(),
            undone: Vec::new(),
            limit: 0,
        }
    }

    pub fn with_limit(limit: usize) -> Self {
        ProjectHistory {
            done: Vec::new(),
            undone: Vec::new(),
            limit,
        }
    }

    pub fn can_undo(&self) -> bool {
        !self.done.is_empty()
    }

    pub fn can_redo(&self) -> bool {
        !self.undone.is_empty()
    }

    pub fn len(&self) -> usize {
        self.done.len()
    }

    pub fn is_empty(&self) -> bool {
        self.done.is_empty()
    }

    pub fn record(&mut self, op: ProjectOp) {
        let label = op.label();
        self.done.push((op, label));
        self.undone.clear();
        if self.limit > 0 && self.done.len() > self.limit {
            self.done.remove(0);
        }
    }

    pub fn undo(&mut self, project: &mut Project) -> Result<&'static str, String> {
        let (op, label) = self
            .done
            .last()
            .cloned()
            .ok_or_else(|| "nothing to undo".to_string())?;
        op.invert(project)?;
        self.done.pop();
        self.undone.push((op, label));
        Ok(label)
    }

    pub fn redo(&mut self, project: &mut Project) -> Result<&'static str, String> {
        let (op, label) = self
            .undone
            .last()
            .cloned()
            .ok_or_else(|| "nothing to redo".to_string())?;
        op.apply(project)?;
        self.undone.pop();
        self.done.push((op, label));
        Ok(label)
    }

    pub fn clear(&mut self) {
        self.done.clear();
        self.undone.clear();
    }
}

pub struct ProjectStore {
    path: PathBuf,
}

impl ProjectStore {
    pub fn new(path: impl Into<PathBuf>) -> Self {
        ProjectStore { path: path.into() }
    }

    pub fn path(&self) -> &Path {
        &self.path
    }

    pub fn autosave_path(&self) -> PathBuf {
        let mut name = self
            .path
            .file_name()
            .map(|n| n.to_string_lossy().to_string())
            .unwrap_or_else(|| "project.pve".to_string());
        name.push_str(".autosave");
        self.path.with_file_name(name)
    }

    pub fn save(&self, project: &Project) -> Result<(), String> {
        atomic_write(&self.path, project.to_json()?.as_bytes())
    }

    pub fn save_autosave(&self, project: &Project) -> Result<(), String> {
        atomic_write(&self.autosave_path(), project.to_json()?.as_bytes())
    }

    pub fn load(&self) -> Result<Project, String> {
        let bytes = fs::read(&self.path).map_err(|e| e.to_string())?;
        Project::from_json(std::str::from_utf8(&bytes).map_err(|e| e.to_string())?)
    }

    pub fn clear_autosave(&self) -> Result<(), String> {
        let path = self.autosave_path();
        if path.exists() {
            fs::remove_file(&path).map_err(|e| e.to_string())?;
        }
        Ok(())
    }

    pub fn recover_latest(dir: &Path) -> Option<Project> {
        let mut candidates: Vec<PathBuf> = fs::read_dir(dir)
            .ok()?
            .filter_map(|e| e.ok().map(|e| e.path()))
            .filter(|p| p.extension().map(|x| x == "autosave").unwrap_or(false))
            .collect();
        candidates.sort_by_key(|p| {
            fs::metadata(p)
                .and_then(|m| m.modified())
                .unwrap_or(std::time::SystemTime::UNIX_EPOCH)
        });
        candidates.pop().and_then(|p| {
            let bytes = fs::read(&p).ok()?;
            Project::from_json(std::str::from_utf8(&bytes).ok()?).ok()
        })
    }
}

fn atomic_write(path: &Path, bytes: &[u8]) -> Result<(), String> {
    let tmp = tmp_path_for(path);
    fs::write(&tmp, bytes).map_err(|e| e.to_string())?;
    fs::rename(&tmp, path).map_err(|e| {
        let _ = fs::remove_file(&tmp);
        e.to_string()
    })?;
    Ok(())
}

fn tmp_path_for(path: &Path) -> PathBuf {
    let mut name = path
        .file_name()
        .map(|n| n.to_string_lossy().to_string())
        .unwrap_or_else(|| "project".to_string());
    name.push_str(".tmp");
    path.with_file_name(name)
}
