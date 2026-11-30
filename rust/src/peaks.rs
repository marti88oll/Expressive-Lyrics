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
}

#[derive(Clone, Debug, PartialEq)]
pub struct Waveform {
    pub sample_rate: u32,
    pub duration_ms: u32,
    pub levels: Vec<PeakLevel>,
}

pub fn compute_peaks(a: &DecodedAudio) -> Waveform {
    let mut base: Vec<f32> = Vec::with_capacity(a.frames() / BASE_SPP * 2 + 2);
    for chunk in a.samples.chunks(BASE_SPP * 2) {
        let (mut mn, mut mx) = (f32::MAX, f32::MIN);
        for f in chunk.chunks_exact(2) {
            let v = (f[0] + f[1]) * 0.5;
            mn = mn.min(v);
            mx = mx.max(v);
        }
        if mn <= mx {
            base.push(mn);
            base.push(mx);
        }
    }
    let mut levels = vec![PeakLevel { samples_per_peak: BASE_SPP as u32, data: base }];
    for i in 1..LEVELS {
        let prev = &levels[i - 1];
        let mut data = Vec::with_capacity(prev.data.len() / 4 + 2);
        for c in prev.data.chunks(8) {
            let (mut mn, mut mx) = (f32::MAX, f32::MIN);
            for p in c.chunks_exact(2) {
                mn = mn.min(p[0]);
                mx = mx.max(p[1]);
            }
            if mn <= mx {
                data.push(mn);
                data.push(mx);
            }
        }
        let spp = prev.samples_per_peak * 4;
        levels.push(PeakLevel { samples_per_peak: spp, data });
    }
    Waveform { sample_rate: a.sample_rate, duration_ms: a.duration_ms(), levels }
}

const MAGIC: &[u8; 4] = b"LPK1";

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
        levels.push(PeakLevel { samples_per_peak: spp, data });
    }
    Some(Waveform { sample_rate, duration_ms, levels })
}

fn cache_key(path: &Path) -> Result<String> {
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
    }
}
