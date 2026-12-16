#[derive(Debug, Clone, Copy, PartialEq)]
pub enum VoiceTone {
    Original,
    RadioWarm,
    StudioCrisp,
    DramaticDeep,
}

pub fn apply_voice_dsp(samples: &[f32], tone: VoiceTone, intensity: f32) -> Vec<f32> {
    let mix = intensity.clamp(0.0, 1.0);
    samples
        .iter()
        .map(|&s| {
            let processed = match tone {
                VoiceTone::Original => s,
                VoiceTone::RadioWarm => (s * 1.35).tanh(),
                VoiceTone::StudioCrisp => (s * 1.15).clamp(-0.95, 0.95),
                VoiceTone::DramaticDeep => (s * 1.5).tanh() * 0.92,
            };
            (s * (1.0 - mix) + processed * mix).clamp(-1.0, 1.0)
        })
        .collect()
}

pub fn compute_lipsync_aperture(samples: &[f32], window_size: usize) -> Vec<f32> {
    if samples.is_empty() || window_size == 0 {
        return Vec::new();
    }
    samples
        .chunks(window_size)
        .map(|chunk| {
            let sum_sq: f32 = chunk.iter().map(|&x| x * x).sum();
            let rms = (sum_sq / chunk.len() as f32).sqrt();
            (rms * 2.5).clamp(0.0, 1.0)
        })
        .collect()
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn test_voice_dsp_clamped() {
        let input = vec![0.0, 0.5, -0.8, 1.0];
        let out = apply_voice_dsp(&input, VoiceTone::RadioWarm, 1.0);
        assert_eq!(out.len(), 4);
        assert!(out.iter().all(|&v| (-1.0..=1.0).contains(&v)));
    }

    #[test]
    fn test_voice_zero_intensity_preserves_signal() {
        let input = vec![0.25, -0.4];
        let out = apply_voice_dsp(&input, VoiceTone::DramaticDeep, 0.0);
        assert!((out[0] - 0.25).abs() < 1e-6);
        assert!((out[1] + 0.4).abs() < 1e-6);
    }

    #[test]
    fn test_lipsync_aperture_silence_vs_loud() {
        let samples = vec![0.0, 0.0, 0.6, -0.6];
        let apertures = compute_lipsync_aperture(&samples, 2);
        assert_eq!(apertures.len(), 2);
        assert!((apertures[0] - 0.0).abs() < 1e-6);
        assert!(apertures[1] > 0.8);
    }
}
