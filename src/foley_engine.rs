#[derive(Debug, Clone, Copy, PartialEq)]
pub enum FoleyCueType {
    Impact,
    Swipe,
    Footstep,
    RainAmbience,
}

#[derive(Debug, Clone, PartialEq)]
pub struct FoleyCue {
    pub time_sec: f32,
    pub cue_type: FoleyCueType,
    pub gain: f32,
}

/// Minimum spacing between two cues. A single impact that stays above the
/// threshold for several frames must be reported once, not once per frame.
const MIN_CUE_GAP_SEC: f32 = 0.25;

pub fn detect_foley_cues(motion_energies: &[f32], fps: f32, threshold: f32) -> Vec<FoleyCue> {
    if fps <= 0.0 || motion_energies.is_empty() {
        return Vec::new();
    }
    let mut cues = Vec::new();
    let mut last_cue_sec: Option<f32> = None;
    for (i, &e) in motion_energies.iter().enumerate() {
        if e < threshold {
            continue;
        }
        let t = i as f32 / fps;
        if let Some(last) = last_cue_sec {
            if t - last < MIN_CUE_GAP_SEC {
                continue;
            }
        }
        let cue_type = if e >= 0.85 {
            FoleyCueType::Impact
        } else if e >= 0.55 {
            FoleyCueType::Swipe
        } else {
            FoleyCueType::Footstep
        };
        cues.push(FoleyCue {
            time_sec: t,
            cue_type,
            gain: e.clamp(0.1, 1.0),
        });
        last_cue_sec = Some(t);
    }
    cues
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn test_foley_detects_impact_and_swipe() {
        let energies = vec![0.1, 0.9, 0.2, 0.65];
        let cues = detect_foley_cues(&energies, 2.0, 0.5);
        assert_eq!(cues.len(), 2);
        assert_eq!(cues[0].cue_type, FoleyCueType::Impact);
        assert!((cues[0].time_sec - 0.5).abs() < 1e-5);
        assert_eq!(cues[1].cue_type, FoleyCueType::Swipe);
    }

    #[test]
    fn test_foley_ignores_quiet_frames() {
        let cues = detect_foley_cues(&[0.05, 0.1, 0.2], 30.0, 0.5);
        assert!(cues.is_empty());
    }

    #[test]
    fn test_foley_debounces_sustained_energy() {
        // One loud impact across three consecutive frames -> a single cue.
        let energies = vec![0.9, 0.95, 0.99, 0.2, 0.8];
        let cues = detect_foley_cues(&energies, 10.0, 0.5);
        assert_eq!(cues.len(), 2);
        assert!((cues[0].time_sec - 0.0).abs() < 1e-5);
        assert!((cues[1].time_sec - 0.4).abs() < 1e-5);
    }
}
