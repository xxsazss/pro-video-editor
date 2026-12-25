use crate::memory::{MemoryError, MemoryGovernor};
use crate::pool::FramePool;
use std::fmt;

pub fn frame_checksum(bytes: &[u8]) -> u64 {
    let mut hash: u64 = 0xcbf2_9ce4_8422_2325;
    for &byte in bytes {
        hash ^= byte as u64;
        hash = hash.wrapping_mul(0x0000_0100_0000_01b3);
    }
    hash
}

#[derive(Debug, Clone)]
pub enum StreamError {
    PoolExhausted,
    BudgetExceeded(MemoryError),
    Work(String),
}

impl fmt::Display for StreamError {
    fn fmt(&self, f: &mut fmt::Formatter<'_>) -> fmt::Result {
        match self {
            StreamError::PoolExhausted => write!(f, "frame pool exhausted"),
            StreamError::BudgetExceeded(e) => write!(f, "{e}"),
            StreamError::Work(msg) => write!(f, "frame work failed: {msg}"),
        }
    }
}

impl std::error::Error for StreamError {}

#[derive(Debug, Clone, Copy, PartialEq, Eq, Default)]
pub struct StreamStats {
    pub frames_processed: u64,
    pub frames_dropped: u64,
    pub frames_failed: u64,
    pub peak_live_bytes: u64,
    pub peak_used_slots: u32,
}

pub struct FrameStreamProcessor {
    governor: MemoryGovernor,
    pool: FramePool,
    scratch: Vec<u8>,
    stats: StreamStats,
}

struct LeaseGuard<'a> {
    pool: &'a mut FramePool,
    governor: &'a mut MemoryGovernor,
    handle: crate::pool::FrameHandle,
    slot_bytes: u64,
    released: bool,
}

impl<'a> LeaseGuard<'a> {
    fn release(mut self) {
        self.release_inner();
    }

    fn release_inner(&mut self) {
        if !self.released {
            self.pool.release(self.handle);
            self.governor.release(self.slot_bytes);
            self.released = true;
        }
    }
}

impl<'a> Drop for LeaseGuard<'a> {
    fn drop(&mut self) {
        self.release_inner();
    }
}

impl FrameStreamProcessor {
    pub fn new(governor: MemoryGovernor, pool: FramePool) -> Self {
        let slot_bytes = pool.slot_bytes();
        FrameStreamProcessor {
            governor,
            pool,
            scratch: vec![0u8; slot_bytes],
            stats: StreamStats::default(),
        }
    }

    pub fn governor(&self) -> &MemoryGovernor {
        &self.governor
    }

    pub fn governor_mut(&mut self) -> &mut MemoryGovernor {
        &mut self.governor
    }

    pub fn pool(&self) -> &FramePool {
        &self.pool
    }

    pub fn stats(&self) -> StreamStats {
        self.stats
    }

    pub fn scratch_len(&self) -> usize {
        self.scratch.len()
    }

    pub fn process_frame<F>(&mut self, frame: &[u8], work: F) -> Result<u64, StreamError>
    where
        F: FnOnce(&[u8]) -> Result<(), String>,
    {
        let slot_bytes = self.pool.slot_bytes() as u64;
        let handle = match self.pool.acquire() {
            Some(handle) => handle,
            None => {
                self.stats.frames_dropped += 1;
                return Err(StreamError::PoolExhausted);
            }
        };
        if let Err(e) = self.governor.try_allocate(slot_bytes) {
            self.pool.release(handle);
            self.stats.frames_dropped += 1;
            return Err(StreamError::BudgetExceeded(e));
        }
        let lease = LeaseGuard {
            pool: &mut self.pool,
            governor: &mut self.governor,
            handle,
            slot_bytes,
            released: false,
        };
        let live = lease.governor.live_bytes();
        if live > self.stats.peak_live_bytes {
            self.stats.peak_live_bytes = live;
        }
        let used = lease.pool.used_count() as u32;
        if used > self.stats.peak_used_slots {
            self.stats.peak_used_slots = used;
        }
        let copied = frame.len().min(self.scratch.len());
        self.scratch[..copied].copy_from_slice(&frame[..copied]);
        let checksum = frame_checksum(&self.scratch[..copied]);
        let result = work(&self.scratch[..copied]);
        lease.release();
        match result {
            Ok(()) => {
                self.stats.frames_processed += 1;
                Ok(checksum)
            }
            Err(msg) => {
                self.stats.frames_failed += 1;
                Err(StreamError::Work(msg))
            }
        }
    }

    pub fn process_frame_bytes(&mut self, frame: &[u8]) -> Result<u64, StreamError> {
        self.process_frame(frame, |_| Ok(()))
    }

    pub fn run<'a, I>(&mut self, frames: I) -> StreamStats
    where
        I: IntoIterator<Item = &'a [u8]>,
    {
        for frame in frames {
            let _ = self.process_frame_bytes(frame);
        }
        self.stats
    }
}
