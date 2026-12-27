use std::collections::BTreeMap;
use std::io;
use std::path::{Path, PathBuf};

use serde::{Deserialize, Serialize};

use crate::{Colour, ColourFormat, names, new_id, now, saved_file};

#[derive(Clone, Debug, PartialEq, Serialize, Deserialize)]
pub struct Swatch {
    pub id: String,
    pub name: String,
    pub colour: Colour,
}

impl Swatch {
    pub fn new(name: &str, colour: Colour) -> Self {
        Self { id: new_id(), name: name.into(), colour }
    }

    pub fn named(colour: Colour) -> Self {
        Self::new(names::name(colour), colour)
    }
}

/// What isn't always there is optional, so libraries saved by an earlier version still open.
#[derive(Clone, Debug, PartialEq, Serialize, Deserialize)]
pub struct Palette {
    pub id: String,
    pub name: String,
    pub swatches: Vec<Swatch>,
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub notes: Option<String>,
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub created: Option<f64>,
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub modified: Option<f64>,
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub locked: Option<bool>,
}

impl Palette {
    pub fn new(name: &str, swatches: Vec<Swatch>) -> Self {
        let created = Some(now());
        Self {
            id: new_id(),
            name: name.into(),
            swatches,
            notes: None,
            created,
            modified: created,
            locked: None,
        }
    }

    pub fn is_locked(&self) -> bool {
        self.locked == Some(true)
    }

    /// A new palette with the same colours, unlocked.
    pub fn duplicate(&self) -> Self {
        let swatches = self.swatches.iter().map(|s| Swatch::new(&s.name, s.colour)).collect();
        Self { notes: self.notes.clone(), ..Self::new(&format!("{} copy", self.name), swatches) }
    }
}

/// Everything Taboret remembers about colour, saved as one JSON file.
#[derive(Clone, Debug, PartialEq, Serialize, Deserialize)]
#[serde(rename_all = "camelCase")]
pub struct Library {
    pub palettes: Vec<Palette>,
    /// The palette picked colours also go into.
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub active_palette: Option<String>,
    pub history: Vec<Colour>,
    pub custom_formats: Vec<ColourFormat>,
    pub default_format: String,
    /// An app, to the format copied while it is in front.
    pub app_formats: BTreeMap<String, String>,
}

impl Default for Library {
    fn default() -> Self {
        Self {
            palettes: Vec::new(),
            active_palette: None,
            history: Vec::new(),
            custom_formats: Vec::new(),
            default_format: "hex".into(),
            app_formats: BTreeMap::new(),
        }
    }
}

impl Library {
    pub const HISTORY_LIMIT: usize = 60;

    pub fn formats(&self) -> Vec<ColourFormat> {
        let mut formats = ColourFormat::built_in();
        formats.extend(self.custom_formats.iter().cloned());
        formats
    }

    /// The app's own format, else the default, else Hex.
    pub fn format_for(&self, app: Option<&str>) -> ColourFormat {
        let mut formats = self.formats();
        let wanted = app.and_then(|a| self.app_formats.get(a));
        let find = |id: &String| formats.iter().position(|f| f.id == *id);
        let at = wanted.and_then(find).or_else(|| find(&self.default_format)).unwrap_or(0);
        formats.swap_remove(at)
    }

    pub fn remember(&mut self, colour: Colour) {
        self.history.retain(|c| *c != colour);
        self.history.insert(0, colour);
        self.history.truncate(Self::HISTORY_LIMIT);
    }

    pub fn palette(&self, id: &str) -> Option<&Palette> {
        self.palettes.iter().find(|p| p.id == id)
    }

    /// Every edit goes through here: a locked palette refuses it, and the date follows.
    pub fn change(&mut self, id: &str, edit: impl FnOnce(&mut Palette)) -> bool {
        let Some(palette) = self.palettes.iter_mut().find(|p| p.id == id && !p.is_locked()) else {
            return false;
        };
        let old = palette.clone();
        edit(palette);
        if *palette == old {
            return false;
        }
        palette.modified = Some(now());
        true
    }

    pub fn delete(&mut self, id: &str) {
        self.palettes.retain(|p| p.id != id);
        if self.active_palette.as_deref() == Some(id) {
            self.active_palette = None;
        }
    }

    /// No file is an empty library. An unreadable one is set aside, never overwritten.
    pub fn load(path: &Path) -> (Self, Option<PathBuf>) {
        let (value, aside) = saved_file::load(path);
        (value.unwrap_or_default(), aside)
    }

    pub fn save(&self, path: &Path) -> io::Result<()> {
        saved_file::save(self, path)
    }
}
