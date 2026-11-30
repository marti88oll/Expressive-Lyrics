use crate::peaks::{self, Waveform};
use std::path::Path;

/// Multi-resolution peaks, cached in `cache_dir` per file (path + size + mtime).
pub fn get_waveform(path: String, cache_dir: String) -> Result<Waveform, String> {
    peaks::load_or_compute(Path::new(&path), Path::new(&cache_dir)).map_err(|e| e.to_string())
}
