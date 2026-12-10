/// One timed word. `text` keeps its trailing space so joins round-trip.
#[derive(Clone, Debug, PartialEq, Default)]
pub struct LyricWord {
    pub start_ms: u32,
    /// Explicit end of the word (when the file has end markers). `None` = until the next word.
    pub end_ms: Option<u32>,
    pub text: String,
}

/// One lyric line. `start_ms == None` means the line is not timed yet.
#[derive(Clone, Debug, PartialEq, Default)]
pub struct LyricLine {
    pub start_ms: Option<u32>,
    pub text: String,
    /// Empty = line-level timing only.
    pub words: Vec<LyricWord>,
    /// Singer tag such as "v1", "v2" (or "F"/"M"/"D").
    pub voice: Option<String>,
    /// Background vocal line (`[bg:...]`). Belongs to the main line right above it.
    pub is_bg: bool,
}

#[derive(Clone, Debug, PartialEq, Default)]
pub struct Lyrics {
    pub lines: Vec<LyricLine>,
    /// LRC header tags such as ("ar", "Artist"), ("ti", "Title").
    pub meta: Vec<LrcMeta>,
}

#[derive(Clone, Debug, PartialEq, Default)]
pub struct LrcMeta {
    pub key: String,
    pub value: String,
}

#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub enum WordTagStyle {
    /// `<start>word`
    StartOnly,
    /// `<start>word <end>`; a single tag where end == next start.
    StartEnd,
    /// `<start>word <end><start>word <end>` (always a pair between words).
    StartEndPaired,
}

#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub enum BgStyle {
    /// `[bg:<..>words<..>]`
    Bracket,
    /// `[mm:ss.xx](words)` as a normal line
    Parentheses,
    /// Background lines are not written.
    Omit,
}

#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub enum TimePrecision {
    /// `[mm:ss.xx]`
    Centiseconds,
    /// `[mm:ss.xxx]`
    Milliseconds,
}

/// Formatting options for enhanced LRC output.
#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub struct LrcStyle {
    pub word_tags: WordTagStyle,
    pub include_voice: bool,
    pub bg_style: BgStyle,
    pub precision: TimePrecision,
}

impl Default for LrcStyle {
    fn default() -> Self {
        LrcStyle { word_tags: WordTagStyle::StartOnly, include_voice: true, bg_style: BgStyle::Bracket, precision: TimePrecision::Centiseconds }
    }
}

#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub enum LrcFormat {
    /// Text only, no timestamps (for targets that cannot store timing).
    Plain,
    /// `[mm:ss.xx]text`
    Lines,
    /// `[mm:ss.xx]<mm:ss.xx>word <mm:ss.xx>word` (falls back to Lines for untimed-word lines).
    Enhanced,
}

impl LyricLine {
    /// Split `text` into words (whitespace kept on the preceding word) and spread them
    /// evenly between `start_ms` and `end_ms` as a starting point for manual adjustment.
    pub fn with_even_words(text: &str, start_ms: u32, end_ms: u32) -> Self {
        let mut parts: Vec<String> = Vec::new();
        let mut cur = String::new();
        let mut prev_ws = false;
        for c in text.trim().chars() {
            let ws = c.is_whitespace();
            if prev_ws && !ws {
                parts.push(std::mem::take(&mut cur));
            }
            cur.push(c);
            prev_ws = ws;
        }
        if !cur.is_empty() {
            parts.push(cur);
        }
        let n = parts.len().max(1) as u32;
        let span = end_ms.saturating_sub(start_ms);
        let words = parts
            .into_iter()
            .enumerate()
            .map(|(i, t)| LyricWord {
                start_ms: start_ms + span / n * i as u32,
                end_ms: None,
                text: t,
            })
            .collect();
        LyricLine { start_ms: Some(start_ms), text: text.trim().to_string(), words, voice: None, is_bg: false }
    }
}

impl Lyrics {
    pub fn has_word_timing(&self) -> bool {
        self.lines.iter().any(|l| !l.words.is_empty())
    }

    /// Plain text (one line per row) from unsynced lyrics.
    pub fn from_plain(text: &str) -> Self {
        Lyrics {
            lines: text
                .lines()
                .map(|l| {
                    let l = l.trim_end();
                    match crate::lrc::strip_voice(l) {
                        Some((v, rest)) => LyricLine { start_ms: None, text: rest.trim().to_string(), voice: Some(v), ..Default::default() },
                        None => LyricLine { start_ms: None, text: l.to_string(), ..Default::default() },
                    }
                })
                .collect(),
            meta: vec![],
        }
    }

    /// Stable sort of timed lines by start time (untimed lines keep their position order at the end).
    pub fn sort_by_time(&mut self) {
        self.lines.sort_by_key(|l| l.start_ms.unwrap_or(u32::MAX));
    }
}
