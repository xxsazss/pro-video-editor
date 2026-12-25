use crate::memory::{DeviceTier, MemoryGovernor};
use crate::pool::{FrameHandle, FramePool};
use std::ffi::c_void;

type JEnv = *mut c_void;
type JObject = *mut c_void;

fn pack_handle(handle: FrameHandle) -> i64 {
    ((handle.generation << 32) | handle.index as u64) as i64
}

fn unpack_handle(packed: i64) -> FrameHandle {
    let value = packed as u64;
    FrameHandle {
        index: (value & 0xFFFF_FFFF) as u32,
        generation: value >> 32,
    }
}

#[no_mangle]
pub extern "system" fn Java_com_proeditor_pro_1video_1editor_1app_NativeCore_nativeGovernorNew(
    _env: JEnv,
    _this: JObject,
    tier: i32,
) -> i64 {
    let tier = if tier == 0 {
        DeviceTier::Low
    } else {
        DeviceTier::High
    };
    Box::into_raw(Box::new(MemoryGovernor::new(tier))) as i64
}

#[no_mangle]
pub extern "system" fn Java_com_proeditor_pro_1video_1editor_1app_NativeCore_nativeGovernorFree(
    _env: JEnv,
    _this: JObject,
    ptr: i64,
) {
    if ptr != 0 {
        unsafe {
            drop(Box::from_raw(ptr as *mut MemoryGovernor));
        }
    }
}

#[no_mangle]
pub extern "system" fn Java_com_proeditor_pro_1video_1editor_1app_NativeCore_nativeGovernorTryAllocate(
    _env: JEnv,
    _this: JObject,
    ptr: i64,
    bytes: i64,
) -> i32 {
    if ptr == 0 || bytes < 0 {
        return -1;
    }
    unsafe { (*(ptr as *mut MemoryGovernor)).try_allocate(bytes as u64).is_ok() as i32 }
}

#[no_mangle]
pub extern "system" fn Java_com_proeditor_pro_1video_1editor_1app_NativeCore_nativeGovernorRelease(
    _env: JEnv,
    _this: JObject,
    ptr: i64,
    bytes: i64,
) {
    if ptr != 0 && bytes >= 0 {
        unsafe {
            (*(ptr as *mut MemoryGovernor)).release(bytes as u64);
        }
    }
}

#[no_mangle]
pub extern "system" fn Java_com_proeditor_pro_1video_1editor_1app_NativeCore_nativeGovernorLiveBytes(
    _env: JEnv,
    _this: JObject,
    ptr: i64,
) -> i64 {
    if ptr == 0 {
        return -1;
    }
    unsafe { (*(ptr as *mut MemoryGovernor)).live_bytes() as i64 }
}

#[no_mangle]
pub extern "system" fn Java_com_proeditor_pro_1video_1editor_1app_NativeCore_nativePoolNew(
    _env: JEnv,
    _this: JObject,
    capacity: i32,
    slot_bytes: i64,
) -> i64 {
    if capacity < 0 || slot_bytes < 0 {
        return 0;
    }
    Box::into_raw(Box::new(FramePool::new(
        capacity as usize,
        slot_bytes as usize,
    ))) as i64
}

#[no_mangle]
pub extern "system" fn Java_com_proeditor_pro_1video_1editor_1app_NativeCore_nativePoolFree(
    _env: JEnv,
    _this: JObject,
    ptr: i64,
) {
    if ptr != 0 {
        unsafe {
            drop(Box::from_raw(ptr as *mut FramePool));
        }
    }
}

#[no_mangle]
pub extern "system" fn Java_com_proeditor_pro_1video_1editor_1app_NativeCore_nativePoolAcquire(
    _env: JEnv,
    _this: JObject,
    ptr: i64,
) -> i64 {
    if ptr == 0 {
        return -1;
    }
    match unsafe { (*(ptr as *mut FramePool)).acquire() } {
        Some(handle) => pack_handle(handle),
        None => -1,
    }
}

#[no_mangle]
pub extern "system" fn Java_com_proeditor_pro_1video_1editor_1app_NativeCore_nativePoolRelease(
    _env: JEnv,
    _this: JObject,
    ptr: i64,
    handle: i64,
) -> i32 {
    if ptr == 0 || handle < 0 {
        return -1;
    }
    unsafe { (*(ptr as *mut FramePool)).release(unpack_handle(handle)) as i32 }
}

#[no_mangle]
pub extern "system" fn Java_com_proeditor_pro_1video_1editor_1app_NativeCore_nativePoolUsed(
    _env: JEnv,
    _this: JObject,
    ptr: i64,
) -> i32 {
    if ptr == 0 {
        return -1;
    }
    unsafe { (*(ptr as *mut FramePool)).used_count() as i32 }
}

#[no_mangle]
pub extern "system" fn Java_com_proeditor_pro_1video_1editor_1app_NativeCore_nativePoolCapacity(
    _env: JEnv,
    _this: JObject,
    ptr: i64,
) -> i32 {
    if ptr == 0 {
        return -1;
    }
    unsafe { (*(ptr as *mut FramePool)).capacity() as i32 }
}

#[no_mangle]
pub extern "system" fn Java_com_proeditor_pro_1video_1editor_1app_NativeCore_nativePoolTotalBytes(
    _env: JEnv,
    _this: JObject,
    ptr: i64,
) -> i64 {
    if ptr == 0 {
        return -1;
    }
    unsafe { (*(ptr as *mut FramePool)).total_bytes() as i64 }
}

#[no_mangle]
pub extern "system" fn Java_com_proeditor_pro_1video_1editor_1app_NativeCore_nativePoolSlotBytes(
    _env: JEnv,
    _this: JObject,
    ptr: i64,
) -> i64 {
    if ptr == 0 {
        return -1;
    }
    unsafe { (*(ptr as *mut FramePool)).slot_bytes() as i64 }
}
