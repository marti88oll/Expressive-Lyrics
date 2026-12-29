//! Pitch-preserving player: symphonia decode -> WSOLA stretch -> cpal output.
use crate::audio::{decode_file, resample_linear, DecodedAudio};
use crate::stretch::Stretcher;
use cpal::traits::{DeviceTrait, HostTrait, StreamTrait};
use cpal::{SampleFormat, SampleRate, StreamConfig};
use std::path::Path;
use std::sync::mpsc::{self, Sender};
use std::sync::atomic::{AtomicBool, AtomicU64, Ordering};
use std::sync::{Arc, Mutex, MutexGuard};
use std::thread::{self, JoinHandle};

struct Shared {
    audio: Arc<DecodedAudio>,
    st: Stretcher,
    playing: bool,
    /// Mode the stretcher was last driven in (a change resets its overlap state).
    last_preserve: bool,
    loop_frames: Option<(f64, f64)>,
    buf: Vec<f32>,
    buf_pos: usize,
}

struct Handle {
    shared: Arc<Mutex<Shared>>,
    stop: Sender<()>,
    join: Option<JoinHandle<()>>,
}

static PLAYER: Mutex<Option<Handle>> = Mutex::new(None);

// Speed and pitch mode live outside the shared player state: the UI changes them while the audio callback holds the lock to
// generate audio, and the callback reads them when it prepares its next buffer.
static RATE_BITS: AtomicU64 = AtomicU64::new(0x3FF0_0000_0000_0000); // 1.0f64
static PRESERVE_PITCH: AtomicBool = AtomicBool::new(true);

fn rate() -> f64 {
    f64::from_bits(RATE_BITS.load(Ordering::Relaxed))
}

fn lock<T>(m: &Mutex<T>) -> MutexGuard<'_, T> {
    m.lock().unwrap_or_else(|e| e.into_inner())
}

fn fill(data: &mut [f32], sh: &mut Shared) {
    let mut i = 0;
    while i < data.len() {
        if !sh.playing {
            data[i..].fill(0.0);
            return;
        }
        if sh.buf_pos >= sh.buf.len() {
            let total = sh.audio.frames() as f64;
            if let Some((a, b)) = sh.loop_frames {
                if sh.st.position() >= b {
                    sh.st.set_position(a);
                }
            }
            if sh.st.position() >= total {
                sh.playing = false;
                continue;
            }
            sh.buf.clear();
            sh.buf_pos = 0;
            let audio = sh.audio.clone();
            let rate = rate();
            let preserve = PRESERVE_PITCH.load(Ordering::Relaxed);
            if preserve != sh.last_preserve {
                sh.last_preserve = preserve;
                let p = sh.st.position();
                sh.st.set_position(p);
            }
            let Shared { st, buf, .. } = sh;
            if preserve {
                st.process(&audio.samples, rate, buf);
            } else {
                st.resample(&audio.samples, rate, buf);
            }
        }
        let n = (data.len() - i).min(sh.buf.len() - sh.buf_pos);
        data[i..i + n].copy_from_slice(&sh.buf[sh.buf_pos..sh.buf_pos + n]);
        sh.buf_pos += n;
        i += n;
    }
}

/// Picks the sample rate to run the device at: the file's rate if supported, else the device default.
fn pick_rate(file_rate: u32) -> Result<u32, String> {
    let device = cpal::default_host().default_output_device().ok_or("No audio output device found")?;
    if let Ok(mut cfgs) = device.supported_output_configs() {
        if cfgs.any(|c| {
            c.channels() == 2 && c.sample_format() == SampleFormat::F32 && c.min_sample_rate().0 <= file_rate && c.max_sample_rate().0 >= file_rate
        }) {
            return Ok(file_rate);
        }
    }
    let d = device.default_output_config().map_err(|e| e.to_string())?;
    Ok(d.sample_rate().0)
}

fn spawn_stream(shared: Arc<Mutex<Shared>>, rate: u32) -> Result<(Sender<()>, JoinHandle<()>), String> {
    let (ready_tx, ready_rx) = mpsc::channel::<Result<(), String>>();
    let (stop_tx, stop_rx) = mpsc::channel::<()>();
    let join = thread::spawn(move || {
        let build = || -> Result<cpal::Stream, String> {
            let device = cpal::default_host().default_output_device().ok_or("No audio output device found")?;
            let cfg = device
                .supported_output_configs()
                .map_err(|e| e.to_string())?
                .find(|c| c.channels() == 2 && c.sample_format() == SampleFormat::F32 && c.min_sample_rate().0 <= rate && c.max_sample_rate().0 >= rate)
                .ok_or("Audio device has no stereo f32 output")?
                .with_sample_rate(SampleRate(rate));
            let config: StreamConfig = cfg.into();
            let sh = shared.clone();
            let stream = device
                .build_output_stream(
                    &config,
                    move |data: &mut [f32], _| match sh.try_lock() {
                        Ok(mut g) => fill(data, &mut g),
                        Err(_) => data.fill(0.0),
                    },
                    |e| eprintln!("audio stream error: {e}"),
                    None,
                )
                .map_err(|e| e.to_string())?;
            stream.play().map_err(|e| e.to_string())?;
            Ok(stream)
        };
        match build() {
            Ok(stream) => {
                let _ = ready_tx.send(Ok(()));
                let _ = stop_rx.recv(); // keep the stream alive on this thread until stopped
                drop(stream);
            }
            Err(e) => {
                let _ = ready_tx.send(Err(e));
            }
        }
    });
    match ready_rx.recv() {
        Ok(Ok(())) => Ok((stop_tx, join)),
        Ok(Err(e)) => Err(e),
        Err(_) => Err("audio thread failed to start".into()),
    }
}

fn with_player<R>(f: impl FnOnce(&mut Shared) -> R) -> Option<R> {
    let g = lock(&PLAYER);
    g.as_ref().map(|h| f(&mut lock(&h.shared)))
}

fn stop_current() {
    let old = lock(&PLAYER).take();
    if let Some(mut h) = old {
        let _ = h.stop.send(());
        if let Some(j) = h.join.take() {
            let _ = j.join();
        }
    }
}

/// Loads a file (paused, at 0). Returns the duration in ms.
pub fn player_load(path: String) -> Result<u32, String> {
    stop_current();
    let decoded = decode_file(Path::new(&path)).map_err(|e| e.to_string())?;
    let rate = pick_rate(decoded.sample_rate)?;
    let audio = Arc::new(resample_linear(&decoded, rate));
    let duration = audio.duration_ms();
    let shared = Arc::new(Mutex::new(Shared { audio, st: Stretcher::new(), playing: false, last_preserve: true, loop_frames: None, buf: vec![], buf_pos: 0 }));
    let (stop, join) = spawn_stream(shared.clone(), rate)?;
    *lock(&PLAYER) = Some(Handle { shared, stop, join: Some(join) });
    Ok(duration)
}

pub fn player_unload() {
    stop_current();
}

#[flutter_rust_bridge::frb(sync)]
pub fn player_play() {
    with_player(|s| {
        if s.st.position() >= s.audio.frames() as f64 {
            s.st.set_position(0.0);
        }
        s.playing = true;
    });
}

#[flutter_rust_bridge::frb(sync)]
pub fn player_pause() {
    with_player(|s| s.playing = false);
}

#[flutter_rust_bridge::frb(sync)]
pub fn player_seek_ms(ms: u32) {
    with_player(|s| {
        let frame = ms as f64 * s.audio.sample_rate as f64 / 1000.0;
        s.st.set_position(frame.min(s.audio.frames() as f64));
        s.buf.clear();
        s.buf_pos = 0;
    });
}

/// Playback speed, clamped to 0.25..=1.50. With `preserve_pitch` the pitch stays put (WSOLA time-stretch); without it the
/// pitch follows the speed (resampling). Lock-free: it never waits for the audio thread.
#[flutter_rust_bridge::frb(sync)]
pub fn player_set_speed(speed: f64, preserve_pitch: bool) {
    RATE_BITS.store(speed.clamp(0.25, 1.5).to_bits(), Ordering::Relaxed);
    PRESERVE_PITCH.store(preserve_pitch, Ordering::Relaxed);
}

/// Loops [start_ms, end_ms). Ignored when end <= start.
#[flutter_rust_bridge::frb(sync)]
pub fn player_set_loop(start_ms: u32, end_ms: u32) {
    with_player(|s| {
        s.loop_frames = (end_ms > start_ms).then(|| {
            let k = s.audio.sample_rate as f64 / 1000.0;
            (start_ms as f64 * k, end_ms as f64 * k)
        });
    });
}

#[flutter_rust_bridge::frb(sync)]
pub fn player_clear_loop() {
    with_player(|s| s.loop_frames = None);
}

#[flutter_rust_bridge::frb(sync)]
pub fn player_position_ms() -> u32 {
    with_player(|s| {
        let pending = (s.buf.len() - s.buf_pos.min(s.buf.len())) as f64 / 2.0;
        let frame = (s.st.position() - rate() * pending).max(0.0);
        (frame * 1000.0 / s.audio.sample_rate as f64) as u32
    })
    .unwrap_or(0)
}

#[flutter_rust_bridge::frb(sync)]
pub fn player_is_playing() -> bool {
    with_player(|s| s.playing).unwrap_or(false)
}

/// Zoomed-in waveform data from the loaded audio: `[mode, sample_rate, ...]` (see `peaks::waveform_window`).
#[flutter_rust_bridge::frb(sync)]
pub fn player_waveform_window(start_ms: f64, end_ms: f64, buckets: u32) -> Vec<f32> {
    // Clone the Arc and release the player lock BEFORE the heavy loop, otherwise the audio callback
    // (which only try_locks) would output silence while the UI scans samples.
    match with_player(|s| s.audio.clone()) {
        Some(audio) => crate::peaks::waveform_window(&audio, start_ms, end_ms, buckets),
        None => Vec::new(),
    }
}
