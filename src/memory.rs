use std::fmt;

pub const MB: u64 = 1024 * 1024;

#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub enum DeviceTier {
    Low,
    High,
}

#[derive(Debug, Clone, Copy, PartialEq, Eq, PartialOrd, Ord)]
pub enum MemoryPressure {
    Nominal,
    Fair,
    Critical,
}

#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub enum PreviewQuality {
    Proxy360,
    Proxy480,
    Full,
}

#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub struct MemoryBudget {
    pub app_peak_bytes: u64,
    pub ai_job_peak_bytes: u64,
    pub frame_pool_bytes: u64,
    pub proxy_cache_bytes: u64,
}

impl MemoryBudget {
    pub const LOW_2GB: MemoryBudget = MemoryBudget {
        app_peak_bytes: 350 * MB,
        ai_job_peak_bytes: 500 * MB,
        frame_pool_bytes: 24 * MB,
        proxy_cache_bytes: 48 * MB,
    };

    pub const HIGH_8GB: MemoryBudget = MemoryBudget {
        app_peak_bytes: 768 * MB,
        ai_job_peak_bytes: 1536 * MB,
        frame_pool_bytes: 96 * MB,
        proxy_cache_bytes: 192 * MB,
    };

    pub fn for_tier(tier: DeviceTier) -> Self {
        match tier {
            DeviceTier::Low => MemoryBudget::LOW_2GB,
            DeviceTier::High => MemoryBudget::HIGH_8GB,
        }
    }

    pub fn frame_pool_slots(&self, slot_bytes: u64) -> u64 {
        if slot_bytes == 0 {
            return 0;
        }
        self.frame_pool_bytes / slot_bytes
    }
}

#[derive(Debug, Clone, PartialEq, Eq)]
pub enum MemoryError {
    BudgetExceeded { requested: u64, headroom: u64 },
    ModelAlreadyLoaded { current: String },
    ModelTooLarge { requested: u64, limit: u64 },
}

impl fmt::Display for MemoryError {
    fn fmt(&self, f: &mut fmt::Formatter<'_>) -> fmt::Result {
        match self {
            MemoryError::BudgetExceeded { requested, headroom } => write!(
                f,
                "allocation of {requested} bytes exceeds headroom of {headroom} bytes"
            ),
            MemoryError::ModelAlreadyLoaded { current } => {
                write!(f, "another model is already loaded: {current}")
            }
            MemoryError::ModelTooLarge { requested, limit } => {
                write!(f, "model needs {requested} bytes, limit is {limit} bytes")
            }
        }
    }
}

impl std::error::Error for MemoryError {}

pub struct MemoryGovernor {
    tier: DeviceTier,
    budget: MemoryBudget,
    live_bytes: u64,
    ai_model: Option<(String, u64)>,
    pressure: MemoryPressure,
}

impl MemoryGovernor {
    pub fn new(tier: DeviceTier) -> Self {
        MemoryGovernor {
            tier,
            budget: MemoryBudget::for_tier(tier),
            live_bytes: 0,
            ai_model: None,
            pressure: MemoryPressure::Nominal,
        }
    }

    pub fn from_parts(tier: DeviceTier, budget: MemoryBudget) -> Self {
        MemoryGovernor {
            tier,
            budget,
            live_bytes: 0,
            ai_model: None,
            pressure: MemoryPressure::Nominal,
        }
    }

    pub fn tier(&self) -> DeviceTier {
        self.tier
    }

    pub fn budget(&self) -> MemoryBudget {
        self.budget
    }

    pub fn pressure(&self) -> MemoryPressure {
        self.pressure
    }

    pub fn live_bytes(&self) -> u64 {
        self.live_bytes
    }

    pub fn headroom(&self) -> u64 {
        self.budget.app_peak_bytes.saturating_sub(self.live_bytes)
    }

    pub fn try_allocate(&mut self, bytes: u64) -> Result<(), MemoryError> {
        let headroom = self.headroom();
        if bytes > headroom {
            return Err(MemoryError::BudgetExceeded {
                requested: bytes,
                headroom,
            });
        }
        self.live_bytes += bytes;
        Ok(())
    }

    pub fn release(&mut self, bytes: u64) {
        self.live_bytes = self.live_bytes.saturating_sub(bytes);
    }

    pub fn set_pressure(&mut self, pressure: MemoryPressure) {
        self.pressure = pressure;
    }

    pub fn recommend_quality(&self) -> PreviewQuality {
        match (self.pressure, self.tier) {
            (MemoryPressure::Critical, _) => PreviewQuality::Proxy360,
            (MemoryPressure::Fair, DeviceTier::Low) => PreviewQuality::Proxy360,
            (MemoryPressure::Fair, DeviceTier::High) => PreviewQuality::Proxy480,
            (MemoryPressure::Nominal, DeviceTier::Low) => PreviewQuality::Proxy480,
            (MemoryPressure::Nominal, DeviceTier::High) => PreviewQuality::Full,
        }
    }

    pub fn ai_model(&self) -> Option<&str> {
        self.ai_model.as_ref().map(|(name, _)| name.as_str())
    }

    pub fn ai_model_bytes(&self) -> u64 {
        self.ai_model.as_ref().map(|(_, bytes)| *bytes).unwrap_or(0)
    }

    pub fn load_ai_model(&mut self, name: &str, bytes: u64) -> Result<(), MemoryError> {
        if let Some((current, _)) = &self.ai_model {
            if current == name {
                return Ok(());
            }
            return Err(MemoryError::ModelAlreadyLoaded {
                current: current.clone(),
            });
        }
        if bytes > self.budget.ai_job_peak_bytes {
            return Err(MemoryError::ModelTooLarge {
                requested: bytes,
                limit: self.budget.ai_job_peak_bytes,
            });
        }
        let headroom = self.headroom();
        if bytes > headroom {
            return Err(MemoryError::BudgetExceeded {
                requested: bytes,
                headroom,
            });
        }
        self.live_bytes += bytes;
        self.ai_model = Some((name.to_string(), bytes));
        Ok(())
    }

    pub fn unload_ai_model(&mut self) {
        if let Some((_, bytes)) = self.ai_model.take() {
            self.release(bytes);
        }
    }

    pub fn on_memory_pressure(&mut self, level: MemoryPressure) -> bool {
        self.pressure = level;
        if level == MemoryPressure::Critical && self.ai_model.is_some() {
            self.unload_ai_model();
            return true;
        }
        false
    }
}
