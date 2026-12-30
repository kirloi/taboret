//! The keys that work in every app.

use serde::{Deserialize, Serialize};
use taboret_kit::shortcuts::ShortcutBook;
use tauri::AppHandle;
use tauri_plugin_global_shortcut::{GlobalShortcutExt, Shortcut, ShortcutState};

use crate::state::{Settings, change, store};
use crate::{layouts, picking, windows};

/// Written as its name, which is also the one its keys are saved under.
#[derive(Clone, Debug, PartialEq, Serialize, Deserialize)]
#[serde(into = "String", try_from = "String")]
pub enum Action {
    Pick,
    PickSeveral,
    Board,
    Contrast,
    History,
    Cabinet,
    Renamer,
    NextScreen,
    PutBack,
    /// Puts the window in use in this layout.
    Zone(String),
}

const ZONE: &str = "zone ";

impl From<Action> for String {
    fn from(action: Action) -> Self {
        let name = match action {
            Action::Pick => "pick",
            Action::PickSeveral => "pickSeveral",
            Action::Board => "board",
            Action::Contrast => "contrast",
            Action::History => "history",
            Action::Cabinet => "cabinet",
            Action::Renamer => "renamer",
            Action::NextScreen => "nextScreen",
            Action::PutBack => "putBack",
            Action::Zone(id) => return format!("{ZONE}{id}"),
        };
        name.into()
    }
}

impl TryFrom<String> for Action {
    type Error = String;

    fn try_from(name: String) -> Result<Self, String> {
        if let Some(id) = name.strip_prefix(ZONE) {
            return Ok(Self::Zone(id.into()));
        }
        let known = Self::OF_THE_APP.into_iter().chain(Self::OF_WINDOWS);
        known.into_iter().find(|a| String::from(a.clone()) == name).ok_or(name)
    }
}

impl Action {
    const OF_THE_APP: [Self; 7] = [
        Self::Pick,
        Self::PickSeveral,
        Self::Board,
        Self::Contrast,
        Self::History,
        Self::Cabinet,
        Self::Renamer,
    ];
    const OF_WINDOWS: [Self; 2] = [Self::NextScreen, Self::PutBack];

    pub fn all(settings: &Settings) -> Vec<Self> {
        let mut all = Vec::from(Self::OF_THE_APP);
        if cfg!(windows) {
            all.extend(settings.windows.plan.zones.iter().map(|z| Self::Zone(z.id.clone())));
            all.extend(Self::OF_WINDOWS);
        }
        all
    }

    fn moves_windows(&self) -> bool {
        matches!(self, Self::Zone(_) | Self::NextScreen | Self::PutBack)
    }

    /// What it has before anyone chooses. Never Ctrl+Alt and a letter alone: on many keyboards
    /// that is AltGr, which types.
    fn standard(&self) -> Option<&'static str> {
        match self {
            Self::Pick => Some("Ctrl+Alt+Shift+P"),
            Self::PickSeveral => Some("Ctrl+Alt+Shift+O"),
            Self::History => Some("Ctrl+Alt+Shift+V"),
            Self::NextScreen => Some("Ctrl+Alt+Shift+N"),
            Self::PutBack => Some("Ctrl+Alt+Shift+Z"),
            Self::Zone(id) => match id.as_str() {
                "left-half" => Some("Ctrl+Alt+Shift+Left"),
                "right-half" => Some("Ctrl+Alt+Shift+Right"),
                "maximise" => Some("Ctrl+Alt+Shift+Up"),
                "centre" => Some("Ctrl+Alt+Shift+Down"),
                _ => None,
            },
            Self::Board | Self::Contrast | Self::Cabinet | Self::Renamer => None,
        }
    }

    pub fn title(&self, settings: &Settings) -> String {
        let title = match self {
            Self::Pick => "Pick a colour",
            Self::PickSeveral => "Pick until Esc",
            Self::Board => "Colour board",
            Self::Contrast => "Contrast",
            Self::History => "Clipboard history",
            Self::Cabinet => "Open Taboret",
            Self::Renamer => "Renamer",
            Self::NextScreen => "Next screen",
            Self::PutBack => "Put it back",
            Self::Zone(id) => match settings.windows.plan.zone(id) {
                Some(zone) if !zone.name.trim().is_empty() => &zone.name,
                _ => "Untitled",
            },
        };
        title.into()
    }

    pub fn keys(&self, book: &ShortcutBook) -> Option<String> {
        book.get(&String::from(self.clone()), self.standard())
    }

    fn perform(&self, app: &AppHandle) {
        match self {
            Self::Pick => picking::start(app, false),
            Self::PickSeveral => picking::start(app, true),
            Self::Board => windows::show_at(app, "board"),
            Self::Contrast => windows::show_at(app, "contrast"),
            Self::History => windows::summon_clipboard(app),
            Self::Cabinet => windows::show(app),
            Self::Renamer => windows::show_at(app, "renamer"),
            Self::Zone(_) | Self::NextScreen | Self::PutBack => {
                let (app, action) = (app.clone(), self.clone());
                // Another app's window can take its time to answer, and this is the main thread.
                std::thread::spawn(move || layouts::perform(&app, &action));
            }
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
    let settings = store(app).data().settings.clone();
    let refuses = |action: &Action| {
        let Some(wanted) = action.keys(&settings.shortcuts) else { return false };
        let action = action.clone();
        keys.on_shortcut(wanted.as_str(), move |app, _, event| {
            if event.state == ShortcutState::Pressed {
                action.perform(app);
            }
        })
        .is_err()
    };
    let is_on = |action: &Action| settings.windows.on || !action.moves_windows();
    let refused = Action::all(&settings).into_iter().filter(is_on).filter(refuses).collect();
    change(app, |data| data.refused = refused);
}

/// Gives an action new keys, or none. The answer says why they can't be used.
pub fn set(app: &AppHandle, action: Action, keys: Option<String>) -> Result<(), String> {
    let settings = store(app).data().settings.clone();
    if let Some(wanted) = &keys {
        let read = |keys: &str| keys.parse::<Shortcut>().ok();
        let new = read(wanted).ok_or("These keys can’t be a shortcut. Try others.")?;
        let has =
            |a: &Action| *a != action && a.keys(&settings.shortcuts).is_some_and(|k| read(&k) == Some(new));
        if let Some(user) = Action::all(&settings).into_iter().find(has) {
            return Err(format!("“{}” already has these keys.", user.title(&settings)));
        }
    }
    change(app, |data| data.settings.shortcuts.set(&String::from(action), keys));
    update(app, false);
    Ok(())
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn every_action_is_read_back_from_its_name_and_no_two_start_with_the_same_keys() {
        let mut settings = Settings::default();
        while let Some(zone) = settings.windows.plan.others().first() {
            settings.windows.plan.add(Some(&zone.id));
        }
        let all = Action::all(&settings);
        for action in &all {
            assert_eq!(Action::try_from(String::from(action.clone())).as_ref(), Ok(action));
        }
        assert!(Action::try_from("format C".to_string()).is_err());
        let keys: Vec<_> = all.iter().filter_map(|a| a.keys(&settings.shortcuts)).collect();
        assert!(keys.iter().all(|k| k.parse::<Shortcut>().is_ok()));
        assert!((1..keys.len()).all(|i| !keys[i..].contains(&keys[i - 1])));
    }
}
