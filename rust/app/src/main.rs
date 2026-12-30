//! Taboret for Windows and Linux: an icon in the tray, and the drawers it opens.

#![cfg_attr(not(debug_assertions), windows_subsystem = "windows")]

mod clipboard;
mod commands;
mod layouts;
mod loupe;
mod picking;
mod shortcuts;
mod state;
mod system;
mod updates;
mod windows;

use tauri::{Manager, RunEvent};
use tauri_plugin_autostart::MacosLauncher;

/// Given when the system starts it at login: only the tray icon, without a window.
const QUIET: &str = "--quiet";

fn main() {
    // Under Wayland an app sees the clipboard and its own shortcuts only while it is in front.
    // Through XWayland it sees them as on any other desktop.
    #[cfg(target_os = "linux")]
    if std::env::var_os("GDK_BACKEND").is_none() && std::env::var_os("DISPLAY").is_some() {
        // SAFETY: nothing else is running yet.
        unsafe { std::env::set_var("GDK_BACKEND", "x11") };
    }
    tauri::Builder::default()
        // First, as it asks for: a second Taboret opens the first one's window and ends.
        .plugin(tauri_plugin_single_instance::init(|app, _, _| windows::show(app)))
        .plugin(tauri_plugin_autostart::init(MacosLauncher::LaunchAgent, Some(vec![QUIET])))
        .plugin(tauri_plugin_dialog::init())
        .plugin(tauri_plugin_global_shortcut::Builder::new().build())
        .plugin(tauri_plugin_opener::init())
        .manage(windows::Places::default())
        .manage(clipboard::Open::default())
        .register_asynchronous_uri_scheme_protocol("clip", |context, request, responder| {
            let app = context.app_handle().clone();
            let path = request.uri().path().to_string();
            tauri::async_runtime::spawn_blocking(move || {
                responder.respond(commands::clip_picture(&app, &path));
            });
        })
        .setup(|app| {
            let app = app.handle();
            app.manage(state::Store::open(folder(app)?));
            windows::make_tray(app)?;
            shortcuts::update(app, false);
            layouts::update(app);
            clipboard::start(app);
            updates::watch(app);
            if !std::env::args().any(|a| a == QUIET) {
                windows::show(app);
            }
            Ok(())
        })
        .on_window_event(windows::on_event)
        .invoke_handler(tauri::generate_handler![
            commands::snapshot,
            commands::act,
            commands::pick,
            commands::board,
            commands::contrast,
            commands::formatted,
            commands::clips,
            commands::clip_text,
            commands::use_clip,
            commands::add_files,
            commands::choose_files,
            commands::export,
            commands::sorted,
            commands::choose_app,
            commands::set_shortcut,
            commands::starts_at_login,
            commands::fit,
            commands::windows_now,
        ])
        .build(tauri::generate_context!())
        .expect("Taboret couldn't start")
        .run(|app, event| {
            if matches!(event, RunEvent::Exit) {
                layouts::stop();
                updates::finish(app);
            }
            // Without a window it is still in the tray. A code means someone chose to quit.
            if let RunEvent::ExitRequested { code: None, api, .. } = event {
                api.prevent_exit();
            }
        });
}

fn folder(app: &tauri::AppHandle) -> tauri::Result<std::path::PathBuf> {
    // Trying it out must never touch someone's own palettes.
    #[cfg(debug_assertions)]
    if let Some(folder) = std::env::var_os("TABORET_DATA") {
        return Ok(folder.into());
    }
    app.path().app_data_dir()
}
