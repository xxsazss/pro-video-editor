use crate::cubic_bezier_ease;

#[derive(Debug, Clone, Copy, PartialEq)]
pub enum TrackKind {
    Video,
    MotionFx,
    RotoMask,
    AudioFoley,
}

#[derive(Debug, Clone, PartialEq)]
pub struct Keyframe {
    pub time_sec: f64,
    pub value: f64,
    pub p1: f64,
    pub p2: f64,
}

pub fn evaluate_track_at(keyframes: &[Keyframe], time_sec: f64) -> f64 {
    if keyframes.is_empty() {
        return 0.0;
    }
    // Keyframes are normally appended in order, but a project loaded from
    // disk can hand us an unsorted list; interpolation needs ascending times.
    let mut sorted: Vec<&Keyframe> = keyframes.iter().collect();
    sorted.sort_by(|a, b| {
        a.time_sec
            .partial_cmp(&b.time_sec)
            .unwrap_or(std::cmp::Ordering::Equal)
    });

    let first = sorted[0];
    if time_sec <= first.time_sec {
        return first.value;
    }
    let last = sorted[sorted.len() - 1];
    if time_sec >= last.time_sec {
        return last.value;
    }
    for win in sorted.windows(2) {
        let a = win[0];
        let b = win[1];
        if time_sec >= a.time_sec && time_sec <= b.time_sec {
            let span = (b.time_sec - a.time_sec).max(1e-6);
            let t = (time_sec - a.time_sec) / span;
            let eased = cubic_bezier_ease(t, b.p1, b.p2);
            return a.value + (b.value - a.value) * eased;
        }
    }
    last.value
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn test_keyframe_linear_midpoint() {
        let kfs = vec![
            Keyframe { time_sec: 0.0, value: 0.0, p1: 0.33, p2: 0.67 },
            Keyframe { time_sec: 2.0, value: 100.0, p1: 0.33, p2: 0.67 },
        ];
        let mid = evaluate_track_at(&kfs, 1.0);
        assert!((mid - 50.0).abs() < 1.0);
    }

    #[test]
    fn test_keyframe_clamps_outside_bounds() {
        let kfs = vec![
            Keyframe { time_sec: 1.0, value: 10.0, p1: 0.42, p2: 0.58 },
            Keyframe { time_sec: 3.0, value: 90.0, p1: 0.42, p2: 0.58 },
        ];
        assert!((evaluate_track_at(&kfs, 0.2) - 10.0).abs() < 1e-6);
        assert!((evaluate_track_at(&kfs, 4.5) - 90.0).abs() < 1e-6);
    }

    #[test]
    fn test_unsorted_keyframes_still_interpolate() {
        let kfs = vec![
            Keyframe { time_sec: 3.0, value: 90.0, p1: 0.42, p2: 0.58 },
            Keyframe { time_sec: 1.0, value: 10.0, p1: 0.42, p2: 0.58 },
        ];
        assert!((evaluate_track_at(&kfs, 2.0) - 50.0).abs() < 1.0);
        assert!((evaluate_track_at(&kfs, 0.5) - 10.0).abs() < 1e-6);
    }
}
