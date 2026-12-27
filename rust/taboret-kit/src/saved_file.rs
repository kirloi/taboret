//! The JSON files Taboret keeps.

use std::fs;
use std::io::{self, Write};
use std::path::{Path, PathBuf};

use serde::Serialize;
use serde::de::DeserializeOwned;

/// Nothing when there is no file. An unreadable one is set aside, never overwritten.
pub fn load<T: DeserializeOwned>(path: &Path) -> (Option<T>, Option<PathBuf>) {
    let data = match fs::read(path) {
        Ok(data) => data,
        Err(error) if error.kind() == io::ErrorKind::NotFound => return (None, None),
        // Set aside too: saving over what can't be read now could lose it.
        Err(_) => Vec::new(),
    };
    if let Ok(value) = serde_json::from_slice(&data) {
        return (Some(value), None);
    }
    let stamp = chrono::Utc::now().timestamp();
    let aside = path.with_extension(format!("unreadable-{stamp}.json"));
    let _ = fs::rename(path, &aside);
    (None, Some(aside))
}

/// Written beside the file and moved over it, so a crash halfway leaves the old one whole.
/// Readable by this user only: a clipboard history can hold anything that was copied.
pub fn save<T: Serialize>(value: &T, path: &Path) -> io::Result<()> {
    let folder = path.parent().ok_or(io::ErrorKind::InvalidInput)?;
    private_folder(folder)?;
    let data = serde_json::to_vec_pretty(value)?;
    let temporary = folder.join(format!(".{}.new", crate::new_id()));
    write_private(&temporary, &data)?;
    fs::rename(&temporary, path)
}

pub fn private_folder(folder: &Path) -> io::Result<()> {
    let mut builder = fs::DirBuilder::new();
    builder.recursive(true);
    #[cfg(unix)]
    std::os::unix::fs::DirBuilderExt::mode(&mut builder, 0o700);
    builder.create(folder)
}

pub fn write_private(path: &Path, data: &[u8]) -> io::Result<()> {
    let mut options = fs::OpenOptions::new();
    options.write(true).create(true).truncate(true);
    #[cfg(unix)]
    std::os::unix::fs::OpenOptionsExt::mode(&mut options, 0o600);
    let mut file = options.open(path)?;
    file.write_all(data)?;
    file.sync_all()
}
