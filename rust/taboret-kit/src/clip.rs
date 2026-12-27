use std::io;
use std::path::{Path, PathBuf};

use image::{DynamicImage, ImageFormat};
use serde::{Deserialize, Serialize};
use sha2::{Digest, Sha256};

use crate::{Colour, new_id, now, saved_file, text::fold};

#[derive(Clone, Copy, Debug, PartialEq, Serialize, Deserialize)]
#[serde(rename_all = "lowercase")]
pub enum Kind {
    Text,
    Link,
    Colour,
    Image,
    Files,
}

/// One thing that was copied.
#[derive(Clone, Debug, PartialEq, Serialize, Deserialize)]
#[serde(rename_all = "camelCase")]
pub struct Clip {
    pub id: String,
    pub kind: Kind,
    /// The plain text; for files, their paths, one per line; for images, their size.
    pub text: String,
    /// Formatting, kept so pasting gives back what was copied.
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub html: Option<String>,
    /// The PNG's file name in the clips folder.
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub image_file: Option<String>,
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub app: Option<String>,
    pub date: f64,
    #[serde(default)]
    pub pinned: bool,
}

const LARGEST_IMAGE: usize = 20_000_000;
const LARGEST_TEXT: usize = 1_000_000;
/// Formatting past this is dropped and the plain text kept: the whole history is written on every copy.
const LARGEST_FORMATTING: usize = 200_000;

impl Clip {
    fn new(kind: Kind, text: String, app: Option<String>) -> Self {
        Self { id: new_id(), kind, text, html: None, image_file: None, app, date: now(), pinned: false }
    }

    /// None when there is nothing to keep.
    pub fn from_text(text: String, html: Option<String>, app: Option<String>) -> Option<Self> {
        if text.trim().is_empty() || text.len() > LARGEST_TEXT {
            return None;
        }
        let html = html.filter(|h| !h.is_empty() && h.len() <= LARGEST_FORMATTING);
        Some(Self { html, ..Self::new(kind_of(&text), text, app) })
    }

    pub fn from_files(files: &[PathBuf], app: Option<String>) -> Option<Self> {
        let paths: Vec<_> = files.iter().map(|f| f.to_string_lossy()).collect();
        (!paths.is_empty()).then(|| Self::new(Kind::Files, paths.join("\n"), app))
    }

    /// With the PNG to write beside the history.
    pub fn from_image(image: &DynamicImage, app: Option<String>) -> Option<(Self, Vec<u8>)> {
        let mut png = Vec::new();
        image.write_to(&mut io::Cursor::new(&mut png), ImageFormat::Png).ok()?;
        if png.len() > LARGEST_IMAGE {
            return None;
        }
        let text = format!("Image {} × {}", image.width(), image.height());
        // Named by content, so the same image is stored once.
        let name: String = Sha256::digest(&png).iter().map(|b| format!("{b:02x}")).collect();
        Some((Self { image_file: Some(name + ".png"), ..Self::new(Kind::Image, text, app) }, png))
    }

    /// Copying the same thing again moves it up instead of adding it twice.
    fn is_same(&self, other: &Self) -> bool {
        self.kind == other.kind
            && if self.kind == Kind::Image {
                self.image_file == other.image_file
            } else {
                self.text == other.text
            }
    }
}

pub fn kind_of(text: &str) -> Kind {
    let text = text.trim();
    if text.starts_with('#') && Colour::from_hex(text).is_some() {
        return Kind::Colour;
    }
    let lower = text.to_lowercase();
    let rest = lower.strip_prefix("https://").or_else(|| lower.strip_prefix("http://"));
    let has_host = rest.is_some_and(|r| !r.is_empty() && !r.starts_with(['/', '?', '#', ':']));
    if has_host && !text.contains(char::is_whitespace) { Kind::Link } else { Kind::Text }
}

/// The history. Pinned clips are never removed by the limit or by clearing, and don't count.
#[derive(Clone, Debug, PartialEq, Serialize, Deserialize)]
pub struct History {
    pub clips: Vec<Clip>,
    limit: usize,
}

impl Default for History {
    fn default() -> Self {
        Self { clips: Vec::new(), limit: 30 }
    }
}

/// What falls off the end is given back, so its files can be removed.
impl History {
    pub fn limit(&self) -> usize {
        self.limit
    }

    /// Only steps of ten, from 10 to 100.
    pub fn set_limit(&mut self, limit: usize) -> Vec<Clip> {
        self.limit = if limit.is_multiple_of(10) && (10..=100).contains(&limit) { limit } else { 30 };
        self.trim()
    }

    pub fn add(&mut self, mut clip: Clip) -> Vec<Clip> {
        if let Some(i) = self.clips.iter().position(|c| c.is_same(&clip)) {
            let old = self.clips.remove(i);
            clip.id = old.id;
            clip.pinned = old.pinned;
        }
        self.clips.insert(0, clip);
        self.trim()
    }

    fn trim(&mut self) -> Vec<Clip> {
        let (mut unpinned, limit) = (0, self.limit);
        self.split(|clip| {
            unpinned += usize::from(!clip.pinned);
            clip.pinned || unpinned <= limit
        })
    }

    /// Everything that isn't pinned.
    pub fn clear(&mut self) -> Vec<Clip> {
        self.split(|clip| clip.pinned)
    }

    pub fn remove(&mut self, id: &str) -> Vec<Clip> {
        self.split(|clip| clip.id != id)
    }

    fn split(&mut self, keep: impl FnMut(&Clip) -> bool) -> Vec<Clip> {
        let (kept, dropped) = std::mem::take(&mut self.clips).into_iter().partition(keep);
        self.clips = kept;
        dropped
    }

    /// Pinned first, then newest.
    pub fn matching(&self, query: &str, kind: Option<Kind>) -> Vec<&Clip> {
        let query = fold(query);
        let has = |text: &str| fold(text).contains(&query);
        let mut found: Vec<&Clip> = self
            .clips
            .iter()
            .filter(|c| kind.is_none_or(|k| c.kind == k))
            .filter(|c| query.is_empty() || has(&c.text) || c.app.as_deref().is_some_and(has))
            .collect();
        found.sort_by_key(|c| !c.pinned);
        found
    }

    pub fn load(path: &Path) -> (Self, Option<PathBuf>) {
        let (value, aside) = saved_file::load(path);
        (value.unwrap_or_default(), aside)
    }

    pub fn save(&self, path: &Path) -> io::Result<()> {
        saved_file::save(self, path)
    }
}
