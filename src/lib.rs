use std::f64::consts::PI;

pub mod audio_dsp;
pub mod ffi;
pub mod foley_engine;
pub mod jni;
pub mod memory;
pub mod pool;
pub mod project;
pub mod stream;
pub mod timeline;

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
        Ok(Self {
            start_sec,
            duration_sec,
        })
    }
}

pub fn cubic_bezier_ease(t: f64, p1: f64, p2: f64) -> f64 {
    let t = t.clamp(0.0, 1.0);
    let u = 1.0 - t;
    3.0 * u * u * t * p1 + 3.0 * u * t * t * p2 + t * t * t
}

#[derive(Debug, Clone, Copy, PartialEq)]
pub enum MotionPreset {
    HeadNod,
    EyeBlink,
    HairWind,
    Breathing,
}

#[derive(Debug, Clone, Copy, PartialEq)]
pub struct MeshVertex {
    pub x: f64,
    pub y: f64,
}

pub struct PuppeteerRig {
    pub cols: usize,
    pub rows: usize,
}

impl PuppeteerRig {
    pub fn new(cols: usize, rows: usize) -> Self {
        Self {
            cols: cols.max(2),
            rows: rows.max(2),
        }
    }

    pub fn deform_frame(&self, preset: MotionPreset, t: f64, intensity: f64) -> Vec<MeshVertex> {
        let ease = cubic_bezier_ease(t, 0.42, 0.58);
        let amp = intensity.clamp(0.0, 1.0);
        let mut out = Vec::with_capacity(self.cols * self.rows);

        for r in 0..self.rows {
            let ny = r as f64 / (self.rows - 1) as f64;
            for c in 0..self.cols {
                let nx = c as f64 / (self.cols - 1) as f64;
                let (mut dx, mut dy) = (0.0, 0.0);

                match preset {
                    MotionPreset::HeadNod => {
                        let weight = 1.0 - ny;
                        dy = (ease * PI).sin() * 0.08 * amp * weight;
                    }
                    MotionPreset::EyeBlink => {
                        if (0.25..=0.45).contains(&ny) {
                            dy = (ease * PI).sin() * 0.05 * amp;
                        }
                    }
                    MotionPreset::HairWind => {
                        let wave = (ease * 2.0 * PI + ny * 3.0).sin();
                        dx = wave * 0.06 * amp * (1.0 - ny * 0.5);
                    }
                    MotionPreset::Breathing => {
                        let scale = (ease * PI).sin() * 0.04 * amp;
                        dy = (ny - 0.5) * scale;
                    }
                }
                out.push(MeshVertex {
                    x: nx + dx,
                    y: ny + dy,
                });
            }
        }
        out
    }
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

    #[test]
    fn test_puppeteer_grid_count() {
        let rig = PuppeteerRig::new(4, 4);
        let frame = rig.deform_frame(MotionPreset::HeadNod, 0.5, 1.0);
        assert_eq!(frame.len(), 16);
    }

    #[test]
    fn test_puppeteer_zero_intensity_no_displacement() {
        let rig = PuppeteerRig::new(3, 3);
        let frame = rig.deform_frame(MotionPreset::HairWind, 0.5, 0.0);
        assert!((frame[0].x - 0.0).abs() < 1e-6);
        assert!((frame[8].y - 1.0).abs() < 1e-6);
    }

    #[test]
    fn test_hair_wind_displaces_top_vertices() {
        let rig = PuppeteerRig::new(3, 3);
        let frame = rig.deform_frame(MotionPreset::HairWind, 0.25, 1.0);
        assert!(frame[0].x.abs() > 0.001);
    }
}
