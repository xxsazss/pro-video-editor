use pro_video_core::memory::{DeviceTier, MemoryGovernor, MB};
use pro_video_core::pool::FramePool;
use pro_video_core::stream::{frame_checksum, FrameStreamProcessor, StreamError};

fn processor(capacity: usize, slot_bytes: usize) -> FrameStreamProcessor {
    FrameStreamProcessor::new(
        MemoryGovernor::new(DeviceTier::Low),
        FramePool::new(capacity, slot_bytes),
    )
}

#[test]
fn test_frames_are_recycled_over_long_clip() {
    let slot = 64 * 1024usize;
    let mut stream = processor(4, slot);
    let frame = vec![0xABu8; slot];
    let stats = stream.run(std::iter::repeat(frame.as_slice()).take(10_000));
    assert_eq!(stats.frames_processed, 10_000);
    assert_eq!(stats.frames_dropped, 0);
    assert_eq!(stats.frames_failed, 0);
    assert_eq!(stats.peak_used_slots, 1);
    assert_eq!(stream.pool().used_count(), 0);
    assert_eq!(stream.governor().live_bytes(), 0);
    assert_eq!(stream.pool().total_bytes(), 4 * slot as u64);
    assert_eq!(stream.scratch_len(), slot);
}

#[test]
fn test_peak_memory_does_not_grow_with_clip_length() {
    let slot = 32 * 1024usize;
    let frame = vec![7u8; slot];
    let mut peaks = Vec::new();
    for count in [10usize, 1_000, 10_000] {
        let mut stream = processor(4, slot);
        let stats = stream.run(std::iter::repeat(frame.as_slice()).take(count));
        assert_eq!(stats.frames_processed, count as u64);
        assert_eq!(stream.governor().live_bytes(), 0);
        peaks.push(stats.peak_live_bytes);
    }
    assert!(peaks.iter().all(|peak| *peak == slot as u64));
}

#[test]
fn test_oversized_frame_is_truncated_to_slot() {
    let mut stream = processor(2, 16);
    let big = vec![9u8; 1000];
    let checksum = stream.process_frame_bytes(&big).unwrap();
    assert_eq!(checksum, frame_checksum(&big[..16]));
    assert_eq!(stream.scratch_len(), 16);
    assert_eq!(stream.governor().live_bytes(), 0);
    assert_eq!(stream.pool().used_count(), 0);
}

#[test]
fn test_budget_denial_drops_frame_without_leaking() {
    let mut stream = processor(4, 2 * 1024 * 1024);
    stream.governor_mut().try_allocate(349 * MB).unwrap();
    let frame = vec![1u8; 1024];
    let err = stream.process_frame_bytes(&frame).unwrap_err();
    assert!(matches!(err, StreamError::BudgetExceeded(_)));
    assert_eq!(stream.stats().frames_dropped, 1);
    assert_eq!(stream.stats().frames_processed, 0);
    assert_eq!(stream.governor().live_bytes(), 349 * MB);
    assert_eq!(stream.pool().used_count(), 0);
    stream.governor_mut().release(349 * MB);
    stream.process_frame_bytes(&frame).unwrap();
    assert_eq!(stream.governor().live_bytes(), 0);
}

#[test]
fn test_work_error_releases_slot_and_budget() {
    let mut stream = processor(2, 4096);
    let frame = vec![3u8; 4096];
    let err = stream
        .process_frame(&frame, |_| Err("decode failed".to_string()))
        .unwrap_err();
    assert!(matches!(err, StreamError::Work(_)));
    assert_eq!(stream.stats().frames_failed, 1);
    assert_eq!(stream.governor().live_bytes(), 0);
    assert_eq!(stream.pool().used_count(), 0);
    stream.process_frame_bytes(&frame).unwrap();
    assert_eq!(stream.stats().frames_processed, 1);
}

#[test]
fn test_zero_capacity_pool_drops_every_frame() {
    let mut stream = processor(0, 4096);
    let frame = vec![5u8; 128];
    let err = stream.process_frame_bytes(&frame).unwrap_err();
    assert!(matches!(err, StreamError::PoolExhausted));
    assert_eq!(stream.stats().frames_dropped, 1);
    assert_eq!(stream.governor().live_bytes(), 0);
}

#[test]
fn test_checksum_is_deterministic() {
    assert_eq!(frame_checksum(b"frame"), frame_checksum(b"frame"));
    assert_ne!(frame_checksum(b"frame"), frame_checksum(b"framf"));
    assert_eq!(frame_checksum(b""), 0xcbf2_9ce4_8422_2325);
}
