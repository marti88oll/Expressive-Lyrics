//! Real-time WSOLA time-stretcher (pitch-preserving) plus a plain resampling path (pitch follows speed).
//! Operates on interleaved stereo f32. rate < 1.0 slows down, rate > 1.0 speeds up.

pub const HOP: usize = 1024; // output hop (frames); window = 2*HOP
const TOL: i64 = 512; // search tolerance (frames)

pub struct Stretcher {
    pos: f64,
    prev_start: Option<i64>,
    fade: Vec<f32>,
}

fn at(a: &[f32], frame: i64, ch: usize) -> f32 {
    if frame < 0 {
        return 0.0;
    }
    a.get(frame as usize * 2 + ch).copied().unwrap_or(0.0)
}

impl Default for Stretcher {
    fn default() -> Self {
        Self::new()
    }
}

impl Stretcher {
    pub fn new() -> Self {
        // sin^2 ramp: up[i] + down[i] == 1
        let fade = (0..HOP)
            .map(|i| {
                let s = (std::f32::consts::FRAC_PI_2 * i as f32 / HOP as f32).sin();
                s * s
            })
            .collect();
        Stretcher { pos: 0.0, prev_start: None, fade }
    }

    pub fn position(&self) -> f64 {
        self.pos
    }

    pub fn set_position(&mut self, frame: f64) {
        self.pos = frame.max(0.0);
        self.prev_start = None;
    }

    /// Lightweight alternative to [`process`]: reads the source at `rate` source frames per output frame with linear
    /// interpolation, so speed and pitch change together. Appends exactly HOP stereo frames and advances the
    /// position by `rate * HOP` source frames.
    pub fn resample(&mut self, audio: &[f32], rate: f64, out: &mut Vec<f32>) {
        let rate = rate.clamp(0.1, 4.0);
        self.prev_start = None;
        for i in 0..HOP {
            let p = self.pos + rate * i as f64;
            let idx = p.floor() as i64;
            let frac = (p - idx as f64) as f32;
            for ch in 0..2 {
                let a = at(audio, idx, ch);
                let b = at(audio, idx + 1, ch);
                out.push(a + (b - a) * frac);
            }
        }
        self.pos += rate * HOP as f64;
    }

    /// Appends exactly HOP stereo frames (2*HOP samples) to `out`.
    pub fn process(&mut self, audio: &[f32], rate: f64, out: &mut Vec<f32>) {
        let rate = rate.clamp(0.1, 4.0);
        let target = self.pos.round() as i64;
        let start = match self.prev_start {
            None => target,
            Some(prev) => {
                let natural = prev + HOP as i64;
                // Search around the target for the segment that best continues the previous window.
                let mut best = target;
                let mut best_score = f32::MIN;
                let step = 2; // coarse search step (frames); refined below
                let score = |s: i64| -> f32 {
                    let mut acc = 0.0f32;
                    let mut i = 0usize;
                    while i < HOP {
                        let a = at(audio, natural + i as i64, 0) + at(audio, natural + i as i64, 1);
                        let b = at(audio, s + i as i64, 0) + at(audio, s + i as i64, 1);
                        acc += a * b;
                        i += 2;
                    }
                    acc
                };
                let mut s = target - TOL;
                while s <= target + TOL {
                    let sc = score(s);
                    if sc > best_score {
                        best_score = sc;
                        best = s;
                    }
                    s += step;
                }
                let coarse = best;
                for s in (coarse - step + 1)..(coarse + step) {
                    let sc = score(s);
                    if sc > best_score {
                        best_score = sc;
                        best = s;
                    }
                }
                best
            }
        };
        for i in 0..HOP {
            let f = start + i as i64;
            for ch in 0..2 {
                let new = at(audio, f, ch);
                let v = match self.prev_start {
                    None => new,
                    Some(prev) => {
                        let old = at(audio, prev + (HOP + i) as i64, ch);
                        old * (1.0 - self.fade[i]) + new * self.fade[i]
                    }
                };
                out.push(v);
            }
        }
        self.prev_start = Some(start);
        self.pos += rate * HOP as f64;
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    fn sine(freq: f32, sr: u32, secs: f32) -> Vec<f32> {
        let n = (sr as f32 * secs) as usize;
        (0..n)
            .flat_map(|i| {
                let v = (2.0 * std::f32::consts::PI * freq * i as f32 / sr as f32).sin() * 0.5;
                [v, v]
            })
            .collect()
    }

    fn crossings(out: &[f32]) -> usize {
        out.chunks_exact(2).map(|f| f[0]).collect::<Vec<_>>().windows(2).filter(|w| w[0] < 0.0 && w[1] >= 0.0).count()
    }

    #[test]
    fn resampling_changes_pitch_with_speed() {
        let sr = 44100;
        let audio = sine(441.0, sr, 4.0);
        let mut st = Stretcher::new();
        let mut out = Vec::new();
        for _ in 0..40 {
            st.resample(&audio, 2.0, &mut out);
        }
        // 40 hops of 1024 frames at 2x: 441 Hz plays as ~882 Hz
        let secs = out.len() as f32 / 2.0 / sr as f32;
        let hz = crossings(&out) as f32 / secs;
        assert!((hz - 882.0).abs() < 25.0, "got {hz} Hz");
        assert!((st.position() - 40.0 * 2.0 * HOP as f64).abs() < 1e-6);
    }

    #[test]
    fn keeps_pitch_and_changes_duration() {
        let sr = 44_100;
        let audio = sine(440.0, sr, 4.0);
        for rate in [0.5f64, 0.75, 1.0, 1.25] {
            let mut st = Stretcher::new();
            let mut out = Vec::new();
            let total_frames = (audio.len() / 2) as f64;
            while st.position() < total_frames - 4096.0 {
                st.process(&audio, rate, &mut out);
            }
            let secs = (out.len() / 2) as f64 / sr as f64;
            let freq = crossings(&out) as f64 / secs;
            assert!((freq - 440.0).abs() < 440.0 * 0.03, "rate {rate}: freq {freq}");
            let expected = (total_frames - 4096.0) / sr as f64 / rate;
            assert!((secs - expected).abs() < 0.1, "rate {rate}: secs {secs} vs {expected}");
        }
    }

    #[test]
    fn reads_past_end_without_panic() {
        let mut st = Stretcher::new();
        st.set_position(1e9);
        let mut out = Vec::new();
        st.process(&[0.0; 10], 1.0, &mut out);
        assert_eq!(out.len(), 2 * HOP);
    }
}
