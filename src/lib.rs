#[derive(Debug, Clone, PartialEq)]
pub struct ClipSegment {
    pub start_sec: f64,
    pub duration_sec: f64,
}

impl ClipSegment {
    pub fn new(start_sec: f64, duration_sec: f64) -> Result<Self, &'static str> {
        if start_sec < 0.0 {
            return Err("Start time negative nahi ho sakta");
        }
        if !(0.5..=5.0).contains(&duration_sec) {
            return Err("Selection rule: duration 0.5s se 5.0s ke beech honi chahiye");
        }
        Ok(Self { start_sec, duration_sec })
    }
}

pub fn cubic_bezier_ease(t: f64, p1: f64, p2: f64) -> f64 {
    let t = t.clamp(0.0, 1.0);
    let u = 1.0 - t;
    3.0 * u * u * t * p1 + 3.0 * u * t * t * p2 + t * t * t
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn test_valid_selection_segment() {
        let seg = ClipSegment::new(10.0, 3.5).unwrap();
        assert_eq!(seg.start_sec, 10.0);
        assert_eq!(seg.duration_sec, 3.5);
    }

    #[test]
    fn test_rejects_heavy_full_timeline() {
        assert!(ClipSegment::new(0.0, 25.0).is_err());
    }

    #[test]
    fn test_bezier_bounds() {
        assert!((cubic_bezier_ease(0.0, 0.25, 0.75) - 0.0).abs() < 1e-6);
        assert!((cubic_bezier_ease(1.0, 0.25, 0.75) - 1.0).abs() < 1e-6);
    }
}
