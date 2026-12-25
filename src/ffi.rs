use crate::memory::{DeviceTier, MemoryGovernor, MemoryPressure, PreviewQuality};
use crate::pool::{FrameHandle, FramePool};
use crate::project::{Project, ProjectHistory, ProjectOp, ProjectStore, SCHEMA_VERSION};
use crate::{cubic_bezier_ease, ClipSegment};
use std::path::Path;

#[no_mangle]
pub extern "C" fn pro_bezier_ease(t: f64, p1: f64, p2: f64) -> f64 {
    cubic_bezier_ease(t, p1, p2)
}

#[no_mangle]
pub extern "C" fn pro_validate_segment(start_sec: f64, duration_sec: f64) -> i32 {
    if ClipSegment::new(start_sec, duration_sec).is_ok() {
        1
    } else {
        0
    }
}

#[no_mangle]
pub extern "C" fn pro_schema_version() -> u32 {
    SCHEMA_VERSION
}

unsafe fn read_str(ptr: *const u8, len: usize) -> Result<String, String> {
    if ptr.is_null() || len == 0 {
        return Err("null or empty input".to_string());
    }
    let bytes = std::slice::from_raw_parts(ptr, len);
    std::str::from_utf8(bytes)
        .map(|s| s.to_string())
        .map_err(|e| e.to_string())
}

unsafe fn write_str(value: &str, out: *mut u8, cap: usize) -> i32 {
    if out.is_null() || cap == 0 {
        return -1;
    }
    let bytes = value.as_bytes();
    let n = bytes.len().min(cap - 1);
    std::ptr::copy_nonoverlapping(bytes.as_ptr(), out, n);
    *out.add(n) = 0;
    n as i32
}

fn pressure_from_i32(value: i32) -> Option<MemoryPressure> {
    match value {
        0 => Some(MemoryPressure::Nominal),
        1 => Some(MemoryPressure::Fair),
        2 => Some(MemoryPressure::Critical),
        _ => None,
    }
}

#[no_mangle]
pub extern "C" fn pro_memory_new(tier: i32) -> *mut MemoryGovernor {
    let tier = if tier == 0 {
        DeviceTier::Low
    } else {
        DeviceTier::High
    };
    Box::into_raw(Box::new(MemoryGovernor::new(tier)))
}

#[no_mangle]
pub extern "C" fn pro_memory_free(ptr: *mut MemoryGovernor) {
    if !ptr.is_null() {
        unsafe {
            drop(Box::from_raw(ptr));
        }
    }
}

#[no_mangle]
pub extern "C" fn pro_memory_try_allocate(ptr: *mut MemoryGovernor, bytes: u64) -> i32 {
    if ptr.is_null() {
        return -1;
    }
    unsafe { (*ptr).try_allocate(bytes).is_ok() as i32 }
}

#[no_mangle]
pub extern "C" fn pro_memory_release(ptr: *mut MemoryGovernor, bytes: u64) {
    if ptr.is_null() {
        return;
    }
    unsafe {
        (*ptr).release(bytes);
    }
}

#[no_mangle]
pub extern "C" fn pro_memory_live_bytes(ptr: *mut MemoryGovernor) -> u64 {
    if ptr.is_null() {
        return 0;
    }
    unsafe { (*ptr).live_bytes() }
}

#[no_mangle]
pub extern "C" fn pro_memory_headroom(ptr: *mut MemoryGovernor) -> u64 {
    if ptr.is_null() {
        return 0;
    }
    unsafe { (*ptr).headroom() }
}

#[no_mangle]
pub extern "C" fn pro_memory_budget_app_peak(ptr: *mut MemoryGovernor) -> u64 {
    if ptr.is_null() {
        return 0;
    }
    unsafe { (*ptr).budget().app_peak_bytes }
}

#[no_mangle]
pub extern "C" fn pro_memory_set_pressure(ptr: *mut MemoryGovernor, level: i32) -> i32 {
    if ptr.is_null() {
        return -1;
    }
    match pressure_from_i32(level) {
        Some(level) => {
            unsafe {
                (*ptr).set_pressure(level);
            }
            1
        }
        None => 0,
    }
}

#[no_mangle]
pub extern "C" fn pro_memory_recommend_quality(ptr: *mut MemoryGovernor) -> i32 {
    if ptr.is_null() {
        return -1;
    }
    let quality = unsafe { (*ptr).recommend_quality() };
    match quality {
        PreviewQuality::Proxy360 => 0,
        PreviewQuality::Proxy480 => 1,
        PreviewQuality::Full => 2,
    }
}

#[no_mangle]
pub extern "C" fn pro_memory_load_ai_model(
    ptr: *mut MemoryGovernor,
    name_ptr: *const u8,
    name_len: usize,
    bytes: u64,
) -> i32 {
    if ptr.is_null() {
        return -1;
    }
    let name = match unsafe { read_str(name_ptr, name_len) } {
        Ok(name) => name,
        Err(_) => return -1,
    };
    match unsafe { (*ptr).load_ai_model(&name, bytes) } {
        Ok(()) => 1,
        Err(_) => 0,
    }
}

#[no_mangle]
pub extern "C" fn pro_memory_unload_ai_model(ptr: *mut MemoryGovernor) -> i32 {
    if ptr.is_null() {
        return -1;
    }
    let unloaded = unsafe {
        let had = (*ptr).ai_model().is_some();
        (*ptr).unload_ai_model();
        had
    };
    unloaded as i32
}

#[no_mangle]
pub extern "C" fn pro_memory_ai_model(ptr: *mut MemoryGovernor, out: *mut u8, cap: usize) -> i32 {
    if ptr.is_null() {
        return -1;
    }
    let name = unsafe { (*ptr).ai_model().unwrap_or_default() };
    unsafe { write_str(&name, out, cap) }
}

#[no_mangle]
pub extern "C" fn pro_memory_on_pressure(ptr: *mut MemoryGovernor, level: i32) -> i32 {
    if ptr.is_null() {
        return -1;
    }
    match pressure_from_i32(level) {
        Some(level) => unsafe { (*ptr).on_memory_pressure(level) as i32 },
        None => -1,
    }
}

#[no_mangle]
pub extern "C" fn pro_frame_pool_new(capacity: u32, slot_bytes: u64) -> *mut FramePool {
    Box::into_raw(Box::new(FramePool::new(
        capacity as usize,
        slot_bytes as usize,
    )))
}

#[no_mangle]
pub extern "C" fn pro_frame_pool_free(ptr: *mut FramePool) {
    if !ptr.is_null() {
        unsafe {
            drop(Box::from_raw(ptr));
        }
    }
}

#[no_mangle]
pub extern "C" fn pro_frame_pool_acquire(ptr: *mut FramePool, out_handle: *mut u64) -> i32 {
    if ptr.is_null() || out_handle.is_null() {
        return -1;
    }
    unsafe {
        match (*ptr).acquire() {
            Some(handle) => {
                *out_handle = pack_handle(handle);
                1
            }
            None => 0,
        }
    }
}

#[no_mangle]
pub extern "C" fn pro_frame_pool_release(ptr: *mut FramePool, handle: u64) -> i32 {
    if ptr.is_null() {
        return -1;
    }
    unsafe { (*ptr).release(unpack_handle(handle)) as i32 }
}

#[no_mangle]
pub extern "C" fn pro_frame_pool_used(ptr: *mut FramePool) -> u32 {
    if ptr.is_null() {
        return 0;
    }
    unsafe { (*ptr).used_count() as u32 }
}

#[no_mangle]
pub extern "C" fn pro_frame_pool_capacity(ptr: *mut FramePool) -> u32 {
    if ptr.is_null() {
        return 0;
    }
    unsafe { (*ptr).capacity() as u32 }
}

#[no_mangle]
pub extern "C" fn pro_frame_pool_total_bytes(ptr: *mut FramePool) -> u64 {
    if ptr.is_null() {
        return 0;
    }
    unsafe { (*ptr).total_bytes() }
}

#[no_mangle]
pub extern "C" fn pro_frame_pool_try_grow(
    ptr: *mut FramePool,
    extra: u32,
    max_total_bytes: u64,
) -> i32 {
    if ptr.is_null() {
        return -1;
    }
    unsafe { (*ptr).try_grow(extra as usize, max_total_bytes) as i32 }
}

fn pack_handle(handle: FrameHandle) -> u64 {
    (handle.generation << 32) | (handle.index as u64)
}

fn unpack_handle(packed: u64) -> FrameHandle {
    FrameHandle {
        index: (packed & 0xFFFF_FFFF) as u32,
        generation: packed >> 32,
    }
}

#[no_mangle]
pub extern "C" fn pro_project_save(
    path_ptr: *const u8,
    path_len: usize,
    json_ptr: *const u8,
    json_len: usize,
) -> i32 {
    let path = match unsafe { read_str(path_ptr, path_len) } {
        Ok(path) => path,
        Err(_) => return -1,
    };
    let json = match unsafe { read_str(json_ptr, json_len) } {
        Ok(json) => json,
        Err(_) => return -1,
    };
    let project = match Project::from_json(&json) {
        Ok(project) => project,
        Err(_) => return 0,
    };
    match ProjectStore::new(path).save(&project) {
        Ok(()) => 1,
        Err(_) => 0,
    }
}

#[no_mangle]
pub extern "C" fn pro_project_load(
    path_ptr: *const u8,
    path_len: usize,
    out: *mut u8,
    cap: usize,
) -> i32 {
    let path = match unsafe { read_str(path_ptr, path_len) } {
        Ok(path) => path,
        Err(_) => return -1,
    };
    match ProjectStore::new(path).load() {
        Ok(project) => match project.to_json() {
            Ok(json) => unsafe { write_str(&json, out, cap) },
            Err(_) => 0,
        },
        Err(_) => 0,
    }
}

#[no_mangle]
pub extern "C" fn pro_project_recover(
    dir_ptr: *const u8,
    dir_len: usize,
    out: *mut u8,
    cap: usize,
) -> i32 {
    let dir = match unsafe { read_str(dir_ptr, dir_len) } {
        Ok(dir) => dir,
        Err(_) => return -1,
    };
    match ProjectStore::recover_latest(Path::new(&dir)) {
        Some(project) => match project.to_json() {
            Ok(json) => unsafe { write_str(&json, out, cap) },
            Err(_) => 0,
        },
        None => 0,
    }
}

#[no_mangle]
pub extern "C" fn pro_history_new(limit: u32) -> *mut ProjectHistory {
    let history = if limit == 0 {
        ProjectHistory::new()
    } else {
        ProjectHistory::with_limit(limit as usize)
    };
    Box::into_raw(Box::new(history))
}

#[no_mangle]
pub extern "C" fn pro_history_free(ptr: *mut ProjectHistory) {
    if !ptr.is_null() {
        unsafe {
            drop(Box::from_raw(ptr));
        }
    }
}

#[no_mangle]
pub extern "C" fn pro_history_can_undo(ptr: *mut ProjectHistory) -> i32 {
    if ptr.is_null() {
        return -1;
    }
    unsafe { (*ptr).can_undo() as i32 }
}

#[no_mangle]
pub extern "C" fn pro_history_can_redo(ptr: *mut ProjectHistory) -> i32 {
    if ptr.is_null() {
        return -1;
    }
    unsafe { (*ptr).can_redo() as i32 }
}

#[no_mangle]
pub extern "C" fn pro_history_len(ptr: *mut ProjectHistory) -> u32 {
    if ptr.is_null() {
        return 0;
    }
    unsafe { (*ptr).len() as u32 }
}

#[no_mangle]
pub extern "C" fn pro_history_apply(
    ptr: *mut ProjectHistory,
    project_ptr: *const u8,
    project_len: usize,
    op_ptr: *const u8,
    op_len: usize,
    out: *mut u8,
    cap: usize,
) -> i32 {
    if ptr.is_null() {
        return -1;
    }
    let project_json = match unsafe { read_str(project_ptr, project_len) } {
        Ok(json) => json,
        Err(_) => return -1,
    };
    let op_json = match unsafe { read_str(op_ptr, op_len) } {
        Ok(json) => json,
        Err(_) => return -1,
    };
    let mut project = match Project::from_json(&project_json) {
        Ok(project) => project,
        Err(_) => return 0,
    };
    let op = match serde_json::from_str::<ProjectOp>(&op_json) {
        Ok(op) => op,
        Err(_) => return 0,
    };
    if op.apply(&mut project).is_err() {
        return 0;
    }
    unsafe {
        (*ptr).record(op);
    }
    match project.to_json() {
        Ok(json) => unsafe { write_str(&json, out, cap) },
        Err(_) => 0,
    }
}

#[no_mangle]
pub extern "C" fn pro_history_undo(
    ptr: *mut ProjectHistory,
    project_ptr: *const u8,
    project_len: usize,
    out: *mut u8,
    cap: usize,
) -> i32 {
    history_step(ptr, project_ptr, project_len, out, cap, true)
}

#[no_mangle]
pub extern "C" fn pro_history_redo(
    ptr: *mut ProjectHistory,
    project_ptr: *const u8,
    project_len: usize,
    out: *mut u8,
    cap: usize,
) -> i32 {
    history_step(ptr, project_ptr, project_len, out, cap, false)
}

fn history_step(
    ptr: *mut ProjectHistory,
    project_ptr: *const u8,
    project_len: usize,
    out: *mut u8,
    cap: usize,
    undo: bool,
) -> i32 {
    if ptr.is_null() {
        return -1;
    }
    let project_json = match unsafe { read_str(project_ptr, project_len) } {
        Ok(json) => json,
        Err(_) => return -1,
    };
    let mut project = match Project::from_json(&project_json) {
        Ok(project) => project,
        Err(_) => return 0,
    };
    let result = unsafe {
        if undo {
            (*ptr).undo(&mut project)
        } else {
            (*ptr).redo(&mut project)
        }
    };
    if result.is_err() {
        return 0;
    }
    match project.to_json() {
        Ok(json) => unsafe { write_str(&json, out, cap) },
        Err(_) => 0,
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn test_ffi_segment_validation() {
        assert_eq!(pro_validate_segment(1.0, 3.0), 1);
        assert_eq!(pro_validate_segment(0.0, 20.0), 0);
    }

    #[test]
    fn test_ffi_bezier() {
        let v = pro_bezier_ease(0.5, 0.42, 0.58);
        assert!(v > 0.4 && v < 0.6);
    }

    #[test]
    fn test_ffi_memory_governor() {
        let governor = pro_memory_new(0);
        assert!(!governor.is_null());
        assert_eq!(pro_memory_budget_app_peak(governor), 350 * 1024 * 1024);
        assert_eq!(pro_memory_try_allocate(governor, 1024), 1);
        assert_eq!(pro_memory_live_bytes(governor), 1024);
        assert_eq!(pro_memory_headroom(governor), 350 * 1024 * 1024 - 1024);
        assert_eq!(pro_memory_load_ai_model(governor, b"modnet\0".as_ptr(), 6, 2048), 1);
        let mut name = [0u8; 32];
        assert_eq!(pro_memory_ai_model(governor, name.as_mut_ptr(), 32), 6);
        assert_eq!(pro_memory_load_ai_model(governor, b"rnnoise\0".as_ptr(), 7, 4096), 0);
        assert_eq!(pro_memory_unload_ai_model(governor), 1);
        assert_eq!(pro_memory_unload_ai_model(governor), 0);
        assert_eq!(pro_memory_set_pressure(governor, 2), 1);
        assert_eq!(pro_memory_recommend_quality(governor), 0);
        assert_eq!(pro_memory_on_pressure(governor, 1), 0);
        pro_memory_free(governor);
    }

    #[test]
    fn test_ffi_frame_pool() {
        let pool = pro_frame_pool_new(2, 4096);
        assert!(!pool.is_null());
        assert_eq!(pro_frame_pool_capacity(pool), 2);
        assert_eq!(pro_frame_pool_total_bytes(pool), 8192);
        let mut first = 0u64;
        let mut second = 0u64;
        let mut third = 0u64;
        assert_eq!(pro_frame_pool_acquire(pool, &mut first), 1);
        assert_eq!(pro_frame_pool_acquire(pool, &mut second), 1);
        assert_eq!(pro_frame_pool_acquire(pool, &mut third), 0);
        assert_eq!(pro_frame_pool_used(pool), 2);
        assert_eq!(pro_frame_pool_release(pool, first), 1);
        assert_eq!(pro_frame_pool_release(pool, first), 0);
        assert_eq!(pro_frame_pool_acquire(pool, &mut third), 1);
        assert_eq!(pro_frame_pool_try_grow(pool, 4, 24576), 1);
        assert_eq!(pro_frame_pool_try_grow(pool, 4, 24576), 0);
        pro_frame_pool_free(pool);
    }

    #[test]
    fn test_ffi_project_roundtrip() {
        let dir = std::env::temp_dir().join(format!("pve-ffi-{}", std::process::id()));
        std::fs::create_dir_all(&dir).unwrap();
        let path = dir.join("clip.pve");
        let project = Project::new("Audit", 1080, 1920, 30.0);
        let json = project.to_json().unwrap();
        let path_bytes = path.to_string_lossy().to_string();
        assert_eq!(
            pro_project_save(
                path_bytes.as_ptr(),
                path_bytes.len(),
                json.as_ptr(),
                json.len()
            ),
            1
        );
        let mut out = vec![0u8; 8192];
        let n = pro_project_load(path_bytes.as_ptr(), path_bytes.len(), out.as_mut_ptr(), 8192);
        assert!(n > 0);
        let loaded = Project::from_json(std::str::from_utf8(&out[..n as usize]).unwrap()).unwrap();
        assert_eq!(loaded.name, "Audit");
        assert_eq!(loaded.schema_version, SCHEMA_VERSION);
        let _ = std::fs::remove_dir_all(&dir);
    }

    #[test]
    fn test_ffi_history_undo_redo() {
        let history = pro_history_new(0);
        assert!(!history.is_null());
        let project = Project::new("History", 1920, 1080, 30.0);
        let track = crate::project::Track::new("t1", crate::project::TrackKind::Video, "Video");
        let op = ProjectOp::AddTrack {
            index: 0,
            track: track.clone(),
        };
        let op_json = serde_json::to_string(&op).unwrap();
        let mut out = vec![0u8; 16384];
        let project_json = project.to_json().unwrap();
        let n = pro_history_apply(
            history,
            project_json.as_ptr(),
            project_json.len(),
            op_json.as_ptr(),
            op_json.len(),
            out.as_mut_ptr(),
            16384,
        );
        assert!(n > 0);
        let mut applied = std::str::from_utf8(&out[..n as usize]).unwrap().to_string();
        assert_eq!(pro_history_len(history), 1);
        assert_eq!(pro_history_can_undo(history), 1);
        let n = pro_history_undo(
            history,
            applied.as_ptr(),
            applied.len(),
            out.as_mut_ptr(),
            16384,
        );
        assert!(n > 0);
        let undone = std::str::from_utf8(&out[..n as usize]).unwrap();
        let parsed = Project::from_json(undone).unwrap();
        assert!(parsed.tracks.is_empty());
        assert_eq!(pro_history_can_redo(history), 1);
        applied = parsed.to_json().unwrap();
        let n = pro_history_redo(
            history,
            applied.as_ptr(),
            applied.len(),
            out.as_mut_ptr(),
            16384,
        );
        assert!(n > 0);
        let redone = std::str::from_utf8(&out[..n as usize]).unwrap();
        assert_eq!(Project::from_json(redone).unwrap().tracks.len(), 1);
        pro_history_free(history);
    }
}
