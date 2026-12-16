//! Small square cover thumbnails for the library, cached on disk.
use crate::peaks::cache_key;
use crate::tags::read_cover;
use std::io::Cursor;
use std::path::Path;

/// JPEG thumbnail (`size` x `size`, centre-cropped) of a song's embedded cover. `None` when the file has no
/// readable cover (also remembered in the cache so the file is not read again).
pub fn cover_thumb(path: &Path, cache_dir: &Path, size: u32) -> Option<Vec<u8>> {
    let size = size.clamp(32, 1024);
    let key = cache_key(path).ok()?;
    let dir = cache_dir.join("covers");
    let file = dir.join(format!("{key}-{size}.jpg"));
    let none = dir.join(format!("{key}-{size}.none"));
    if let Ok(b) = std::fs::read(&file) {
        return Some(b);
    }
    if none.exists() {
        return None;
    }
    let _ = std::fs::create_dir_all(&dir);
    let thumb = (|| {
        let bytes = read_cover(path)?;
        let img = image::load_from_memory(&bytes).ok()?;
        let small = img.resize_to_fill(size, size, image::imageops::FilterType::Triangle);
        let mut out = Vec::new();
        small.to_rgb8().write_to(&mut Cursor::new(&mut out), image::ImageFormat::Jpeg).ok()?;
        Some(out)
    })();
    match &thumb {
        Some(b) => {
            let tmp = file.with_extension("tmp");
            if std::fs::write(&tmp, b).is_ok() {
                let _ = std::fs::rename(&tmp, &file);
            }
        }
        None => {
            let _ = std::fs::write(&none, b"");
        }
    }
    thumb
}
