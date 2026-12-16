//! Multi-resolution min/max waveform peaks with an on-disk cache.
use crate::audio::{decode_file, DecodedAudio};
use crate::error::Result;
use std::hash::{Hash, Hasher};
use std::path::Path;

pub const BASE_SPP: usize = 256;
pub const LEVELS: usize = 5; // 256, 1024, 4096, 16384, 65536 samples per peak

#[derive(Clone, Debug, PartialEq)]
pub struct PeakLevel {
    pub samples_per_peak: u32,
    /// Interleaved (min, max) pairs in -1.0..=1.0.
    pub data: Vec<f32>,
    /// Three values per peak (bass, mid, treble), each in 0.0..=1.0 with the strongest band = 1.
    /// They drive the RGB waveform: bass -> red, mid -> green, treble -> blue.
    pub bands: Vec<f32>,
}

#[derive(Clone, Debug, PartialEq)]
pub struct Waveform {
    pub sample_rate: u32,
    pub duration_ms: u32,
    pub levels: Vec<PeakLevel>,
}

/// Relative weights that compensate the natural spectral tilt of music (bass carries far more energy).
const BAND_WEIGHTS: [f32; 3] = [1.0, 1.8, 3.5];

pub fn compute_peaks(a: &DecodedAudio) -> Waveform {
    let sr = a.sample_rate.max(1) as f32;
    let lp = |fc: f32| 1.0 - (-2.0 * std::f32::consts::PI * fc / sr).exp();
    let hp = |fc: f32| (-2.0 * std::f32::consts::PI * fc / sr).exp();
    // bass: 2-pole low-pass 150 Hz | mid: 2-pole high-pass 300 Hz then 2-pole low-pass 2.5 kHz | treble: 2-pole high-pass 3.5 kHz
    let (k_lo, k_hp_m, k_lp_m, k_hp_h) = (lp(150.0), hp(300.0), lp(2500.0), hp(3500.0));
    let (mut lo1, mut lo2) = (0.0f32, 0.0f32);
    let (mut mh1, mut mh2, mut mh1x, mut mh2x, mut ml1, mut ml2) = (0.0f32, 0.0f32, 0.0f32, 0.0f32, 0.0f32, 0.0f32);
    let (mut hh1, mut hh2, mut hh1x, mut hh2x) = (0.0f32, 0.0f32, 0.0f32, 0.0f32);

    let mut base: Vec<f32> = Vec::with_capacity(a.frames() / BASE_SPP * 2 + 2);
    let mut bands: Vec<f32> = Vec::with_capacity(a.frames() / BASE_SPP * 3 + 3);
    for chunk in a.samples.chunks(BASE_SPP * 2) {
        let (mut mn, mut mx) = (f32::MAX, f32::MIN);
        let (mut e_lo, mut e_mid, mut e_hi) = (0.0f32, 0.0f32, 0.0f32);
        for f in chunk.chunks_exact(2) {
            let v = (f[0] + f[1]) * 0.5;
            mn = mn.min(v);
            mx = mx.max(v);
            // bass
            lo1 += k_lo * (v - lo1);
            lo2 += k_lo * (lo1 - lo2);
            // mid
            let y1 = k_hp_m * (mh1 + v - mh1x);
            mh1x = v;
            mh1 = y1;
            let y2 = k_hp_m * (mh2 + y1 - mh2x);
            mh2x = y1;
            mh2 = y2;
            ml1 += k_lp_m * (y2 - ml1);
            ml2 += k_lp_m * (ml1 - ml2);
            // treble
            let z1 = k_hp_h * (hh1 + v - hh1x);
            hh1x = v;
            hh1 = z1;
            let z2 = k_hp_h * (hh2 + z1 - hh2x);
            hh2x = z1;
            hh2 = z2;
            e_lo += lo2.abs();
            e_mid += ml2.abs();
            e_hi += hh2.abs();
        }
        if mn <= mx {
            base.push(mn);
            base.push(mx);
            let n = (chunk.len() / 2).max(1) as f32;
            let e = [e_lo / n * BAND_WEIGHTS[0], e_mid / n * BAND_WEIGHTS[1], e_hi / n * BAND_WEIGHTS[2]];
            let m = e.iter().cloned().fold(0.0f32, f32::max);
            if m > 1e-6 {
                bands.extend(e.iter().map(|x| (x / m).clamp(0.0, 1.0)));
            } else {
                bands.extend([1.0, 0.0, 0.0]);
            }
        }
    }
    let mut levels = vec![PeakLevel { samples_per_peak: BASE_SPP as u32, data: base, bands }];
    for i in 1..LEVELS {
        let prev = &levels[i - 1];
        let mut data = Vec::with_capacity(prev.data.len() / 4 + 2);
        let mut bd = Vec::with_capacity(prev.bands.len() / 4 + 3);
        for (c, bc) in prev.data.chunks(8).zip(prev.bands.chunks(12)) {
            let (mut mn, mut mx) = (f32::MAX, f32::MIN);
            let (mut wsum, mut acc) = (0.0f32, [0.0f32; 3]);
            for (p, t) in c.chunks_exact(2).zip(bc.chunks_exact(3)) {
                mn = mn.min(p[0]);
                mx = mx.max(p[1]);
                let w = (p[1] - p[0]).max(1e-4);
                wsum += w;
                for k in 0..3 {
                    acc[k] += w * t[k];
                }
            }
            if mn <= mx {
                data.push(mn);
                data.push(mx);
                if wsum > 0.0 {
                    let m = acc.iter().cloned().fold(0.0f32, f32::max).max(1e-6);
                    bd.extend(acc.iter().map(|x| x / m));
                } else {
                    bd.extend([1.0, 0.0, 0.0]);
                }
            }
        }
        let spp = prev.samples_per_peak * 4;
        levels.push(PeakLevel { samples_per_peak: spp, data, bands: bd });
    }
    Waveform { sample_rate: a.sample_rate, duration_ms: a.duration_ms(), levels }
}

/// Sample-accurate view of [start_ms, end_ms) for the zoomed-in waveform (raw samples up to 4 per pixel).
/// Returns `[mode, sample_rate, ...]`: mode 1 = raw mono samples starting at
/// `floor(start_ms * sample_rate / 1000)`; mode 0 = `buckets` (min, max) pairs.
pub fn waveform_window(a: &DecodedAudio, start_ms: f64, end_ms: f64, buckets: u32) -> Vec<f32> {
    let sr = a.sample_rate as f64;
    let frames = a.frames() as i64;
    let i0 = (start_ms * sr / 1000.0).floor() as i64;
    let i1 = (end_ms * sr / 1000.0).ceil() as i64;
    let n = (i1 - i0).max(0);
    let b = buckets.max(1) as i64;
    let mut out = vec![0.0f32, a.sample_rate as f32];
    if n == 0 {
        return out;
    }
    let mono = |i: i64| -> f32 {
        if i < 0 || i >= frames {
            0.0
        } else {
            (a.samples[i as usize * 2] + a.samples[i as usize * 2 + 1]) * 0.5
        }
    };
    if n as f64 <= b as f64 * 4.0 {
        out[0] = 1.0;
        out.reserve(n as usize);
        for i in i0..i1 {
            out.push(mono(i));
        }
    } else {
        out.reserve(b as usize * 2);
        for k in 0..b {
            let s = i0 + n * k / b;
            let e = (i0 + n * (k + 1) / b).max(s + 1);
            let (mut mn, mut mx) = (f32::MAX, f32::MIN);
            for i in s..e {
                let v = mono(i);
                mn = mn.min(v);
                mx = mx.max(v);
            }
            out.push(mn);
            out.push(mx);
        }
    }
    out
}

const MAGIC: &[u8; 4] = b"LPK3";

pub fn to_bytes(w: &Waveform) -> Vec<u8> {
    let mut b = Vec::new();
    b.extend_from_slice(MAGIC);
    b.extend_from_slice(&w.sample_rate.to_le_bytes());
    b.extend_from_slice(&w.duration_ms.to_le_bytes());
    b.extend_from_slice(&(w.levels.len() as u32).to_le_bytes());
    for l in &w.levels {
        b.extend_from_slice(&l.samples_per_peak.to_le_bytes());
        b.extend_from_slice(&(l.data.len() as u32).to_le_bytes());
        for v in &l.data {
            b.extend_from_slice(&v.to_le_bytes());
        }
        for v in &l.bands {
            b.extend_from_slice(&v.to_le_bytes());
        }
    }
    b
}

pub fn from_bytes(b: &[u8]) -> Option<Waveform> {
    let mut p = 0usize;
    let u32_at = |p: &mut usize| -> Option<u32> {
        let v = u32::from_le_bytes(b.get(*p..*p + 4)?.try_into().ok()?);
        *p += 4;
        Some(v)
    };
    if b.get(0..4)? != MAGIC {
        return None;
    }
    p += 4;
    let sample_rate = u32_at(&mut p)?;
    let duration_ms = u32_at(&mut p)?;
    let n = u32_at(&mut p)? as usize;
    if n > 16 {
        return None;
    }
    let mut levels = Vec::new();
    for _ in 0..n {
        let spp = u32_at(&mut p)?;
        let len = u32_at(&mut p)? as usize;
        let bytes = b.get(p..p.checked_add(len.checked_mul(4)?)?)?;
        let data = bytes.chunks_exact(4).map(|c| f32::from_le_bytes([c[0], c[1], c[2], c[3]])).collect();
        p += len * 4;
        let tn = len / 2 * 3;
        let tbytes = b.get(p..p.checked_add(tn.checked_mul(4)?)?)?;
        let bands = tbytes.chunks_exact(4).map(|c| f32::from_le_bytes([c[0], c[1], c[2], c[3]])).collect();
        p += tn * 4;
        levels.push(PeakLevel { samples_per_peak: spp, data, bands });
    }
    Some(Waveform { sample_rate, duration_ms, levels })
}

<<<<<<< HEAD
fn cache_key(path: &Path) -> Result<String> {
=======
pub(crate) fn cache_key(path: &Path) -> Result<String> {
>>>>>>> 38c2e3e (Lyrics Editor 1.0.0)
    let md = std::fs::metadata(path)?;
    let mtime = md.modified().ok().and_then(|t| t.duration_since(std::time::UNIX_EPOCH).ok()).map(|d| d.as_secs()).unwrap_or(0);
    let canon = std::fs::canonicalize(path).unwrap_or_else(|_| path.to_path_buf());
    let mut h = std::collections::hash_map::DefaultHasher::new();
    canon.hash(&mut h);
    md.len().hash(&mut h);
    mtime.hash(&mut h);
    Ok(format!("{:016x}", h.finish()))
}

/// Returns cached peaks when available, otherwise decodes, computes and stores them.
pub fn load_or_compute(path: &Path, cache_dir: &Path) -> Result<Waveform> {
    let file = cache_dir.join(format!("{}.peaks", cache_key(path)?));
    if let Ok(bytes) = std::fs::read(&file) {
        if let Some(w) = from_bytes(&bytes) {
            return Ok(w);
        }
    }
    let w = compute_peaks(&decode_file(path)?);
    if std::fs::create_dir_all(cache_dir).is_ok() {
        let tmp = file.with_extension("tmp");
        if std::fs::write(&tmp, to_bytes(&w)).is_ok() {
            let _ = std::fs::rename(&tmp, &file);
        }
    }
    Ok(w)
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn peaks_and_cache_roundtrip() {
        let samples: Vec<f32> = (0..44_100 * 2).flat_map(|i| { let v = ((i as f32) / 100.0).sin(); [v, v] }).collect();
        let a = DecodedAudio { sample_rate: 44_100, samples };
        let w = compute_peaks(&a);
        assert_eq!(w.levels.len(), LEVELS);
        assert_eq!(w.levels[1].samples_per_peak, 1024);
        assert!(w.levels[0].data.len() > w.levels[1].data.len());
        assert!(w.levels[0].data.iter().all(|v| (-1.0..=1.0).contains(v)));
        assert_eq!(from_bytes(&to_bytes(&w)), Some(w.clone()));
        assert_eq!(from_bytes(&[1, 2, 3]), None);
        assert_eq!(from_bytes(&to_bytes(&w)[..20]), None);
        for l in &w.levels {
            assert_eq!(l.bands.len(), l.data.len() / 2 * 3);
        }
    }

    fn bands_of(freq: f32) -> [f32; 3] {
        let sr = 44_100u32;
        let samples: Vec<f32> = (0..sr as usize * 2).flat_map(|i| { let v = (2.0 * std::f32::consts::PI * freq * i as f32 / sr as f32).sin() * 0.6; [v, v] }).collect();
        let w = compute_peaks(&DecodedAudio { sample_rate: sr, samples });
        let b = &w.levels[0].bands;
        let n = b.len() / 3;
        let mut acc = [0.0f32; 3];
        for i in n / 4..n * 3 / 4 {
            for k in 0..3 {
                acc[k] += b[i * 3 + k];
            }
        }
        let d = (n / 2) as f32;
        [acc[0] / d, acc[1] / d, acc[2] / d]
    }

    #[test]
    fn bands_follow_frequency() {
        let low = bands_of(60.0);
        assert!(low[0] > 0.99 && low[1] < 0.35 && low[2] < 0.1, "bass should be red: {low:?}");
        let mid = bands_of(1000.0);
        assert!(mid[1] > 0.99 && mid[0] < 0.2 && mid[2] < 0.5, "mid should be green: {mid:?}");
        let high = bands_of(9000.0);
        assert!(high[2] > 0.99 && high[0] < 0.1 && high[1] < 0.3, "treble should be blue: {high:?}");
    }

    #[test]
    fn window_raw_and_minmax() {
        let samples: Vec<f32> = (0..44_100).flat_map(|i| { let v = ((i as f32) / 50.0).sin(); [v, v] }).collect();
        let a = DecodedAudio { sample_rate: 44_100, samples };
        let raw = waveform_window(&a, 100.0, 102.0, 200); // ~88 samples <= 300
        assert_eq!(raw[0], 1.0);
        assert_eq!(raw[1], 44_100.0);
        assert_eq!(raw.len(), 2 + (102.0f64 * 44.1).ceil() as usize - (100.0f64 * 44.1).floor() as usize);
        let mm = waveform_window(&a, 0.0, 500.0, 100);
        assert_eq!(mm[0], 0.0);
        assert_eq!(mm.len(), 2 + 200);
        assert!(mm[2..].chunks(2).all(|p| p[0] <= p[1]));
        assert_eq!(waveform_window(&a, 0.0, 0.0, 10).len(), 2);
    }
}
