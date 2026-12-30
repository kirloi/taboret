//! Everything the windows show. It lives here, once: every window is told when it changes.

use std::path::{Path, PathBuf};
use std::sync::{Mutex, MutexGuard};

use serde::{Deserialize, Serialize};
use taboret_kit::clip::{Clip, History, Kind};
use taboret_kit::library::{Library, Palette, Swatch};
use taboret_kit::rename::{self, Item, Pair, Rule};
use taboret_kit::shortcuts::ShortcutBook;
use taboret_kit::window_zone::{GAPS, WindowPlan, WindowZone};
use taboret_kit::{Colour, ColourFormat, saved_file};
use tauri::{AppHandle, Emitter, Manager};

use crate::shortcuts::Action;
use crate::system::App;

#[derive(Clone, Default, PartialEq, Serialize, Deserialize)]
#[serde(rename_all = "camelCase", default)]
pub struct Settings {
    /// `light`, `dark`, or empty to follow the system.
    pub theme: String,
    /// Off until asked for: nothing is read before that.
    pub clipboard: bool,
    pub excluded: Vec<App>,
    /// The apps with a format of their own. The library knows only their ids.
    pub apps: Vec<App>,
    pub on_top: bool,
    /// Off until asked for: Taboret doesn't go online before that.
    pub updates: bool,
    pub last_check: f64,
    pub shortcuts: ShortcutBook,
    pub windows: Windows,
}

/// How windows are put in their places.
#[derive(Clone, PartialEq, Serialize, Deserialize)]
#[serde(rename_all = "camelCase", default)]
pub struct Windows {
    /// Off until asked for: no shortcuts taken, no window watched.
    pub on: bool,
    /// Whether dragging a window to an edge gives it a place.
    pub drags: bool,
    /// Windows doesn't snap at the edges while Taboret is open.
    pub takes_over: bool,
    pub gap: i32,
    pub plan: WindowPlan,
}

impl Default for Windows {
    fn default() -> Self {
        Self { on: false, drags: true, takes_over: false, gap: 0, plan: WindowPlan::default() }
    }
}

#[derive(Default)]
pub struct Data {
    pub library: Library,
    pub history: History,
    pub settings: Settings,
    pub rename: Renaming,
    pub problem: Option<String>,
    pub update: Update,
    /// Keys the system refused, because something else has them.
    pub refused: Vec<Action>,
    /// The app in front before Taboret, which decides the format.
    pub other: Option<App>,
}

#[derive(Clone, Default, Serialize)]
#[serde(rename_all = "camelCase")]
pub struct Update {
    pub available: Option<String>,
    /// Without it there is only the download page.
    pub can_install: bool,
    /// On this computer, whole.
    pub is_ready: bool,
    /// Asking, or downloading.
    pub is_checking: bool,
    pub answer: Option<String>,
}

#[derive(Default)]
pub struct Renaming {
    pub files: Vec<PathBuf>,
    pub rule: Rule,
    pub items: Vec<Item>,
    pub undo: Vec<Pair>,
    pub message: Option<String>,
}

impl Renaming {
    pub fn plan(&mut self) {
        self.items = rename::plan(&self.files, &self.rule);
    }

    /// Empties the fields and stays in the same mode.
    fn reset_rule(&mut self) {
        self.rule = Rule { mode: self.rule.mode, ..Rule::default() };
    }

    pub fn add(&mut self, mut paths: Vec<PathBuf>) {
        paths.retain(|p| p.exists() && !self.files.contains(p));
        paths.sort_by_cached_key(|p| taboret_kit::text::natural_key(&name(p)));
        if !paths.is_empty() {
            self.message = None;
            self.files.append(&mut paths);
        }
        self.plan();
    }

    pub fn remove(&mut self, path: &Path) {
        self.files.retain(|f| f != path);
        self.plan();
    }

    pub fn clear(&mut self) {
        self.files.clear();
        self.message = None;
        self.reset_rule();
        self.plan();
    }

    pub fn run(&mut self) -> Result<(), String> {
        // Again: the folder may have changed since the preview was made.
        self.plan();
        if !self.can_run() {
            return Ok(());
        }
        let pairs: Vec<Pair> =
            self.items.iter().filter(|i| i.changes()).map(|i| (i.from.clone(), i.to.clone())).collect();
        self.undo = rename::run(&pairs)?;
        self.message = Some(format!("{} renamed", pairs.len()));
        self.files = self.items.iter().map(|i| i.to.clone()).collect();
        // The names are already changed: the same rule would change them twice.
        self.reset_rule();
        self.plan();
        Ok(())
    }

    pub fn undo(&mut self) -> Result<(), String> {
        rename::run(&self.undo)?;
        for (from, to) in std::mem::take(&mut self.undo) {
            self.files.iter_mut().filter(|f| **f == from).for_each(|f| *f = to.clone());
        }
        self.message = Some("The old names are back".into());
        self.plan();
        Ok(())
    }

    fn can_run(&self) -> bool {
        self.items.iter().any(Item::changes) && self.items.iter().all(|i| i.problem.is_none())
    }
}

pub fn name(path: &Path) -> String {
    path.file_name().unwrap_or_default().to_string_lossy().into_owned()
}

/// The data, and where it is kept.
pub struct Store {
    data: Mutex<Data>,
    folder: PathBuf,
}

impl Store {
    pub fn open(folder: PathBuf) -> Self {
        let mut aside = Vec::new();
        let (library, bad) = Library::load(&folder.join("library.json"));
        aside.extend(bad.map(|p| ("The saved palettes", p)));
        let (history, bad) = History::load(&folder.join("clips/history.json"));
        aside.extend(bad.map(|p| ("The clipboard history", p)));
        let (settings, bad) = saved_file::load::<Settings>(&folder.join("settings.json"));
        aside.extend(bad.map(|p| ("The settings", p)));
        let lines: Vec<_> = aside
            .iter()
            .map(|(what, p)| format!("{what} couldn’t be read. The file was kept as {}.", p.display()))
            .collect();
        let problem = (!lines.is_empty()).then(|| lines.join("\n"));
        let mut settings = settings.unwrap_or_default();
        // A file changed by hand can say anything.
        if !settings.windows.plan.is_valid() {
            settings.windows.plan = WindowPlan::default();
        }
        if !GAPS.contains(&settings.windows.gap) {
            settings.windows.gap = 0;
        }
        Self { data: Mutex::new(Data { library, history, settings, problem, ..Data::default() }), folder }
    }

    pub fn data(&self) -> MutexGuard<'_, Data> {
        self.data.lock().unwrap_or_else(|broken| broken.into_inner())
    }

    pub fn clips_folder(&self) -> PathBuf {
        self.folder.join("clips")
    }

    /// A clip's picture. The name comes from a file on disk, so it is kept inside the folder.
    pub fn picture(&self, clip: &Clip) -> Option<PathBuf> {
        Some(self.clips_folder().join(Path::new(clip.image_file.as_ref()?).file_name()?))
    }

    /// Makes a change, and saves only what it touched.
    fn change<T>(&self, edit: impl FnOnce(&mut Data) -> T) -> T {
        let mut data = self.data();
        let (library, settings) = (data.library.clone(), data.settings.clone());
        let answer = edit(&mut data);
        if data.library != library
            && let Err(e) = data.library.save(&self.folder.join("library.json"))
        {
            data.problem = Some(format!("Your palettes couldn’t be saved: {e}"));
        }
        if data.settings != settings
            && let Err(e) = saved_file::save(&data.settings, &self.folder.join("settings.json"))
        {
            data.problem = Some(format!("The settings couldn’t be saved: {e}"));
        }
        answer
    }

    /// Changes the clipboard history. What `edit` gives back went, and its pictures go too.
    fn change_clips(&self, edit: impl FnOnce(&mut History) -> Vec<Clip>) {
        let mut data = self.data();
        let dropped = edit(&mut data.history);
        if let Err(e) = data.history.save(&self.clips_folder().join("history.json")) {
            data.problem = Some(format!("The clipboard history couldn’t be saved: {e}"));
        }
        for clip in dropped.iter().filter(|c| c.image_file.is_some()) {
            let is_used = data.history.clips.iter().any(|c| c.image_file == clip.image_file);
            if let Some(path) = self.picture(clip).filter(|_| !is_used) {
                let _ = std::fs::remove_file(path);
            }
        }
    }
}

pub fn store(app: &AppHandle) -> tauri::State<'_, Store> {
    app.state::<Store>()
}

pub fn tell(app: &AppHandle) {
    let _ = app.emit("state", snapshot(app));
}

pub fn change<T>(app: &AppHandle, edit: impl FnOnce(&mut Data) -> T) -> T {
    let answer = store(app).change(edit);
    tell(app);
    answer
}

pub fn change_clips(app: &AppHandle, edit: impl FnOnce(&mut History) -> Vec<Clip>) {
    store(app).change_clips(edit);
    let _ = app.emit("clips", ());
    tell(app);
}

pub fn problem(app: &AppHandle, text: impl Into<String>) {
    change(app, |data| data.problem = Some(text.into()));
}

// What the windows get.

/// A colour with its name in hex, which is how the windows compare them.
#[derive(Clone, Serialize)]
pub struct Shown {
    #[serde(flatten)]
    colour: Colour,
    pub hex: String,
}

impl From<Colour> for Shown {
    fn from(colour: Colour) -> Self {
        Self { colour, hex: colour.hex() }
    }
}

#[derive(Clone, Serialize)]
pub struct ShownSwatch {
    id: String,
    name: String,
    colour: Shown,
}

impl From<&Swatch> for ShownSwatch {
    fn from(s: &Swatch) -> Self {
        Self { id: s.id.clone(), name: s.name.clone(), colour: s.colour.into() }
    }
}

#[derive(Clone, Serialize)]
struct ShownPalette {
    id: String,
    name: String,
    notes: String,
    locked: bool,
    swatches: Vec<ShownSwatch>,
}

impl From<&Palette> for ShownPalette {
    fn from(p: &Palette) -> Self {
        Self {
            id: p.id.clone(),
            name: p.name.clone(),
            notes: p.notes.clone().unwrap_or_default(),
            locked: p.is_locked(),
            swatches: p.swatches.iter().map(Into::into).collect(),
        }
    }
}

#[derive(Clone, Serialize)]
struct ShownFile {
    path: PathBuf,
    old: String,
    new: String,
    changes: bool,
    problem: Option<&'static str>,
}

#[derive(Clone, Serialize)]
#[serde(rename_all = "camelCase")]
struct ShownRenaming {
    rule: Rule,
    files: Vec<ShownFile>,
    /// What the rule does to a made-up name, for before there are files.
    example: String,
    changes: usize,
    can_run: bool,
    can_undo: bool,
    message: Option<String>,
}

#[derive(Clone, Serialize)]
struct ShownKeys {
    action: Action,
    title: String,
    keys: Option<String>,
    refused: bool,
}

#[derive(Clone, Serialize)]
#[serde(rename_all = "camelCase")]
pub struct Snapshot {
    history: Vec<ShownSwatch>,
    palettes: Vec<ShownPalette>,
    active_palette: Option<String>,
    formats: Vec<ColourFormat>,
    custom_formats: Vec<ColourFormat>,
    default_format: String,
    app_formats: Vec<(App, String)>,
    placeholders: &'static str,
    clips: usize,
    unpinned: usize,
    clip_limit: usize,
    rename: ShownRenaming,
    settings: Settings,
    shortcuts: Vec<ShownKeys>,
    problem: Option<String>,
    update: Update,
    version: &'static str,
    /// Whether the system says which app is in front.
    knows_apps: bool,
    /// Whether Taboret can move the windows of other apps here.
    knows_windows: bool,
    /// Ready-made layouts that can still be added.
    other_layouts: Vec<WindowZone>,
    gaps: [i32; 4],
}

pub fn snapshot(app: &AppHandle) -> Snapshot {
    let store = store(app);
    let data = store.data();
    let (library, renaming) = (&data.library, &data.rename);
    let app_name = |id: &String| {
        let known = data.settings.apps.iter().find(|a| a.id == *id).cloned();
        known.unwrap_or_else(|| App { id: id.clone(), name: id.clone() })
    };
    Snapshot {
        history: library
            .history
            .iter()
            .map(|c| ShownSwatch { id: c.hex(), ..ShownSwatch::from(&Swatch::named(*c)) })
            .collect(),
        palettes: library.palettes.iter().map(Into::into).collect(),
        active_palette: library.active_palette.clone(),
        formats: library.formats(),
        custom_formats: library.custom_formats.clone(),
        default_format: library.default_format.clone(),
        app_formats: library.app_formats.iter().map(|(id, f)| (app_name(id), f.clone())).collect(),
        placeholders: taboret_kit::format::PLACEHOLDERS,
        clips: data.history.clips.len(),
        unpinned: data.history.clips.iter().filter(|c| !c.pinned).count(),
        clip_limit: data.history.limit(),
        rename: ShownRenaming {
            rule: renaming.rule.clone(),
            files: renaming
                .items
                .iter()
                .map(|i| ShownFile {
                    path: i.from.clone(),
                    old: name(&i.from),
                    new: name(&i.to),
                    changes: i.changes(),
                    problem: i.problem,
                })
                .collect(),
            example: renaming.rule.example("Holiday photo", "jpg"),
            changes: renaming.items.iter().filter(|i| i.changes()).count(),
            can_run: renaming.can_run(),
            can_undo: !renaming.undo.is_empty(),
            message: renaming.message.clone(),
        },
        settings: data.settings.clone(),
        shortcuts: Action::all(&data.settings)
            .into_iter()
            .map(|action| ShownKeys {
                title: action.title(&data.settings),
                keys: action.keys(&data.settings.shortcuts),
                refused: data.refused.contains(&action),
                action,
            })
            .collect(),
        problem: data.problem.clone(),
        update: data.update.clone(),
        version: env!("CARGO_PKG_VERSION"),
        knows_apps: cfg!(windows),
        knows_windows: cfg!(windows),
        other_layouts: data.settings.windows.plan.others(),
        gaps: GAPS,
    }
}

/// A clip as a row: one line of it, however long it is.
#[derive(Clone, Serialize)]
pub struct ShownClip {
    id: String,
    kind: Kind,
    title: String,
    app: Option<String>,
    /// Seconds since then.
    age: f64,
    pinned: bool,
    colour: Option<Shown>,
}

impl From<&Clip> for ShownClip {
    fn from(clip: &Clip) -> Self {
        let title = if clip.kind == Kind::Files {
            let first = clip.text.lines().next().map(|p| name(Path::new(p))).unwrap_or_default();
            match clip.text.lines().count() {
                0 | 1 => first,
                n => format!("{first} and {} more", n - 1),
            }
        } else {
            // Enough for one line; a megabyte of text would stall the list.
            clip.text.chars().take(200).collect::<String>().split_whitespace().collect::<Vec<_>>().join(" ")
        };
        let colour = (clip.kind == Kind::Colour).then(|| Colour::from_hex(clip.text.trim())).flatten();
        Self {
            id: clip.id.clone(),
            kind: clip.kind,
            title,
            app: clip.app.clone(),
            age: (taboret_kit::now() - clip.date).max(0.0),
            pinned: clip.pinned,
            colour: colour.map(Into::into),
        }
    }
}
