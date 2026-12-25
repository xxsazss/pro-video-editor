use pro_video_core::pool::FramePool;

#[test]
fn test_pool_capacity_and_bytes() {
    let pool = FramePool::new(4, 4096);
    assert_eq!(pool.capacity(), 4);
    assert_eq!(pool.slot_bytes(), 4096);
    assert_eq!(pool.total_bytes(), 16384);
    assert_eq!(pool.used_count(), 0);
}

#[test]
fn test_acquire_until_exhausted_then_release_reuses() {
    let mut pool = FramePool::new(2, 1024);
    let a = pool.acquire().unwrap();
    let b = pool.acquire().unwrap();
    assert_eq!(pool.used_count(), 2);
    assert!(pool.acquire().is_none());
    assert!(pool.is_live(a));
    assert!(pool.release(a));
    assert!(!pool.is_live(a));
    assert_eq!(pool.used_count(), 1);
    let c = pool.acquire().unwrap();
    assert_eq!(a.index, c.index);
    assert_ne!(a.generation, c.generation);
    assert!(pool.is_live(b));
    assert!(pool.is_live(c));
}

#[test]
fn test_stale_handle_is_rejected() {
    let mut pool = FramePool::new(1, 512);
    let first = pool.acquire().unwrap();
    assert!(pool.release(first));
    let second = pool.acquire().unwrap();
    assert_eq!(first.index, second.index);
    assert_ne!(first.generation, second.generation);
    assert!(!pool.release(first));
    assert!(pool.release(second));
    assert!(!pool.release(second));
}

#[test]
fn test_try_grow_respects_byte_cap() {
    let mut pool = FramePool::new(2, 1024);
    assert!(pool.try_grow(2, 4096));
    assert_eq!(pool.capacity(), 4);
    assert_eq!(pool.total_bytes(), 4096);
    assert!(!pool.try_grow(1, 4096));
    assert_eq!(pool.capacity(), 4);
    assert!(pool.try_grow(1, 5120));
    assert_eq!(pool.capacity(), 5);
}

#[test]
fn test_clear_returns_all_slots() {
    let mut pool = FramePool::new(3, 256);
    let handles: Vec<_> = (0..3).map(|_| pool.acquire().unwrap()).collect();
    assert_eq!(pool.used_count(), 3);
    pool.clear();
    assert_eq!(pool.used_count(), 0);
    assert!(pool.acquire().is_some());
    for handle in handles {
        assert!(!pool.is_live(handle));
    }
}

#[test]
fn test_generation_wraparound_does_not_alias() {
    let mut pool = FramePool::new(1, 64);
    let first = pool.acquire().unwrap();
    pool.release(first);
    let mut current = pool.acquire().unwrap();
    for _ in 0..3 {
        let stale = current;
        pool.release(stale);
        current = pool.acquire().unwrap();
    }
    assert_ne!(first.generation, current.generation);
    assert!(!pool.release(first));
    assert!(pool.release(current));
}
