//! The panel over the tray icon, the window with the same drawers side by side, and the settings.

use std::sync::Mutex;
use std::sync::atomic::{AtomicBool, Ordering};
use std::time::{Duration, Instant};

use tauri::menu::{Menu, MenuItem, PredefinedMenuItem};
use tauri::tray::{MouseButton, MouseButtonState, TrayIconBuilder, TrayIconEvent};
use tauri::webview::PageLoadEvent;
use tauri::{
    AppHandle, Emitter, Listener, LogicalSize, Manager, PhysicalPosition, Rect, Theme, WebviewUrl,
    WebviewWindow, WebviewWindowBuilder, WindowEvent,
};

use crate::picking;
use crate::state::store;

pub const PANEL: &str = "panel";
pub const MAIN: &str = "main";
pub const SETTINGS: &str = "settings";
const PANEL_WIDTH: f64 = 420.0;
/// The width of the Windows drawer, closed. There is none on Linux.
const MORE: f64 = if cfg!(windows) { 72.0 } else { 0.0 };

#[derive(Default)]
pub struct Places {
    /// Where the tray icon is, so that the panel stays by it as it grows.
    tray: Mutex<Option<Rect>>,
    hidden: Mutex<Option<Instant>>,
    /// The clipboard was called by its shortcut: after choosing, the window steps aside.
    is_summoned: AtomicBool,
    /// While a dialog is open the panel stays, or it would take the dialog with it.
    is_asking: AtomicBool,
}

fn places(app: &AppHandle) -> tauri::State<'_, Places> {
    app.state::<Places>()
}

fn theme(app: &AppHandle) -> Option<Theme> {
    match store(app).data().settings.theme.as_str() {
        "light" => Some(Theme::Light),
        "dark" => Some(Theme::Dark),
        _ => None,
    }
}

/// Finds a window or makes it. A new one is shown by its page, once there is something in it.
fn window(app: &AppHandle, label: &str) -> Option<(WebviewWindow, bool)> {
    if let Some(window) = app.get_webview_window(label) {
        return Some((window, false));
    }
    let builder = WebviewWindowBuilder::new(app, label, WebviewUrl::App("index.html".into()))
        .visible(false)
        .theme(theme(app))
        .on_page_load(|window, load| {
            if load.event() == PageLoadEvent::Finished && window.label() != PANEL {
                let _ = window.show();
                let _ = window.set_focus();
            }
        });
    let builder = match label {
        PANEL => builder
            .title("Taboret")
            .inner_size(PANEL_WIDTH, 300.0)
            .decorations(false)
            .resizable(false)
            .skip_taskbar(true)
            .always_on_top(true),
        SETTINGS => builder.title("Taboret settings").inner_size(660.0, 640.0).min_inner_size(620.0, 420.0),
        _ => builder
            .title("Taboret")
            .inner_size(620.0 + MORE, 610.0)
            .min_inner_size(588.0 + MORE, 594.0)
            .always_on_top(store(app).data().settings.on_top),
    };
    #[cfg(debug_assertions)]
    let builder = match std::env::var_os("TABORET_DATA") {
        Some(folder) => builder.data_directory(std::path::Path::new(&folder).join("webview")),
        None => builder,
    };
    match builder.build() {
        Ok(window) => Some((window, true)),
        Err(e) => {
            eprintln!("Taboret couldn't open its window: {e}");
            None
        }
    }
}

fn bring(app: &AppHandle, label: &'static str) {
    let app = app.clone();
    // Never from a command's own thread: on Windows a window made there waits for itself.
    std::thread::spawn(move || {
        if let Some((window, false)) = window(&app, label) {
            let _ = window.unminimize();
            let _ = window.show();
            let _ = window.set_focus();
        }
    });
}

pub fn show(app: &AppHandle) {
    places(app).is_summoned.store(false, Ordering::SeqCst);
    hide_panel(app);
    bring(app, MAIN);
}

/// At a page, or where they were.
pub fn show_settings(app: &AppHandle, page: Option<String>) {
    hide_panel(app);
    if let Some(page) = page {
        if app.get_webview_window(SETTINGS).is_none() {
            let handle = app.clone();
            app.once("ready", move |_| {
                let _ = handle.emit_to(SETTINGS, "page", page);
            });
        } else {
            let _ = app.emit_to(SETTINGS, "page", page);
        }
    }
    bring(app, SETTINGS);
}

/// Opens the window at a drawer or a tool.
pub fn show_at(app: &AppHandle, place: &'static str) {
    if app.get_webview_window(MAIN).is_none() {
        let handle = app.clone();
        app.once("ready", move |_| {
            let _ = handle.emit_to(MAIN, "show", place);
        });
    } else {
        let _ = app.emit_to(MAIN, "show", place);
    }
    show(app);
}

pub fn summon_clipboard(app: &AppHandle) {
    show_at(app, "clipboard");
    places(app).is_summoned.store(true, Ordering::SeqCst);
}

/// Hands the focus back, so that pasting goes to the app you were in.
pub fn clipboard_used(app: &AppHandle, label: &str) {
    let was_summoned = places(app).is_summoned.swap(false, Ordering::SeqCst);
    if label == PANEL {
        hide_panel(app);
    } else if was_summoned && let Some(window) = app.get_webview_window(MAIN) {
        let _ = window.hide();
    }
}

pub fn hide_panel(app: &AppHandle) {
    if let Some(panel) = app.get_webview_window(PANEL) {
        let _ = panel.hide();
    }
}

/// Over the tray icon: the one given, or where it was last.
pub fn show_panel(app: &AppHandle, tray: Option<Rect>) {
    if tray.is_some()
        && let Ok(mut known) = places(app).tray.lock()
    {
        *known = tray;
    }
    let app = app.clone();
    std::thread::spawn(move || {
        // A new one waits for its page to say how tall it is.
        if let Some((panel, false)) = window(&app, PANEL) {
            place(&app, &panel);
            let _ = panel.show();
            let _ = panel.set_focus();
        }
    });
}

/// The panel's page says how tall it is, at first and whenever that changes.
pub fn fit(app: &AppHandle, height: f64, is_first: bool) {
    let Some(panel) = app.get_webview_window(PANEL) else { return };
    let _ = panel.set_size(LogicalSize::new(PANEL_WIDTH, height.clamp(100.0, 2000.0)));
    place(app, &panel);
    if is_first {
        let _ = panel.show();
        let _ = panel.set_focus();
    }
}

fn place(app: &AppHandle, panel: &WebviewWindow) {
    let tray = places(app).tray.lock().ok().and_then(|t| *t);
    let icon = tray.map(|t| (t.position.to_physical::<f64>(1.0), t.size.to_physical::<f64>(1.0)));
    let middle = icon.map(|(at, size)| (at.x + size.width / 2.0, at.y + size.height / 2.0));
    let screen = match middle {
        Some((x, y)) => panel.monitor_from_point(x, y),
        None => panel.primary_monitor(),
    };
    let (Ok(Some(screen)), Ok(size)) = (screen, panel.outer_size()) else { return };
    let area = screen.work_area();
    let gap = (8.0 * screen.scale_factor()) as i32;
    let (left, top) = (area.position.x + gap, area.position.y + gap);
    let right = area.position.x + area.size.width as i32 - size.width as i32 - gap;
    let bottom = area.position.y + area.size.height as i32 - size.height as i32 - gap;
    let (x, y) = middle.map_or((right, bottom), |(x, y)| {
        let is_low = y > f64::from(area.position.y) + f64::from(area.size.height) / 2.0;
        (x as i32 - size.width as i32 / 2, if is_low { bottom } else { top })
    });
    let _ = panel.set_position(PhysicalPosition::new(x.min(right).max(left), y.min(bottom).max(top)));
}

/// Runs a dialog with the panel left open behind it.
pub fn asking<T>(app: &AppHandle, ask: impl FnOnce() -> T) -> T {
    let places = places(app);
    places.is_asking.store(true, Ordering::SeqCst);
    let answer = ask();
    places.is_asking.store(false, Ordering::SeqCst);
    answer
}

pub fn apply_theme(app: &AppHandle) {
    let theme = theme(app);
    for window in app.webview_windows().values() {
        let _ = window.set_theme(theme);
    }
}

pub fn on_event(window: &tauri::Window, event: &WindowEvent) {
    let app = window.app_handle();
    let places = places(app);
    match event {
        // Taboret stays in the tray until it is told to quit.
        WindowEvent::CloseRequested { api, .. } => {
            api.prevent_close();
            let _ = window.hide();
        }
        WindowEvent::Focused(false) => {
            places.is_summoned.store(false, Ordering::SeqCst);
            if window.label() == PANEL && !places.is_asking.load(Ordering::SeqCst) {
                let _ = window.hide();
                if let Ok(mut hidden) = places.hidden.lock() {
                    *hidden = Some(Instant::now());
                }
            }
        }
        _ => {}
    }
}

pub fn make_tray(app: &AppHandle) -> tauri::Result<()> {
    let item = |id: &str, title: &str| MenuItem::with_id(app, id, title, true, None::<&str>);
    let menu = Menu::with_items(
        app,
        &[
            &item("open", "Open Taboret")?,
            &item("pick", "Pick a Colour")?,
            &item("clipboard", "Clipboard History")?,
            &PredefinedMenuItem::separator(app)?,
            &item("settings", "Settings…")?,
            &item("quit", "Quit Taboret")?,
        ],
    )?;
    let icon = tauri::image::Image::from_bytes(include_bytes!("../icons/32x32.png"))?;
    TrayIconBuilder::with_id("taboret")
        .icon(icon)
        .tooltip("Taboret")
        .menu(&menu)
        .show_menu_on_left_click(false)
        .on_menu_event(|app, event| match event.id().as_ref() {
            "open" => show(app),
            "pick" => picking::start(app, false),
            "clipboard" => show_at(app, "clipboard"),
            "settings" => show_settings(app, None),
            _ => app.exit(0),
        })
        .on_tray_icon_event(|tray, event| {
            let TrayIconEvent::Click {
                rect,
                button: MouseButton::Left,
                button_state: MouseButtonState::Up,
                ..
            } = event
            else {
                return;
            };
            let app = tray.app_handle();
            // The click that closed it, by taking its focus, isn't one to open it again.
            let hidden = places(app).hidden.lock().ok().and_then(|h| *h);
            if hidden.is_none_or(|h| h.elapsed() > Duration::from_millis(400)) {
                show_panel(app, Some(rect));
            }
        })
        .build(app)?;
    Ok(())
}
