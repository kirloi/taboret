//! Says when there is a new version. It never downloads anything: that is done in the browser.

use std::time::Duration;

use taboret_kit::{now, update_check};
use tauri::AppHandle;

use crate::state::{change, store};

/// Taboret stays open for days, so once an hour it sees whether a day has gone by.
pub fn watch(app: &AppHandle) {
    let app = app.clone();
    std::thread::spawn(move || {
        loop {
            let (is_on, last) = {
                let store = store(&app);
                let data = store.data();
                (data.settings.updates, data.settings.last_check)
            };
            // A date in the future means the clock was changed.
            if is_on && !(0.0..86_400.0).contains(&(now() - last)) {
                check(&app);
            }
            std::thread::sleep(Duration::from_secs(3600));
        }
    });
}

/// Waits for GitHub, so never on the thread that draws.
pub fn check(app: &AppHandle) {
    let is_checking = change(app, |data| std::mem::replace(&mut data.update.is_checking, true));
    if is_checking {
        return;
    }
    let current = env!("CARGO_PKG_VERSION");
    let latest = update_check::latest();
    change(app, |data| {
        data.update.is_checking = false;
        let Some(latest) = latest else {
            data.update.answer = Some("GitHub didn’t answer. Check your connection and try again.".into());
            return;
        };
        data.settings.last_check = now();
        let is_newer = update_check::is_newer(&latest, current);
        data.update.answer = (!is_newer).then(|| format!("Taboret {current} is the latest version."));
        data.update.available = is_newer.then_some(latest);
    });
}
