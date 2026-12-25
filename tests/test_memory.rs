use pro_video_core::memory::{
    DeviceTier, MemoryBudget, MemoryError, MemoryGovernor, MemoryPressure, PreviewQuality,
    MB,
};

#[test]
fn test_budgets_match_targets() {
    let low = MemoryBudget::for_tier(DeviceTier::Low);
    assert_eq!(low.app_peak_bytes, 350 * MB);
    assert_eq!(low.ai_job_peak_bytes, 500 * MB);
    let high = MemoryBudget::for_tier(DeviceTier::High);
    assert!(high.app_peak_bytes > low.app_peak_bytes);
    assert!(high.ai_job_peak_bytes > low.ai_job_peak_bytes);
}

#[test]
fn test_allocate_and_release() {
    let mut governor = MemoryGovernor::new(DeviceTier::Low);
    assert_eq!(governor.live_bytes(), 0);
    governor.try_allocate(100 * MB).unwrap();
    assert_eq!(governor.live_bytes(), 100 * MB);
    assert_eq!(governor.headroom(), 250 * MB);
    governor.release(40 * MB);
    assert_eq!(governor.live_bytes(), 60 * MB);
    governor.release(1000 * MB);
    assert_eq!(governor.live_bytes(), 0);
}

#[test]
fn test_allocation_beyond_budget_fails() {
    let mut governor = MemoryGovernor::new(DeviceTier::Low);
    let err = governor.try_allocate(400 * MB).unwrap_err();
    match err {
        MemoryError::BudgetExceeded { requested, headroom } => {
            assert_eq!(requested, 400 * MB);
            assert_eq!(headroom, 350 * MB);
        }
        other => panic!("unexpected error: {other}"),
    }
    assert_eq!(governor.live_bytes(), 0);
}

#[test]
fn test_only_one_model_at_a_time() {
    let mut governor = MemoryGovernor::new(DeviceTier::Low);
    governor.load_ai_model("modnet", 64 * MB).unwrap();
    assert_eq!(governor.ai_model(), Some("modnet"));
    let err = governor.load_ai_model("rnnoise", 32 * MB).unwrap_err();
    match err {
        MemoryError::ModelAlreadyLoaded { current } => assert_eq!(current, "modnet"),
        other => panic!("unexpected error: {other}"),
    }
    assert_eq!(governor.ai_model_bytes(), 64 * MB);
    governor.unload_ai_model();
    assert_eq!(governor.ai_model(), None);
    assert_eq!(governor.ai_model_bytes(), 0);
    governor.load_ai_model("rnnoise", 32 * MB).unwrap();
    assert_eq!(governor.ai_model(), Some("rnnoise"));
}

#[test]
fn test_reloading_same_model_is_idempotent() {
    let mut governor = MemoryGovernor::new(DeviceTier::Low);
    governor.load_ai_model("modnet", 64 * MB).unwrap();
    governor.load_ai_model("modnet", 64 * MB).unwrap();
    assert_eq!(governor.live_bytes(), 64 * MB);
}

#[test]
fn test_model_larger_than_ai_budget_rejected() {
    let mut governor = MemoryGovernor::new(DeviceTier::Low);
    let err = governor.load_ai_model("huge", 600 * MB).unwrap_err();
    match err {
        MemoryError::ModelTooLarge { requested, limit } => {
            assert_eq!(requested, 600 * MB);
            assert_eq!(limit, 500 * MB);
        }
        other => panic!("unexpected error: {other}"),
    }
    assert_eq!(governor.ai_model(), None);
}

#[test]
fn test_quality_degrades_with_pressure() {
    let mut low = MemoryGovernor::new(DeviceTier::Low);
    assert_eq!(low.recommend_quality(), PreviewQuality::Proxy480);
    low.set_pressure(MemoryPressure::Fair);
    assert_eq!(low.recommend_quality(), PreviewQuality::Proxy360);
    low.set_pressure(MemoryPressure::Critical);
    assert_eq!(low.recommend_quality(), PreviewQuality::Proxy360);

    let mut high = MemoryGovernor::new(DeviceTier::High);
    assert_eq!(high.recommend_quality(), PreviewQuality::Full);
    high.set_pressure(MemoryPressure::Fair);
    assert_eq!(high.recommend_quality(), PreviewQuality::Proxy480);
    high.set_pressure(MemoryPressure::Critical);
    assert_eq!(high.recommend_quality(), PreviewQuality::Proxy360);
}

#[test]
fn test_critical_pressure_unloads_model() {
    let mut governor = MemoryGovernor::new(DeviceTier::Low);
    governor.load_ai_model("modnet", 64 * MB).unwrap();
    assert!(governor.on_memory_pressure(MemoryPressure::Critical));
    assert_eq!(governor.ai_model(), None);
    assert_eq!(governor.live_bytes(), 0);
    assert!(!governor.on_memory_pressure(MemoryPressure::Critical));
}

#[test]
fn test_frame_pool_slot_count_from_budget() {
    let low = MemoryBudget::for_tier(DeviceTier::Low);
    let slot = 640 * 360 * 4;
    let slots = low.frame_pool_slots(slot as u64);
    assert!(slots > 0);
    assert!(slots * slot as u64 <= low.frame_pool_bytes);
    assert!((slots + 1) * slot as u64 > low.frame_pool_bytes);
    assert_eq!(low.frame_pool_slots(0), 0);
}
