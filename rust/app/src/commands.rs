//! What the windows can ask for.

use std::path::{Path, PathBuf};

use serde::{Deserialize, Serialize};
use taboret_kit::clip::{Clip, Kind};
use taboret_kit::hsl::{BoardField, Hsl};
use taboret_kit::library::{Palette, Swatch};
use taboret_kit::palette_file::{self, PaletteFile};
use taboret_kit::rename::Rule;
use taboret_kit::scale::{self, Sort};
use taboret_kit::vision::Vision;
use taboret_kit::window_zone::{GAPS, ScreenEdge, WindowZone};
use taboret_kit::{Colour, ColourFormat, contrast as grades, names, picture, update_check};
use tauri::async_runtime::spawn_blocking;
use tauri::http::{Response, StatusCode, header};
use tauri::{AppHandle, WebviewWindow};
use tauri_plugin_autostart::ManagerExt;
use tauri_plugin_dialog::DialogExt;
use tauri_plugin_opener::OpenerExt;

use crate::shortcuts::Action;
use crate::state::{self, Shown, ShownClip, ShownSwatch, Snapshot, change, change_clips, problem, store};
use crate::system::App;
use crate::{clipboard, layouts, picking, shortcuts, updates, windows};

fn text(error: impl std::fmt::Display) -> String {
    error.to_string()
}

#[tauri::command]
pub fn snapshot(app: AppHandle) -> Snapshot {
    state::snapshot(&app)
}

/// The simple ones: they change something, and every window hears about it.
#[derive(Deserialize)]
#[serde(tag = "do", rename_all = "camelCase", rename_all_fields = "camelCase")]
pub enum Act {
    // Colours.
    Copy {
        colour: Colour,
        format: Option<String>,
    },
    CopyText {
        text: String,
    },
    Remember {
        colour: Colour,
    },
    Forget {
        colour: Colour,
    },
    ClearHistory,
    AddPalette {
        name: String,
        colours: Vec<Colour>,
    },
    /// The shades on the board, as a palette with their own names.
    AddShades {
        colour: Colour,
    },
    AddTo {
        palette: String,
        colour: Colour,
    },
    RemoveFrom {
        palette: String,
        swatch: String,
    },
    NameSwatch {
        palette: String,
        swatch: String,
        name: String,
    },
    MoveSwatch {
        palette: String,
        swatch: String,
        by: isize,
    },
    NamePalette {
        palette: String,
        name: String,
    },
    DescribePalette {
        palette: String,
        notes: String,
    },
    LockPalette {
        palette: String,
        locked: bool,
    },
    MovePalette {
        palette: String,
        by: isize,
    },
    DuplicatePalette {
        palette: String,
    },
    DeletePalette {
        palette: String,
    },
    SendPicksTo {
        palette: Option<String>,
    },
    SetFormat {
        format: String,
    },
    AddFormat {
        name: String,
        template: String,
    },
    DeleteFormat {
        format: String,
    },
    SetAppFormat {
        app: App,
        format: Option<String>,
    },
    // Clipboard.
    KeepClips {
        on: bool,
    },
    PinClip {
        clip: String,
    },
    DeleteClip {
        clip: String,
    },
    ClearClips,
    LimitClips {
        limit: usize,
    },
    OpenLink {
        clip: String,
    },
    PaletteFromClip {
        clip: String,
    },
    Exclude {
        app: App,
        excluded: bool,
    },
    // Renamer.
    SetRule {
        rule: Rule,
    },
    LeaveOut {
        path: PathBuf,
    },
    ClearFiles,
    Rename,
    UndoRename,
    // Windows.
    ManageWindows {
        on: bool,
    },
    PlaceByDragging {
        on: bool,
    },
    ReplaceSnap {
        on: bool,
    },
    SetGap {
        gap: i32,
    },
    /// A ready-made one, or a new one to draw on.
    AddLayout {
        ready: Option<String>,
    },
    ChangeLayout {
        zone: WindowZone,
    },
    DeleteLayout {
        zone: String,
    },
    SetEdge {
        edge: ScreenEdge,
        zone: Option<String>,
    },
    MoveWindow {
        action: Action,
    },
    // The app.
    Dismiss,
    SetTheme {
        theme: String,
    },
    KeepOnTop {
        on: bool,
    },
    StartAtLogin {
        on: bool,
    },
    TellUpdates {
        on: bool,
    },
    CheckUpdates,
    InstallUpdate,
    Download,
    Later,
    ChoosingKeys {
        on: bool,
    },
    OpenWindow,
    OpenSettings {
        page: Option<String>,
    },
    Quit,
}

#[tauri::command]
pub async fn act(app: AppHandle, window: WebviewWindow, act: Act) -> Result<(), String> {
    let done = spawn_blocking({
        let app = app.clone();
        move || perform(&app, &window, act)
    });
    if let Err(reason) = done.await.map_err(text)? {
        problem(&app, reason);
    }
    Ok(())
}

fn step<T>(list: &mut [T], at: Option<usize>, by: isize) {
    if let Some(from) = at
        && let Some(to) = from.checked_add_signed(by).filter(|to| *to < list.len())
    {
        list.swap(from, to);
    }
}

fn perform(app: &AppHandle, window: &WebviewWindow, act: Act) -> Result<(), String> {
    match act {
        Act::Copy { colour, format } => {
            let formats = store(app).data().library.formats();
            picking::copy(app, colour, formats.iter().find(|f| Some(&f.id) == format.as_ref()));
        }
        Act::CopyText { text } => clipboard::copy_text(app, &text),
        Act::Remember { colour } => change(app, |d| d.library.remember(colour)),
        Act::Forget { colour } => change(app, |d| d.library.history.retain(|c| *c != colour)),
        Act::ClearHistory => change(app, |d| d.library.history.clear()),
        Act::AddPalette { name, colours } => {
            add_palette(app, Palette::new(&name, colours.into_iter().map(Swatch::named).collect()));
        }
        Act::AddShades { colour } => {
            add_palette(app, Palette::new(&format!("{} shades", names::name(colour)), scale::make(colour)));
        }
        Act::AddTo { palette, colour } => {
            change(app, |d| d.library.change(&palette, |p| p.swatches.push(Swatch::named(colour))));
        }
        Act::RemoveFrom { palette, swatch } => {
            change(app, |d| d.library.change(&palette, |p| p.swatches.retain(|s| s.id != swatch)));
        }
        Act::NameSwatch { palette, swatch, name } => {
            change(app, |d| {
                d.library.change(&palette, |p| {
                    p.swatches.iter_mut().filter(|s| s.id == swatch).for_each(|s| s.name = name.clone());
                })
            });
        }
        Act::MoveSwatch { palette, swatch, by } => {
            change(app, |d| {
                d.library.change(&palette, |p| {
                    let at = p.swatches.iter().position(|s| s.id == swatch);
                    step(&mut p.swatches, at, by);
                })
            });
        }
        Act::NamePalette { palette, name } => {
            change(app, |d| d.library.change(&palette, |p| p.name = name));
        }
        Act::DescribePalette { palette, notes } => {
            change(app, |d| d.library.change(&palette, |p| p.notes = (!notes.is_empty()).then_some(notes)));
        }
        Act::LockPalette { palette, locked } => change(app, |d| {
            // Not through `change`, which refuses a locked one.
            let found = d.library.palettes.iter_mut().find(|p| p.id == palette);
            found.into_iter().for_each(|p| p.locked = Some(locked));
        }),
        Act::MovePalette { palette, by } => change(app, |d| {
            let at = d.library.palettes.iter().position(|p| p.id == palette);
            step(&mut d.library.palettes, at, by);
        }),
        Act::DuplicatePalette { palette } => {
            let copy = store(app).data().library.palette(&palette).map(Palette::duplicate);
            copy.into_iter().for_each(|p| add_palette(app, p));
        }
        Act::DeletePalette { palette } => change(app, |d| d.library.delete(&palette)),
        Act::SendPicksTo { palette } => change(app, |d| d.library.active_palette = palette),
        Act::SetFormat { format } => change(app, |d| d.library.default_format = format),
        Act::AddFormat { name, template } => {
            change(app, |d| d.library.custom_formats.push(ColourFormat::new(&name, &template)));
        }
        Act::DeleteFormat { format } => change(app, |d| {
            d.library.custom_formats.retain(|f| f.id != format);
            d.library.app_formats.retain(|_, f| *f != format);
            if d.library.default_format == format {
                d.library.default_format = "hex".into();
            }
        }),
        Act::SetAppFormat { app: other, format } => change(app, |d| {
            d.settings.apps.retain(|a| a.id != other.id);
            match format {
                Some(format) => {
                    d.library.app_formats.insert(other.id.clone(), format);
                    d.settings.apps.push(other);
                }
                None => drop(d.library.app_formats.remove(&other.id)),
            }
        }),
        Act::KeepClips { on } => change(app, |d| d.settings.clipboard = on),
        Act::PinClip { clip } => change_clips(app, |h| {
            h.clips.iter_mut().filter(|c| c.id == clip).for_each(|c| c.pinned = !c.pinned);
            h.set_limit(h.limit())
        }),
        Act::DeleteClip { clip } => change_clips(app, |h| h.remove(&clip)),
        Act::ClearClips => change_clips(app, |h| h.clear()),
        Act::LimitClips { limit } => change_clips(app, |h| h.set_limit(limit)),
        Act::OpenLink { clip } => {
            let clip =
                find(app, &clip).filter(|c| c.kind == Kind::Link).ok_or("It is no longer in the history.")?;
            app.opener().open_url(clip.text.trim(), None::<&str>).map_err(text)?;
        }
        Act::PaletteFromClip { clip } => {
            let path = find(app, &clip).and_then(|c| store(app).picture(&c));
            let palette = path.and_then(|p| from_picture(&p, "From an image"));
            add_palette(app, palette.ok_or("The image’s colours couldn’t be read.")?);
        }
        Act::Exclude { app: other, excluded } => change(app, |d| {
            d.settings.excluded.retain(|a| a.id != other.id);
            if excluded {
                d.settings.excluded.push(other);
            }
        }),
        Act::SetRule { rule } => change(app, |d| {
            d.rename.rule = rule;
            d.rename.plan();
        }),
        Act::LeaveOut { path } => change(app, |d| d.rename.remove(&path)),
        Act::ClearFiles => change(app, |d| d.rename.clear()),
        Act::Rename => change(app, |d| d.rename.run())?,
        Act::UndoRename => change(app, |d| d.rename.undo())?,
        Act::ManageWindows { on } => {
            change(app, |d| d.settings.windows.on = on);
            layouts::update(app);
            shortcuts::update(app, false);
        }
        Act::PlaceByDragging { on } => change(app, |d| d.settings.windows.drags = on),
        Act::ReplaceSnap { on } => {
            change(app, |d| d.settings.windows.takes_over = on);
            layouts::update(app);
        }
        Act::SetGap { gap } if GAPS.contains(&gap) => change(app, |d| d.settings.windows.gap = gap),
        Act::SetGap { .. } => {}
        Act::AddLayout { ready } => {
            change(app, |d| d.settings.windows.plan.add(ready.as_deref()));
            // A ready-made one can come with keys.
            shortcuts::update(app, false);
        }
        Act::ChangeLayout { zone } => {
            change(app, |d| d.settings.windows.plan.change(zone));
        }
        Act::DeleteLayout { zone } => {
            change(app, |d| {
                d.settings.windows.plan.remove(&zone);
                d.settings.shortcuts.forget(&String::from(Action::Zone(zone)));
            });
            shortcuts::update(app, false);
        }
        Act::SetEdge { edge, zone } => change(app, |d| d.settings.windows.plan.set_edge(edge, zone)),
        Act::MoveWindow { action } => layouts::perform(app, &action)?,
        Act::Dismiss => change(app, |d| d.problem = None),
        Act::SetTheme { theme } => {
            change(app, |d| d.settings.theme = theme);
            windows::apply_theme(app);
        }
        Act::KeepOnTop { on } => {
            change(app, |d| d.settings.on_top = on);
            window.set_always_on_top(on).map_err(text)?;
        }
        Act::StartAtLogin { on } => {
            let login = app.autolaunch();
            if on { login.enable() } else { login.disable() }.map_err(text)?;
        }
        Act::TellUpdates { on } => {
            change(app, |d| d.settings.updates = on);
            if on {
                updates::check(app);
            }
        }
        Act::CheckUpdates => updates::check(app),
        Act::InstallUpdate => {
            if updates::download(app) {
                updates::open_again();
                app.exit(0);
            }
        }
        Act::Download => {
            app.opener().open_url(update_check::PAGE, None::<&str>).map_err(text)?;
            change(app, |d| d.update.available = None);
        }
        // The next daily check says it again.
        Act::Later => change(app, |d| d.update.available = None),
        Act::ChoosingKeys { on } => shortcuts::update(app, on),
        Act::OpenWindow => windows::show(app),
        Act::OpenSettings { page } => windows::show_settings(app, page),
        Act::Quit => app.exit(0),
    }
    Ok(())
}

// Colours.

#[tauri::command]
pub async fn pick(app: AppHandle, window: WebviewWindow, into: picking::Into) -> Option<Shown> {
    picking::pick_from(&app, window.label(), into).await.map(Into::into)
}

/// A colour as text in every format.
#[tauri::command]
pub fn formatted(app: AppHandle, colour: Colour) -> Vec<String> {
    store(&app).data().library.formats().iter().map(|f| f.string(colour)).collect()
}

/// What the top of the drawer says about a colour.
#[derive(Serialize)]
pub struct Banner {
    grade: &'static str,
    ratio: String,
    meaning: &'static str,
}

impl Banner {
    fn new(ratio: f64) -> Self {
        Self { grade: grades::grade(ratio), ratio: grades::shown(ratio), meaning: grades::meaning(ratio) }
    }
}

/// How the board is changed: by its sliders, its square, a colour, or a value that was typed.
#[derive(Deserialize)]
#[serde(rename_all = "camelCase")]
pub enum Move {
    Square { across: f64, up: f64 },
    Colour(Colour),
    Typed { field: BoardField, text: String },
}

#[derive(Serialize)]
#[serde(rename_all = "camelCase")]
pub struct Board {
    value: Hsl,
    colour: Shown,
    /// Where the marker is.
    square: (f64, f64),
    stops: [Vec<String>; 3],
    fields: [(BoardField, String); 5],
    shades: Vec<ShownSwatch>,
    /// On black or on white, whichever reads best.
    banner: Banner,
}

#[tauri::command]
pub fn board(value: Hsl, moved: Option<Move>) -> Board {
    let value = match moved {
        None => value,
        Some(Move::Square { across, up }) => Hsl::from_square(value.hue, across, up, Some(value)),
        Some(Move::Colour(colour)) => Hsl::from_colour(colour, Some(value)),
        Some(Move::Typed { field, text }) => field.read(&text, value).unwrap_or(value),
    };
    let colour = value.colour();
    let best = grades::ratio(Colour::WHITE, colour).max(grades::ratio(Colour::BLACK, colour));
    Board {
        value,
        colour: colour.into(),
        square: value.square(),
        stops: value.stops().map(|s| s.iter().map(|c| c.hex()).collect()),
        fields: BoardField::ALL.map(|f| (f, f.string(value))),
        shades: scale::make(colour).iter().map(Into::into).collect(),
        banner: Banner::new(best),
    }
}

#[derive(Serialize)]
pub struct Seen {
    name: Vision,
    text: String,
    background: String,
    ratio: String,
}

#[derive(Serialize)]
#[serde(rename_all = "camelCase")]
pub struct Pair {
    banner: Banner,
    /// What each would have to be to reach the next grade.
    fixed_text: Option<Shown>,
    fixed_background: Option<Shown>,
    goal: &'static str,
    seen: Vec<Seen>,
}

#[tauri::command]
pub fn contrast(foreground: Colour, background: Colour) -> Pair {
    let ratio = grades::ratio(foreground, background);
    let (level, goal) = if ratio < grades::AA { (grades::AA, "AA") } else { (grades::AAA, "AAA") };
    let fix = |a, b| (ratio < grades::AAA).then(|| grades::fix(a, b, level)).flatten().map(Into::into);
    let seen = |kind: Vision| {
        let (text, back) = (kind.see(foreground), kind.see(background));
        let ratio = grades::shown(grades::ratio(text, back));
        Seen { name: kind, text: text.hex(), background: back.hex(), ratio }
    };
    Pair {
        banner: Banner::new(ratio),
        fixed_text: fix(foreground, background),
        fixed_background: fix(background, foreground),
        goal,
        seen: Vision::ALL.into_iter().filter(|v| *v != Vision::Normal).map(seen).collect(),
    }
}

fn add_palette(app: &AppHandle, palette: Palette) {
    use tauri::Emitter;
    let id = palette.id.clone();
    change(app, |d| d.library.palettes.push(palette));
    let _ = app.emit("palette", id);
}

fn from_picture(path: &Path, name: &str) -> Option<Palette> {
    let colours = picture::colours(&picture::load(path)?, 8)?;
    Some(Palette::new(name, colours.into_iter().map(Swatch::named).collect()))
}

// Files.

/// Dropped on a drawer. Palette files are read, and pictures give their main colours.
#[tauri::command]
pub async fn add_files(app: AppHandle, drawer: String, paths: Vec<PathBuf>) -> Result<(), String> {
    spawn_blocking(move || match drawer.as_str() {
        "renamer" => change(&app, |d| d.rename.add(paths)),
        "colour" => add_palettes(&app, &paths),
        _ => {}
    })
    .await
    .map_err(text)
}

fn add_palettes(app: &AppHandle, paths: &[PathBuf]) {
    let mut failed = Vec::new();
    for path in paths {
        let name = path.file_stem().unwrap_or_default().to_string_lossy();
        let read = if picture::is_picture(path) {
            from_picture(path, &name).ok_or_else(|| "The picture can’t be read.".to_string())
        } else {
            palette_file::read(path).map_err(text)
        };
        match read {
            Ok(palette) => add_palette(app, palette),
            Err(reason) => failed.push(format!("{}: {reason}", state::name(path))),
        }
    }
    if !failed.is_empty() {
        problem(app, failed.join("\n"));
    }
}

#[derive(Clone, Copy, Deserialize, PartialEq)]
#[serde(rename_all = "camelCase")]
pub enum Files {
    Palettes,
    Pictures,
    ToRename,
}

#[tauri::command]
pub async fn choose_files(app: AppHandle, window: WebviewWindow, kind: Files) -> Result<(), String> {
    let dialog = app.dialog().file().set_parent(&window);
    let dialog = match kind {
        Files::Palettes => dialog.add_filter("Palettes", &PaletteFile::ALL.map(PaletteFile::extension)),
        Files::Pictures => dialog.add_filter("Pictures", &picture::EXTENSIONS),
        Files::ToRename => dialog,
    };
    spawn_blocking(move || {
        let chosen = windows::asking(&app, || dialog.blocking_pick_files()).unwrap_or_default();
        let paths: Vec<_> = chosen.into_iter().filter_map(|f| f.into_path().ok()).collect();
        if kind == Files::ToRename {
            change(&app, |d| d.rename.add(paths));
        } else {
            add_palettes(&app, &paths);
        }
    })
    .await
    .map_err(text)
}

#[tauri::command]
pub async fn export(
    app: AppHandle, window: WebviewWindow, palette: String, kind: PaletteFile,
) -> Result<(), String> {
    let found = store(&app).data().library.palette(&palette).cloned();
    let Some(palette) = found else { return Ok(()) };
    // What Windows doesn't take in a name.
    let name = palette.name.replace(['/', '\\', ':', '*', '?', '"', '<', '>', '|'], "-");
    let dialog = app
        .dialog()
        .file()
        .set_parent(&window)
        .add_filter(kind.name(), &[kind.extension()])
        .set_file_name(format!("{name}.{}", kind.extension()));
    spawn_blocking(move || {
        let chosen = windows::asking(&app, || dialog.blocking_save_file());
        let Some(path) = chosen.and_then(|p| p.into_path().ok()) else { return };
        if let Err(e) = std::fs::write(path, kind.data(&palette)) {
            problem(&app, format!("The palette couldn’t be exported: {e}"));
        }
    })
    .await
    .map_err(text)
}

/// The palette's swatches in another order, for looking at only.
#[tauri::command]
pub fn sorted(app: AppHandle, palette: String, sort: Sort) -> Vec<ShownSwatch> {
    let store = store(&app);
    let data = store.data();
    let found = data.library.palette(&palette).map(|p| sort.apply(&p.swatches));
    found.unwrap_or_default().iter().map(Into::into).collect()
}

/// A program, for a format of its own or to never keep its copies.
#[tauri::command]
pub async fn choose_app(app: AppHandle, window: WebviewWindow) -> Option<App> {
    #[cfg(windows)]
    {
        let dialog = app.dialog().file().set_parent(&window).add_filter("Programs", &["exe"]);
        let chosen = spawn_blocking(move || dialog.blocking_pick_file()).await.ok()??;
        crate::system::app_at(&chosen.into_path().ok()?)
    }
    #[cfg(not(windows))]
    {
        let _ = (app, window);
        None
    }
}

// Clipboard.

fn find(app: &AppHandle, id: &str) -> Option<Clip> {
    store(app).data().history.clips.iter().find(|c| c.id == id).cloned()
}

#[tauri::command]
pub fn clips(app: AppHandle, query: String, kind: Option<Kind>) -> Vec<ShownClip> {
    store(&app).data().history.matching(&query, kind).into_iter().map(Into::into).collect()
}

/// Enough to read. A megabyte of text in one view would stall it.
#[tauri::command]
pub fn clip_text(app: AppHandle, clip: String) -> Option<String> {
    find(&app, &clip).map(|c| c.text.chars().take(20_000).collect())
}

#[tauri::command]
pub async fn use_clip(
    app: AppHandle, window: WebviewWindow, clip: String, plain: bool,
) -> Result<(), String> {
    let handle = app.clone();
    let done = spawn_blocking(move || clipboard::copy_clip(&handle, &clip, plain)).await.map_err(text)?;
    match done {
        Ok(()) => windows::clipboard_used(&app, window.label()),
        Err(reason) => problem(&app, format!("It couldn’t be copied: {reason}")),
    }
    Ok(())
}

/// A clip's picture for the windows: `/<id>/small` or `/<id>/large`.
pub fn clip_picture(app: &AppHandle, path: &str) -> Response<Vec<u8>> {
    let mut parts = path.trim_start_matches('/').split('/');
    let side = if parts.clone().nth(1) == Some("small") { 200 } else { 1600 };
    let picture = parts
        .next()
        .and_then(|id| find(app, id))
        .and_then(|clip| store(app).picture(&clip))
        .and_then(|path| picture::load(&path));
    let mut png = Vec::new();
    let drawn = picture.is_some_and(|picture| {
        let picture = if picture.width().max(picture.height()) > side {
            picture.thumbnail(side, side)
        } else {
            picture
        };
        picture.write_to(&mut std::io::Cursor::new(&mut png), image::ImageFormat::Png).is_ok()
    });
    let answer = Response::builder().header(header::CONTENT_TYPE, "image/png");
    let answer = if drawn { answer } else { answer.status(StatusCode::NOT_FOUND) };
    answer.body(png).unwrap_or_default()
}

// Windows.

/// What only the system knows, asked again whenever the drawer is looked at.
#[derive(Serialize)]
#[serde(rename_all = "camelCase")]
pub struct WindowsNow {
    /// The app whose window would move.
    app: Option<String>,
    snap_is_on: bool,
}

#[tauri::command]
pub async fn windows_now() -> WindowsNow {
    WindowsNow { app: layouts::app_in_use(), snap_is_on: layouts::snap_is_on() }
}

// The app.

#[tauri::command]
pub fn set_shortcut(app: AppHandle, action: Action, keys: Option<String>) -> Result<(), String> {
    shortcuts::set(&app, action, keys)
}

#[tauri::command]
pub fn starts_at_login(app: AppHandle) -> bool {
    app.autolaunch().is_enabled().unwrap_or(false)
}

#[tauri::command]
pub fn fit(app: AppHandle, height: f64, is_first: bool) {
    windows::fit(&app, height, is_first);
}
