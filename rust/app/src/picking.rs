//! From the loupe to the palette and the clipboard.

use std::sync::atomic::{AtomicBool, Ordering};

use serde::Deserialize;
use taboret_kit::library::Swatch;
use taboret_kit::{Colour, ColourFormat};
use tauri::async_runtime::spawn_blocking;
use tauri::{AppHandle, Emitter};

use crate::state::{Shown, change, problem, store};
use crate::{clipboard, loupe, windows};

/// Where a picked colour goes, besides the history and the clipboard.
#[derive(Clone, Deserialize)]
#[serde(rename_all = "camelCase")]
pub enum Into {
    /// The palette that picks are sent to, if there is one.
    Hand,
    Palette(String),
    /// Nowhere else: the window that asked uses it.
    Window,
}

static IS_PICKING: AtomicBool = AtomicBool::new(false);

/// None when it was given up, or when the loupe is open already.
pub async fn pick(app: &AppHandle, into: Into) -> Option<Colour> {
    if IS_PICKING.swap(true, Ordering::SeqCst) {
        return None;
    }
    let picked = spawn_blocking(loupe::pick).await.map_err(|e| e.to_string());
    IS_PICKING.store(false, Ordering::SeqCst);
    let colour = match picked.and_then(|p| p) {
        Ok(colour) => colour?,
        Err(reason) => {
            problem(app, reason);
            return None;
        }
    };
    change(app, |data| {
        data.library.remember(colour);
        let palette = match into {
            Into::Hand => data.library.active_palette.clone(),
            Into::Palette(id) => Some(id),
            Into::Window => None,
        };
        if let Some(id) = palette {
            data.library.change(&id, |p| p.swatches.push(Swatch::named(colour)));
        }
    });
    copy(app, colour, None);
    Some(colour)
}

/// From a shortcut or the tray, with no window waiting for the answer.
pub fn start(app: &AppHandle, several: bool) {
    let app = app.clone();
    tauri::async_runtime::spawn(async move {
        while let Some(colour) = pick(&app, Into::Hand).await {
            let _ = app.emit("picked", Shown::from(colour));
            if !several {
                break;
            }
        }
    });
}

/// From a window, which steps aside while the loupe is open if it is the panel.
pub async fn pick_from(app: &AppHandle, window: &str, into: Into) -> Option<Colour> {
    let is_panel = window == windows::PANEL;
    if is_panel {
        windows::hide_panel(app);
    }
    let picked = pick(app, into).await;
    if is_panel {
        windows::show_panel(app, None);
    }
    picked
}

/// In the format given, or in the one for the app in front.
pub fn copy(app: &AppHandle, colour: Colour, format: Option<&ColourFormat>) {
    let text = {
        let store = store(app);
        let data = store.data();
        let own = data.library.format_for(data.other.as_ref().map(|a| a.id.as_str()));
        format.unwrap_or(&own).string(colour)
    };
    clipboard::copy_text(app, &text);
}
