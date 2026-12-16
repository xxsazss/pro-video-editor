use crate::{cubic_bezier_ease, ClipSegment};

#[no_mangle]
pub extern "C" fn pro_bezier_ease(t: f64, p1: f64, p2: f64) -> f64 {
    cubic_bezier_ease(t, p1, p2)
}

#[no_mangle]
pub extern "C" fn pro_validate_segment(start_sec: f64, duration_sec: f64) -> i32 {
    if ClipSegment::new(start_sec, duration_sec).is_ok() {
        1
    } else {
        0
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn test_ffi_segment_validation() {
        assert_eq!(pro_validate_segment(1.0, 3.0), 1);
        assert_eq!(pro_validate_segment(0.0, 20.0), 0);
    }

    #[test]
    fn test_ffi_bezier() {
        let v = pro_bezier_ease(0.5, 0.42, 0.58);
        assert!(v > 0.4 && v < 0.6);
    }
}
