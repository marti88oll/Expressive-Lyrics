use rust_lib_lyrics_editor::{audio, lrc, peaks, scan, tags};
use std::path::Path;

fn fixture(dir: &Path, ext: &str) -> std::path::PathBuf {
    let src = Path::new(env!("CARGO_MANIFEST_DIR")).join("tests/fixtures").join(format!("tone.{ext}"));
    let dst = dir.join(format!("song.{ext}"));
    std::fs::copy(src, &dst).unwrap();
    dst
}

#[test]
fn tag_roundtrip_all_formats() {
    let dir = tempfile::tempdir().unwrap();
    let text = "[00:01.00]<00:01.00>Hi <00:01.50>there\n";
    for ext in ["mp3", "flac", "m4a", "ogg", "opus"] {
        let p = fixture(dir.path(), ext);
        let et = tags::EditableTags { title: Some("T".into()), artist: Some("A".into()), album: Some("Al".into()), album_artist: Some("AA".into()) };
        tags::write_tags(&p, Some(&et), Some(text)).unwrap_or_else(|e| panic!("{ext}: {e}"));
        let info = tags::read_track(&p).unwrap();
        assert_eq!(info.title.as_deref(), Some("T"), "{ext}");
        assert_eq!(info.album_artist.as_deref(), Some("AA"), "{ext}");
        assert_eq!(info.embedded_lyrics.as_deref().map(str::trim), Some(text.trim()), "{ext}");
        assert!(info.duration_ms > 1000, "{ext}");
        // lyrics survive a tags-only edit; empty string removes them
        tags::write_tags(&p, Some(&et), None).unwrap();
        assert!(tags::read_track(&p).unwrap().embedded_lyrics.is_some(), "{ext}");
        tags::write_tags(&p, Some(&et), Some("")).unwrap();
        assert!(tags::read_track(&p).unwrap().embedded_lyrics.is_none(), "{ext}");
        // no temp files left behind
        assert!(std::fs::read_dir(dir.path()).unwrap().all(|e| !e.unwrap().file_name().to_string_lossy().contains("lyrics-tmp")));
    }
}

#[test]
fn decode_and_peaks() {
    let dir = tempfile::tempdir().unwrap();
    for ext in ["mp3", "flac", "m4a", "ogg"] {
        let p = fixture(dir.path(), ext);
        let a = audio::decode_file(&p).unwrap_or_else(|e| panic!("{ext}: {e}"));
        assert!((a.duration_ms() as i64 - 1500).abs() < 150, "{ext}: {}", a.duration_ms());
        let cache = dir.path().join("cache");
        let w1 = peaks::load_or_compute(&p, &cache).unwrap();
        let w2 = peaks::load_or_compute(&p, &cache).unwrap(); // from cache
        assert_eq!(w1, w2);
    }
}

#[test]
fn malformed_files_do_not_panic() {
    let dir = tempfile::tempdir().unwrap();
    for ext in ["mp3", "flac", "m4a", "ogg"] {
        let p = dir.path().join(format!("bad.{ext}"));
        std::fs::write(&p, b"this is not audio at all").unwrap();
        assert!(tags::read_track(&p).is_err());
        assert!(audio::decode_file(&p).is_err());
        assert!(tags::write_tags(&p, None, Some("x")).is_err());
        assert_eq!(std::fs::read(&p).unwrap(), b"this is not audio at all");
    }
    let r = scan::scan_paths(&[dir.path().to_string_lossy().into_owned()]);
    assert!(r.tracks.is_empty());
    assert_eq!(r.errors.len(), 4);
}

#[test]
fn readonly_and_sidecar() {
    let dir = tempfile::tempdir().unwrap();
    let p = fixture(dir.path(), "mp3");
    let mut perm = std::fs::metadata(&p).unwrap().permissions();
    perm.set_readonly(true);
    std::fs::set_permissions(&p, perm.clone()).unwrap();
    let err = tags::write_tags(&p, None, Some("x")).unwrap_err();
    assert!(matches!(err, rust_lib_lyrics_editor::error::LyricsError::ReadOnly(_)));
    #[allow(clippy::permissions_set_readonly_false)]
    perm.set_readonly(false);
    std::fs::set_permissions(&p, perm).unwrap();

    let l = lrc::parse_lrc("[00:01.00]x");
    tags::atomic_write(&tags::sidecar_path(&p), lrc::export_lrc(&l, rust_lib_lyrics_editor::model::LrcFormat::Lines).as_bytes()).unwrap();
    let r = scan::scan_paths(&[dir.path().to_string_lossy().into_owned()]);
    assert_eq!(r.tracks.len(), 1);
    assert!(r.tracks[0].has_lrc_sidecar);
}
