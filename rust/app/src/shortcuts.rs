//! The keys that work in every app.

use serde::{Deserialize, Serialize};
use taboret_kit::shortcuts::ShortcutBook;
use tauri::AppHandle;
use tauri_plugin_global_shortcut::{GlobalShortcutExt, Shortcut, ShortcutState};

use crate::state::{change, store};
use crate::{picking, windows};

#[derive(Clone, Copy, Debug, PartialEq, Serialize, Deserialize)]
#[serde(rename_all = "camelCase")]
pub enum Action {
    Pick,
    PickSeveral,
    Board,
    Contrast,
    History,
    Cabinet,
    Renamer,
}

impl Action {
    pub const ALL: [Self; 7] = [
        Self::Pick,
        Self::PickSeveral,
        Self::Board,
        Self::Contrast,
        Self::History,
        Self::Cabinet,
        Self::Renamer,
    ];

    /// The name it is saved under, and what it has before anyone chooses.
    fn standard(self) -> (&'static str, Option<&'static str>) {
        match self {
            Self::Pick => ("pick", Some("Ctrl+Alt+Shift+P")),
            Self::PickSeveral => ("pickSeveral", Some("Ctrl+Alt+Shift+O")),
            Self::History => ("history", Some("Ctrl+Alt+Shift+V")),
            Self::Board => ("board", None),
            Self::Contrast => ("contrast", None),
            Self::Cabinet => ("cabinet", None),
            Self::Renamer => ("renamer", None),
        }
    }

    pub fn title(self) -> &'static str {
        match self {
            Self::Pick => "Pick a colour",
            Self::PickSeveral => "Pick until Esc",
            Self::Board => "Colour board",
            Self::Contrast => "Contrast",
            Self::History => "Clipboard history",
            Self::Cabinet => "Open Taboret",
            Self::Renamer => "Renamer",
        }
    }

    pub fn keys(self, book: &ShortcutBook) -> Option<String> {
        let (name, standard) = self.standard();
        book.get(name, standard)
    }

    fn perform(self, app: &AppHandle) {
        match self {
            Self::Pick => picking::start(app, false),
            Self::PickSeveral => picking::start(app, true),
            Self::Board => windows::show_at(app, "board"),
            Self::Contrast => windows::show_at(app, "contrast"),
            Self::History => windows::summon_clipboard(app),
            Self::Cabinet => windows::show(app),
            Self::Renamer => windows::show_at(app, "renamer"),
        }
    }
}

/// Takes the keys from the system again. While one is being chosen ours are let go, or they
/// would act instead of being typed.
pub fn update(app: &AppHandle, is_choosing: bool) {
    let keys = app.global_shortcut();
    let _ = keys.unregister_all();
    if is_choosing {
        return;
    }
    let book = store(app).data().settings.shortcuts.clone();
    let refuses = |action: &Action| {
        let Some(wanted) = action.keys(&book) else { return false };
        let action = *action;
        keys.on_shortcut(wanted.as_str(), move |app, _, event| {
            if event.state == ShortcutState::Pressed {
                action.perform(app);
            }
        })
        .is_err()
    };
    let refused = Action::ALL.into_iter().filter(refuses).collect();
    change(app, |data| data.refused = refused);
}

/// Gives an action new keys, or none. The answer says why they can't be used.
pub fn set(app: &AppHandle, action: Action, keys: Option<String>) -> Result<(), String> {
    let book = store(app).data().settings.shortcuts.clone();
    if let Some(wanted) = &keys {
        let read = |keys: &str| keys.parse::<Shortcut>().ok();
        let new = read(wanted).ok_or("These keys can’t be a shortcut. Try others.")?;
        let has = |a: &Action| *a != action && a.keys(&book).is_some_and(|k| read(&k) == Some(new));
        if let Some(user) = Action::ALL.into_iter().find(has) {
            return Err(format!("“{}” already has these keys.", user.title()));
        }
    }
    change(app, |data| data.settings.shortcuts.set(action.standard().0, keys));
    update(app, false);
    Ok(())
}
