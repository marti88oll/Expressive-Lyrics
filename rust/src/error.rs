use thiserror::Error;

#[derive(Debug, Error)]
pub enum LyricsError {
    #[error("I/O error: {0}")]
    Io(String),
    #[error("Unsupported or corrupt audio file: {0}")]
    Audio(String),
    #[error("Tag error: {0}")]
    Tag(String),
    #[error("File is read-only: {0}")]
    ReadOnly(String),
    #[error("File is locked or cannot be replaced: {0}")]
    Locked(String),
    #[error("Playback error: {0}")]
    Playback(String),
    #[error("Invalid data: {0}")]
    Invalid(String),
}

impl From<std::io::Error> for LyricsError {
    fn from(e: std::io::Error) -> Self {
        LyricsError::Io(e.to_string())
    }
}

pub type Result<T> = std::result::Result<T, LyricsError>;
