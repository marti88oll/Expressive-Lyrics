//! Decoding to interleaved stereo f32 via symphonia (MP3, FLAC, M4A/AAC/ALAC, OGG Vorbis, WAV).
use crate::error::{LyricsError, Result};
use std::path::Path;
use symphonia::core::audio::SampleBuffer;
use symphonia::core::codecs::DecoderOptions;
use symphonia::core::errors::Error as SymError;
use symphonia::core::formats::FormatOptions;
use symphonia::core::io::MediaSourceStream;
use symphonia::core::meta::MetadataOptions;
use symphonia::core::probe::Hint;

#[derive(Clone, Debug)]
pub struct DecodedAudio {
    pub sample_rate: u32,
    /// Interleaved L,R.
    pub samples: Vec<f32>,
}

impl DecodedAudio {
    pub fn frames(&self) -> usize {
        self.samples.len() / 2
    }
    pub fn duration_ms(&self) -> u32 {
        ((self.frames() as u64 * 1000) / self.sample_rate.max(1) as u64).min(u32::MAX as u64) as u32
    }
}

fn aerr(e: impl std::fmt::Display) -> LyricsError {
    LyricsError::Audio(e.to_string())
}

pub fn decode_file(path: &Path) -> Result<DecodedAudio> {
    let file = std::fs::File::open(path)?;
    let mss = MediaSourceStream::new(Box::new(file), Default::default());
    let mut hint = Hint::new();
    if let Some(ext) = path.extension().and_then(|e| e.to_str()) {
        hint.with_extension(ext);
    }
    let probed = symphonia::default::get_probe()
        .format(&hint, mss, &FormatOptions::default(), &MetadataOptions::default())
        .map_err(aerr)?;
    let mut format = probed.format;
    let track = format
        .tracks()
        .iter()
        .find(|t| t.codec_params.codec != symphonia::core::codecs::CODEC_TYPE_NULL)
        .ok_or_else(|| LyricsError::Audio("no decodable audio track (Opus is not supported for playback)".into()))?;
    let track_id = track.id;
    let mut sample_rate = track.codec_params.sample_rate.unwrap_or(0);
    let mut decoder = symphonia::default::get_codecs()
        .make(&track.codec_params, &DecoderOptions::default())
        .map_err(aerr)?;

    let mut samples: Vec<f32> = Vec::new();
    let mut sbuf: Option<SampleBuffer<f32>> = None;
    loop {
        let packet = match format.next_packet() {
            Ok(p) => p,
            Err(SymError::IoError(e)) if e.kind() == std::io::ErrorKind::UnexpectedEof => break,
            Err(SymError::ResetRequired) => break,
            Err(e) => {
                if samples.is_empty() {
                    return Err(aerr(e));
                }
                break;
            }
        };
        if packet.track_id() != track_id {
            continue;
        }
        match decoder.decode(&packet) {
            Ok(buf) => {
                let spec = *buf.spec();
                sample_rate = spec.rate;
                let ch = spec.channels.count().max(1);
                if sbuf.as_ref().map_or(true, |b| b.capacity() < buf.capacity() * ch) {
                    sbuf = Some(SampleBuffer::<f32>::new(buf.capacity() as u64, spec));
                }
                let Some(sb) = sbuf.as_mut() else { continue };
                sb.copy_interleaved_ref(buf);
                for fr in sb.samples().chunks_exact(ch) {
                    let (l, r) = if ch == 1 { (fr[0], fr[0]) } else { (fr[0], fr[1]) };
                    samples.push(l);
                    samples.push(r);
                }
            }
            Err(SymError::DecodeError(_)) | Err(SymError::IoError(_)) => continue,
            Err(e) => {
                if samples.is_empty() {
                    return Err(aerr(e));
                }
                break;
            }
        }
    }
    if samples.is_empty() || sample_rate == 0 {
        return Err(LyricsError::Audio("file contains no audio".into()));
    }
    Ok(DecodedAudio { sample_rate, samples })
}

/// Linear-interpolation resampler (used when the output device cannot run at the file's rate).
pub fn resample_linear(a: &DecodedAudio, to_rate: u32) -> DecodedAudio {
    if a.sample_rate == to_rate || to_rate == 0 || a.frames() < 2 {
        return a.clone();
    }
    let ratio = a.sample_rate as f64 / to_rate as f64;
    let out_frames = (a.frames() as f64 / ratio) as usize;
    let mut out = Vec::with_capacity(out_frames * 2);
    let last = a.frames() - 1;
    for i in 0..out_frames {
        let src = i as f64 * ratio;
        let i0 = (src as usize).min(last);
        let i1 = (i0 + 1).min(last);
        let f = (src - i0 as f64) as f32;
        for ch in 0..2 {
            let (x, y) = (a.samples[i0 * 2 + ch], a.samples[i1 * 2 + ch]);
            out.push(x + (y - x) * f);
        }
    }
    DecodedAudio { sample_rate: to_rate, samples: out }
}

#[cfg(test)]
mod tests {
    use super::*;
    #[test]
    fn resample_keeps_duration() {
        let a = DecodedAudio { sample_rate: 44_100, samples: vec![0.1; 44_100 * 2] };
        let b = resample_linear(&a, 48_000);
        assert_eq!(b.sample_rate, 48_000);
        assert!((b.duration_ms() as i32 - 1000).abs() <= 1);
    }
}
