use crate::lrc;
use crate::model::*;

#[flutter_rust_bridge::frb(sync)]
pub fn parse_lrc_text(text: String) -> Lyrics {
    lrc::parse_lrc(&text)
}

#[flutter_rust_bridge::frb(sync)]
pub fn export_lrc_text(lyrics: Lyrics, format: LrcFormat, style: LrcStyle) -> String {
    lrc::export_lrc_with(&lyrics, format, &style)
}

#[flutter_rust_bridge::frb(sync)]
pub fn plain_to_lyrics(text: String) -> Lyrics {
    Lyrics::from_plain(&text)
}

/// Splits `text` into words spread evenly over [start_ms, end_ms] as a starting point.
#[flutter_rust_bridge::frb(sync)]
pub fn line_with_even_words(text: String, start_ms: u32, end_ms: u32) -> LyricLine {
    LyricLine::with_even_words(&text, start_ms, end_ms)
}

#[flutter_rust_bridge::frb(sync)]
pub fn format_timestamp(ms: u32) -> String {
    lrc::format_ts(ms)
}

#[flutter_rust_bridge::frb(sync)]
pub fn default_lrc_style() -> LrcStyle {
    LrcStyle::default()
}
