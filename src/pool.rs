#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub struct FrameHandle {
    pub index: u32,
    pub generation: u64,
}

pub struct FramePool {
    slot_bytes: usize,
    used: Vec<bool>,
    generations: Vec<u64>,
    free: Vec<usize>,
}

impl FramePool {
    pub fn new(capacity: usize, slot_bytes: usize) -> Self {
        let mut free = Vec::with_capacity(capacity);
        for index in (0..capacity).rev() {
            free.push(index);
        }
        FramePool {
            slot_bytes,
            used: vec![false; capacity],
            generations: vec![0; capacity],
            free,
        }
    }

    pub fn capacity(&self) -> usize {
        self.used.len()
    }

    pub fn slot_bytes(&self) -> usize {
        self.slot_bytes
    }

    pub fn total_bytes(&self) -> u64 {
        self.capacity() as u64 * self.slot_bytes as u64
    }

    pub fn used_count(&self) -> usize {
        self.used.iter().filter(|used| **used).count()
    }

    pub fn acquire(&mut self) -> Option<FrameHandle> {
        let index = self.free.pop()?;
        self.used[index] = true;
        Some(FrameHandle {
            index: index as u32,
            generation: self.generations[index],
        })
    }

    pub fn release(&mut self, handle: FrameHandle) -> bool {
        let index = handle.index as usize;
        if index >= self.used.len() {
            return false;
        }
        if !self.used[index] || self.generations[index] != handle.generation {
            return false;
        }
        self.used[index] = false;
        self.generations[index] = self.generations[index].wrapping_add(1);
        self.free.push(index);
        true
    }

    pub fn is_live(&self, handle: FrameHandle) -> bool {
        let index = handle.index as usize;
        index < self.used.len()
            && self.used[index]
            && self.generations[index] == handle.generation
    }

    pub fn try_grow(&mut self, extra: usize, max_total_bytes: u64) -> bool {
        if extra == 0 {
            return true;
        }
        let new_total = (self.capacity() + extra) as u64 * self.slot_bytes as u64;
        if new_total > max_total_bytes {
            return false;
        }
        let old = self.used.len();
        self.used.resize(old + extra, false);
        self.generations.resize(old + extra, 0);
        for index in (old..old + extra).rev() {
            self.free.push(index);
        }
        true
    }

    pub fn clear(&mut self) {
        for index in 0..self.used.len() {
            self.used[index] = false;
            self.generations[index] = self.generations[index].wrapping_add(1);
        }
        self.free.clear();
        for index in (0..self.used.len()).rev() {
            self.free.push(index);
        }
    }
}
