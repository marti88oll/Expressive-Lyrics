//! LRC / enhanced-LRC parsing and export. Never panics on malformed input.
use crate::model::*;

pub fn format_ts(ms: u32) -> String {
    let cs = (ms as u64 + 5) / 10;
    format!("{:02}:{:02}.{:02}", cs / 6000, (cs / 100) % 60, cs % 100)
}

/// Parses `mm:ss`, `mm:ss.x`, `mm:ss.xx`, `mm:ss.xxx` (also `:` as the fraction separator).
pub fn parse_ts(s: &str) -> Option<u32> {
    let s = s.trim();
    let (mm, rest) = s.split_once(':')?;
    let (ss, frac) = match rest.split_once(|c| c == '.' || c == ':') {
        Some((a, b)) => (a, b),
        None => (rest, ""),
    };
    let digits = |x: &str, max: usize| !x.is_empty() && x.len() <= max && x.bytes().all(|b| b.is_ascii_digit());
    if !digits(mm, 4) || !digits(ss, 2) {
        return None;
    }
    let frac_ms = if frac.is_empty() {
        0
    } else if digits(frac, 3) {
        let v: u32 = frac.parse().ok()?;
        match frac.len() {
            1 => v * 100,
            2 => v * 10,
            _ => v,
        }
    } else {
        return None;
    };
    let total = (mm.parse::<u32>().ok()? as u64) * 60_000 + (ss.parse::<u32>().ok()? as u64) * 1000 + frac_ms as u64;
    u32::try_from(total).ok()
}

enum Item {
    Tag(u32),
    Text(String),
}

fn tokenize(text: &str) -> Vec<Item> {
    let mut items = Vec::new();
    let mut buf = String::new();
    let mut rest = text;
    while let Some(i) = rest.find('<') {
        let (before, after) = rest.split_at(i);
        let tag = after.find('>').and_then(|e| parse_ts(&after[1..e]).map(|t| (e, t)));
        match tag {
            Some((end, ts)) => {
                buf.push_str(before);
                if !buf.is_empty() {
                    items.push(Item::Text(std::mem::take(&mut buf)));
                }
                items.push(Item::Tag(ts));
                rest = &after[end + 1..];
            }
            None => {
                buf.push_str(before);
                buf.push('<');
                rest = &after[1..];
            }
        }
    }
    buf.push_str(rest);
    if !buf.is_empty() {
        items.push(Item::Text(buf));
    }
    items
}

/// Returns (plain text, words). `words` is empty when the text has no `<mm:ss.xx>` tags.
///
/// Tags between two words: one tag = start of the next word; two or more = (end of the previous
/// word, start of the next). Tags after the last word = its end.
fn parse_body(text: &str, line_start: u32) -> (String, Vec<LyricWord>) {
    let items = tokenize(text);
    if !items.iter().any(|i| matches!(i, Item::Tag(_))) {
        return (text.trim().to_string(), vec![]);
    }
    let mut words: Vec<LyricWord> = Vec::new();
    let mut pending: Vec<u32> = Vec::new();
    for item in items {
        match item {
            Item::Tag(t) => pending.push(t),
            Item::Text(s) => {
                if s.trim().is_empty() {
                    if let Some(last) = words.last_mut() {
                        last.text.push_str(&s);
                    }
                    continue;
                }
                if let Some(last) = words.last_mut() {
                    if pending.len() >= 2 {
                        last.end_ms = Some(pending[0]);
                    }
                }
                let start = pending
                    .last()
                    .copied()
                    .unwrap_or_else(|| words.last().map(|w| w.end_ms.unwrap_or(w.start_ms)).unwrap_or(line_start));
                words.push(LyricWord { start_ms: start, end_ms: None, text: s });
                pending.clear();
            }
        }
    }
    if let (Some(last), Some(&first)) = (words.last_mut(), pending.first()) {
        last.end_ms = Some(first);
    }
    let plain: String = words.iter().map(|w| w.text.as_str()).collect::<String>().trim().to_string();
    (plain, words)
}

/// Singer tag at the start of `s`: `v1:`, `V2:`, `[v1]`, `(v2)`, `v1 -`... or Walaoke `F:` / `M:` / `D:`.
/// Returns the normalised tag ("v1") and the rest of the text.
pub fn strip_voice(s: &str) -> Option<(String, &str)> {
    let t = s.trim_start();
    let (open, body) = match t.chars().next()? {
        '[' | '(' => (true, &t[1..]),
        _ => (false, t),
    };
    let first = body.chars().next()?;
    let (name, after) = if first == 'v' || first == 'V' {
        let n = body[1..].bytes().take_while(|c| c.is_ascii_digit()).count();
        if n == 0 {
            return None;
        }
        (format!("v{}", &body[1..1 + n]), &body[1 + n..])
    } else if matches!(first, 'F' | 'M' | 'D') {
        (first.to_string(), &body[1..])
    } else {
        return None;
    };
    let after = after.trim_start_matches(' ');
    if open {
        let after = after.strip_prefix(']').or_else(|| after.strip_prefix(')'))?;
        let after = after.trim_start_matches(' ');
        Some((name, after.strip_prefix(':').unwrap_or(after)))
    } else {
        Some((name, after.strip_prefix(':')?))
    }
}

/// Some files carry the singer as the first *word* (`<..>v1: <..>When`) with its own timing: drop that
/// word and keep the tag as the line's voice.
fn voice_from_words(line: &mut LyricLine) {
    if line.voice.is_some() || line.words.is_empty() {
        return;
    }
    if let Some((v, rest)) = strip_voice(&line.words[0].text) {
        let rest = rest.to_string();
        line.voice = Some(v);
        if rest.trim().is_empty() {
            line.words.remove(0);
        } else {
            line.words[0].text = rest.trim_start().to_string();
        }
        line.text = line.words.iter().map(|w| w.text.as_str()).collect::<String>().trim().to_string();
    }
}

pub fn parse_lrc(input: &str) -> Lyrics {
    let mut out = Lyrics::default();
    for raw in input.trim_start_matches('\u{feff}').lines() {
        let mut rest = raw.trim();

        // Background vocal line: [bg:<..>words<..>]
        if let Some(inner) = rest.strip_prefix("[bg:").and_then(|r| r.strip_suffix(']')) {
            let (text, words) = parse_body(inner, 0);
            let start = words.first().map(|w| w.start_ms);
            out.lines.push(LyricLine { start_ms: start, text, words, voice: None, is_bg: true });
            continue;
        }

        let mut stamps: Vec<u32> = Vec::new();
        while let Some(r) = rest.strip_prefix('[') {
            let Some(end) = r.find(']') else { break };
            match parse_ts(&r[..end]) {
                Some(t) => {
                    stamps.push(t);
                    rest = &r[end + 1..];
                }
                None => break,
            }
        }
        if stamps.is_empty() {
            if let Some(r) = rest.strip_prefix('[') {
                if let Some((inner, tail)) = r.split_once(']') {
                    if let Some((k, v)) = inner.split_once(':') {
                        if tail.trim().is_empty() && !k.is_empty() && k.chars().all(|c| c.is_ascii_alphabetic()) {
                            out.meta.push(LrcMeta { key: k.to_lowercase(), value: v.trim().to_string() });
                            continue;
                        }
                    }
                }
            }
            if !rest.is_empty() {
                let (voice, body) = match strip_voice(rest) {
                    Some((v, r)) => (Some(v), r.trim().to_string()),
                    None => (None, rest.to_string()),
                };
                // Word tags without a line timestamp (`<00:11.88>Real <00:12.20>spring`): keep them as word timing
                // instead of leaving the tags inside the text.
                if tokenize(&body).iter().any(|i| matches!(i, Item::Tag(_))) {
                    let (text, words) = parse_body(&body, 0);
                    let start = words.first().map(|w| w.start_ms);
                    let mut line = LyricLine { start_ms: start, text, words, voice, is_bg: false };
                    voice_from_words(&mut line);
                    out.lines.push(line);
                } else {
                    out.lines.push(LyricLine { start_ms: None, text: body, voice, ..Default::default() });
                }
            }
            continue;
        }
        let (voice, body) = match strip_voice(rest) {
            Some((v, r)) => (Some(v), r),
            None => (None, rest),
        };
        for &t in &stamps {
            let (text, words) = parse_body(body, t);
            let mut line = LyricLine { start_ms: Some(t), text, words, voice: voice.clone(), is_bg: false };
            voice_from_words(&mut line);
            out.lines.push(line);
        }
    }
    out
}

fn ts(ms: u32, p: TimePrecision) -> String {
    match p {
        TimePrecision::Centiseconds => format_ts(ms),
        TimePrecision::Milliseconds => format!("{:02}:{:02}.{:03}", ms / 60_000, (ms / 1000) % 60, ms % 1000),
    }
}

/// Words are separated by the whitespace kept at the end of their text. A word without trailing
/// whitespace that is followed by another word is a syllable of the same word ("tur<..>moil"), so
/// no space is added after it.
fn spaced(t: &str, glued: bool) -> String {
    if glued {
        t.to_string()
    } else {
        format!("{} ", t.trim_end())
    }
}

fn words_body(line: &LyricLine, st: &LrcStyle) -> String {
    let p = st.precision;
    let mut s = String::new();
    let n = line.words.len();
    for (i, w) in line.words.iter().enumerate() {
        match st.word_tags {
            WordTagStyle::StartOnly => {
                s.push_str(&format!("<{}>{}", ts(w.start_ms, p), w.text));
            }
            WordTagStyle::StartEnd | WordTagStyle::StartEndPaired => {
                let paired = st.word_tags == WordTagStyle::StartEndPaired;
                if i > 0 {
                    let prev_end = line.words[i - 1].end_ms.unwrap_or(w.start_ms);
                    if paired || prev_end != w.start_ms {
                        s.push_str(&format!("<{}>", ts(prev_end, p)));
                    }
                } else if paired && line.is_bg {
                    s.push_str(&format!("<{}>", ts(w.start_ms, p)));
                }
                let glued = i + 1 < n && !w.text.ends_with(char::is_whitespace);
                s.push_str(&format!("<{}>{}", ts(w.start_ms, p), spaced(&w.text, glued)));
                if i + 1 == n {
                    if let Some(e) = w.end_ms {
                        s.push_str(&format!("<{}>", ts(e, p)));
                        if paired && line.is_bg {
                            s.push_str(&format!("<{}>", ts(e, p)));
                        }
                    }
                }
            }
        }
    }
    s
}

pub fn export_lrc_with(l: &Lyrics, fmt: LrcFormat, st: &LrcStyle) -> String {
    let mut s = String::new();
    if fmt != LrcFormat::Plain {
        for m in &l.meta {
            s.push_str(&format!("[{}:{}]\n", m.key, m.value));
        }
    }
    for line in &l.lines {
        let voice = if st.include_voice { line.voice.as_deref().map(|v| format!("{v}:")).unwrap_or_default() } else { String::new() };
        if line.is_bg {
            match (fmt, st.bg_style) {
                (_, BgStyle::Omit) => continue,
                (LrcFormat::Plain, _) => s.push_str(&format!("({})", line.text)),
                (_, BgStyle::Parentheses) => match line.start_ms {
                    Some(t) => s.push_str(&format!("[{}]({})", ts(t, st.precision), line.text)),
                    None => s.push_str(&format!("({})", line.text)),
                },
                (LrcFormat::Enhanced, BgStyle::Bracket) if !line.words.is_empty() => s.push_str(&format!("[bg:{}]", words_body(line, st))),
                (_, BgStyle::Bracket) => s.push_str(&format!("[bg:{}]", line.text)),
            }
            s.push('\n');
            continue;
        }
        match (fmt, line.start_ms) {
            (LrcFormat::Plain, _) | (_, None) => s.push_str(&line.text),
            (LrcFormat::Lines, Some(t)) => s.push_str(&format!("[{}]{}{}", ts(t, st.precision), voice, line.text)),
            (LrcFormat::Enhanced, Some(t)) => {
                s.push_str(&format!("[{}]{}", ts(t, st.precision), voice));
                if line.words.is_empty() {
                    s.push_str(&line.text);
                } else {
                    s.push_str(&words_body(line, st));
                }
            }
        }
        s.push('\n');
    }
    s
}

pub fn export_lrc(l: &Lyrics, fmt: LrcFormat) -> String {
    export_lrc_with(l, fmt, &LrcStyle::default())
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn tags_without_line_timestamp_become_words() {
        let l = parse_lrc("v1:<00:11.882>Real <00:12.202><00:12.202>spring <00:14.987>\n<00:20.000>Plain <00:20.500>again");
        assert_eq!(l.lines.len(), 2);
        assert_eq!(l.lines[0].voice.as_deref(), Some("v1"));
        assert_eq!(l.lines[0].start_ms, Some(11882));
        assert_eq!(l.lines[0].text, "Real spring");
        assert_eq!(l.lines[1].words.len(), 2);
        assert_eq!(l.lines[1].text, "Plain again");
    }

    #[test]
    fn timestamps() {
        assert_eq!(parse_ts("01:02.50"), Some(62_500));
        assert_eq!(parse_ts("00:01.5"), Some(1_500));
        assert_eq!(parse_ts("00:01.123"), Some(1_123));
        assert_eq!(parse_ts("3:04"), Some(184_000));
        assert_eq!(parse_ts("ar:xx"), None);
        assert_eq!(parse_ts("99999:99"), None);
        assert_eq!(format_ts(62_504), "01:02.50");
        assert_eq!(format_ts(62_505), "01:02.51");
    }

    #[test]
    fn basic_and_meta() {
        let l = parse_lrc("\u{feff}[ar:Me]\n[ti: Song ]\n[00:01.00]Hello\n[00:02.50]\nplain\n");
        assert_eq!(l.meta.len(), 2);
        assert_eq!(l.meta[1].value, "Song");
        assert_eq!(l.lines.len(), 3);
        assert_eq!(l.lines[0].start_ms, Some(1000));
        assert_eq!(l.lines[1].text, "");
        assert_eq!(l.lines[2].start_ms, None);
    }

    #[test]
    fn multi_stamp() {
        let l = parse_lrc("[00:01.00][00:09.00]Chorus");
        assert_eq!(l.lines.len(), 2);
        assert_eq!(l.lines[1].start_ms, Some(9000));
    }

    #[test]
    fn enhanced_roundtrip() {
        let src = "[00:01.00]<00:01.00>Hello <00:01.50>big <00:02.00>world\n";
        let l = parse_lrc(src);
        assert_eq!(l.lines[0].words.len(), 3);
        assert_eq!(l.lines[0].text, "Hello big world");
        assert_eq!(l.lines[0].words[1].start_ms, 1500);
        assert_eq!(export_lrc(&l, LrcFormat::Enhanced), src);
        assert_eq!(export_lrc(&l, LrcFormat::Lines), "[00:01.00]Hello big world\n");
        assert_eq!(export_lrc(&l, LrcFormat::Plain), "Hello big world\n");
    }

    #[test]
    fn trailing_end_tag_and_garbage() {
        let l = parse_lrc("[00:01.00]<00:01.00>a <00:02.00>b<00:03.00>\n[bad\n[00:xx]<oops\n<<>>");
        assert_eq!(l.lines[0].words.len(), 2);
        assert!(!l.lines.is_empty());
        let _ = parse_lrc("[");
        let _ = parse_lrc("[00:01.00]<");
        let _ = parse_lrc("[00:01.00]<00:0");
    }

    const DUET: &str = "[00:11.882]v1:<00:11.882>Real <00:12.202><00:12.202>spring, <00:13.208><00:13.821>beauty, <00:14.264><00:14.264>you're <00:14.497><00:14.497>so <00:14.668><00:14.668>thin <00:14.987>\n[bg:<00:14.806><00:14.806>It's <00:15.074><00:15.074>crazy <00:15.416><00:15.416>]\n";

    fn apple() -> LrcStyle {
        LrcStyle { word_tags: WordTagStyle::StartEndPaired, include_voice: true, bg_style: BgStyle::Bracket, precision: TimePrecision::Milliseconds }
    }

    #[test]
    fn voice_bg_and_word_ends() {
        let l = parse_lrc(DUET);
        assert_eq!(l.meta.len(), 0);
        assert_eq!(l.lines.len(), 2);
        let main = &l.lines[0];
        assert_eq!(main.voice.as_deref(), Some("v1"));
        assert!(!main.is_bg);
        assert_eq!(main.text, "Real spring, beauty, you're so thin");
        assert_eq!(main.words.len(), 6);
        assert_eq!(main.words[0].end_ms, Some(12_202));
        assert_eq!(main.words[1].end_ms, Some(13_208));
        assert_eq!(main.words[2].start_ms, 13_821);
        assert_eq!(main.words[5].end_ms, Some(14_987));
        let bg = &l.lines[1];
        assert!(bg.is_bg);
        assert_eq!(bg.start_ms, Some(14_806));
        assert_eq!(bg.text, "It's crazy");
        assert_eq!(bg.words[0].end_ms, Some(15_074));
        assert_eq!(bg.words[1].end_ms, Some(15_416));
        // exact round trip in the Apple-style format
        assert_eq!(export_lrc_with(&l, LrcFormat::Enhanced, &apple()), DUET);
    }

    #[test]
    fn style_variants() {
        let l = parse_lrc(DUET);
        let compact = LrcStyle { word_tags: WordTagStyle::StartEnd, ..apple() };
        let out = export_lrc_with(&l, LrcFormat::Enhanced, &compact);
        assert!(out.starts_with("[00:11.882]v1:<00:11.882>Real <00:12.202>spring, <00:13.208><00:13.821>beauty, "));
        assert!(out.contains("[bg:<00:14.806>It's <00:15.074>crazy <00:15.416>]"));
        let start_only = LrcStyle { word_tags: WordTagStyle::StartOnly, include_voice: false, bg_style: BgStyle::Parentheses, precision: TimePrecision::Centiseconds };
        let out = export_lrc_with(&l, LrcFormat::Enhanced, &start_only);
        assert!(out.starts_with("[00:11.88]<00:11.88>Real <00:12.20>spring,"));
        assert!(out.contains("[00:14.81](It's crazy)"));
        let omit = LrcStyle { bg_style: BgStyle::Omit, ..apple() };
        assert_eq!(export_lrc_with(&l, LrcFormat::Enhanced, &omit).lines().count(), 1);
        assert_eq!(export_lrc(&l, LrcFormat::Plain), "Real spring, beauty, you're so thin\n(It's crazy)\n");
    }

    #[test]
    fn walaoke_voice_and_bg_not_meta() {
        let l = parse_lrc("[00:01.00]F: Hi\n[00:02.00]D:Together\n[bg:(ooh)]\n[ar:Me]");
        assert_eq!(l.lines[0].voice.as_deref(), Some("F"));
        assert_eq!(l.lines[1].voice.as_deref(), Some("D"));
        assert!(l.lines[2].is_bg);
        assert_eq!(l.meta.len(), 1);
    }

    #[test]
    fn glued_syllables_round_trip() {
        let src = "[03:57.430]<03:57.430>We <03:57.605>all <03:57.949>know <03:58.294>how <03:58.639>you <03:59.244>love <03:59.760>your <04:00.191>tur<04:00.708>moil;\n[01:04.552]<01:04.552>Call <01:04.914>9<01:05.242>1<01:05.492>1 <01:05.793>now!\n";
        let l = parse_lrc(src);
        assert_eq!(l.lines[0].words[7].text, "tur");
        assert_eq!(l.lines[0].words[8].text, "moil;");
        assert_eq!(l.lines[0].text, "We all know how you love your turmoil;");
        assert_eq!(l.lines[1].words.len(), 5);
        let ms = LrcStyle { precision: TimePrecision::Milliseconds, ..LrcStyle::default() };
        assert_eq!(export_lrc_with(&l, LrcFormat::Enhanced, &ms), src);
        // end-tag styles must keep the syllables glued and still put a space after whole words
        let out = export_lrc_with(&l, LrcFormat::Enhanced, &LrcStyle { word_tags: WordTagStyle::StartEnd, precision: TimePrecision::Milliseconds, ..LrcStyle::default() });
        assert!(out.contains("<04:00.191>tur<04:00.708>moil; "), "{out}");
        assert!(out.contains("<01:04.914>9<01:05.242>1<01:05.492>1 <01:05.793>now! "), "{out}");
    }

    #[test]
    fn voice_as_first_word_is_removed_and_applied() {
        let src = "[02:03.420]<02:03.420>v1: <02:03.420><02:03.420>When <02:03.580><02:03.580>I <02:03.680><02:03.680>touch <02:03.880><02:03.880>mic, <02:04.100><02:04.100>I <02:04.220><02:04.220>see <02:04.410><02:04.410>the <02:04.520><02:04.520>man <02:04.660><02:04.660>scatta \n[02:05.000]<02:05.000>v2: <02:05.000><02:05.000>Scatta <02:05.530><02:05.530>as <02:05.640><02:05.640>if <02:05.770><02:05.770>I <02:05.870><02:05.870>had <02:05.970><02:05.970>a <02:06.070><02:06.070>clutch <02:06.290><02:06.290>on <02:06.390><02:06.390>a <02:06.500><02:06.500>Magnum \n[02:06.870]";
        let l = parse_lrc(src);
        assert_eq!(l.lines.len(), 3);
        assert_eq!(l.lines[0].voice.as_deref(), Some("v1"));
        assert_eq!(l.lines[0].text, "When I touch mic, I see the man scatta");
        assert_eq!(l.lines[0].words[0].text, "When ");
        assert_eq!(l.lines[0].words[0].start_ms, 123_420);
        assert_eq!(l.lines[0].words.len(), 9);
        assert_eq!(l.lines[1].voice.as_deref(), Some("v2"));
        assert_eq!(l.lines[1].words[0].text, "Scatta ");
        assert_eq!(l.lines[2].text, "");
    }

    #[test]
    fn voice_variants() {
        let cases = [
            ("[00:01.00]v1: Hello world", "v1", "Hello world"),
            ("[00:01.00]V2: Hello world", "v2", "Hello world"),
            ("[00:01.00][v1] Hello world", "v1", "Hello world"),
            ("[00:01.00](v2) Hello world", "v2", "Hello world"),
            ("[00:01.00]v1 : Hello world", "v1", "Hello world"),
            ("[00:01.00]<00:01.00>v1:<00:01.20>Hello <00:01.50>world", "v1", "Hello world"),
            ("[00:01.00]<00:01.00>v1: Hello <00:01.50>world", "v1", "Hello world"),
            ("[00:01.00]<00:01.00>[v2] <00:01.20>Hello <00:01.50>world", "v2", "Hello world"),
            ("v1: Hello world", "v1", "Hello world"),
            ("[v2] Hello world", "v2", "Hello world"),
        ];
        for (src, v, text) in cases {
            let l = parse_lrc(src);
            assert_eq!(l.lines.len(), 1, "{src}");
            assert_eq!(l.lines[0].voice.as_deref(), Some(v), "{src}");
            assert_eq!(l.lines[0].text, text, "{src}");
            assert!(l.lines[0].words.iter().all(|w| !w.text.contains(':')), "{src}");
        }
        // ordinary lyrics that merely start with the letter v are untouched
        assert_eq!(parse_lrc("[00:01.00]very good").lines[0].voice, None);
        assert_eq!(parse_lrc("[00:01.00]v: nope").lines[0].voice, None);
    }

    #[test]
    fn even_words() {
        let l = LyricLine::with_even_words("one two  three", 0, 3000);
        assert_eq!(l.words.len(), 3);
        assert_eq!(l.words[1].start_ms, 1000);
        assert_eq!(l.words.iter().map(|w| w.text.clone()).collect::<String>(), "one two  three");
    }
}
