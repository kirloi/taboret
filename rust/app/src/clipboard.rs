//! Writes to the clipboard and, only while the history is on, keeps what is copied.

use std::path::PathBuf;
use std::sync::Mutex;

use arboard::{Clipboard, ImageData};
use image::{DynamicImage, RgbaImage};
use taboret_kit::clip::{Clip, Kind};
use taboret_kit::{now, picture, saved_file};
use tauri::{AppHandle, Manager};

use crate::state::{change_clips, problem, store};

/// Kept open: on Linux what was copied goes away with it.
#[derive(Default)]
pub struct Open(Mutex<Option<Clipboard>>);

fn using<T>(
    app: &AppHandle, act: impl FnOnce(&mut Clipboard) -> Result<T, arboard::Error>,
) -> Result<T, String> {
    let open = app.state::<Open>();
    let mut open = open.0.lock().unwrap_or_else(|broken| broken.into_inner());
    if open.is_none() {
        *open = Some(Clipboard::new().map_err(|e| e.to_string())?);
    }
    let Some(clipboard) = open.as_mut() else { return Err("no clipboard".into()) };
    act(clipboard).map_err(|e| e.to_string())
}

pub fn copy_text(app: &AppHandle, text: &str) {
    if let Err(e) = using(app, |c| c.set_text(text)) {
        problem(app, format!("It couldn’t be copied: {e}"));
    }
}

/// Puts a clip back. `plain` leaves its formatting behind.
pub fn copy_clip(app: &AppHandle, id: &str, plain: bool) -> Result<(), String> {
    let store = store(app);
    let clip = store.data().history.clips.iter().find(|c| c.id == id).cloned();
    let clip = clip.ok_or("It is no longer in the history.")?;
    match clip.kind {
        Kind::Image if !plain => {
            let image =
                store.picture(&clip).and_then(|p| picture::load(&p)).ok_or("The image can’t be read.")?;
            let image = image.into_rgba8();
            let (width, height) = (image.width() as usize, image.height() as usize);
            let bytes = image.into_raw();
            using(app, |c| c.set_image(ImageData { width, height, bytes: bytes.as_slice().into() }))?;
        }
        Kind::Files if !plain => {
            let files: Vec<PathBuf> = clip.text.lines().map(Into::into).collect();
            using(app, |c| c.set().file_list(&files))?;
        }
        _ => match clip.html.as_deref().filter(|_| !plain) {
            Some(html) => using(app, |c| c.set_html(html, Some(clip.text.as_str())))?,
            None => using(app, |c| c.set_text(clip.text.as_str()))?,
        },
    }
    // Our own write is not a new copy; the clip just moves up.
    watching::seen();
    change_clips(app, |history| history.add(Clip { date: now(), ..clip }));
    Ok(())
}

fn keep(app: &AppHandle, clip: Clip, png: Option<Vec<u8>>) {
    let store = store(app);
    if let (Some(png), Some(path)) = (png, store.picture(&clip)) {
        let written = saved_file::private_folder(&store.clips_folder())
            .and_then(|()| saved_file::write_private(&path, &png));
        if let Err(e) = written {
            return problem(app, format!("An image couldn’t be kept: {e}"));
        }
    }
    change_clips(app, |history| history.add(clip));
}

/// What is on the clipboard now. Files before text, which is only their names, and text before
/// an image, which spreadsheets add to it.
#[cfg(windows)]
fn read(clipboard: &mut Clipboard, from: Option<String>) -> Option<(Clip, Option<Vec<u8>>)> {
    if let Ok(files) = clipboard.get().file_list() {
        return Clip::from_files(&files, from).map(|c| (c, None));
    }
    if let Ok(text) = clipboard.get_text() {
        let html = clipboard.get().html().ok();
        return Clip::from_text(text, html, from).map(|c| (c, None));
    }
    let image = clipboard.get_image().ok()?;
    let image = RgbaImage::from_raw(image.width as u32, image.height as u32, image.bytes.into_owned())?;
    Clip::from_image(&DynamicImage::ImageRgba8(image), from).map(|(c, png)| (c, Some(png)))
}

pub use watching::start;

#[cfg(windows)]
mod watching {
    use std::sync::atomic::{AtomicU32, Ordering};

    use super::*;
    use crate::system;

    static SEEN: AtomicU32 = AtomicU32::new(0);

    pub fn seen() {
        SEEN.store(system::clipboard_changes(), Ordering::SeqCst);
    }

    /// Twice a second: which app is in front, and whether something was copied. What was copied
    /// is read only when the history is on.
    pub fn start(app: &AppHandle) {
        let app = app.clone();
        seen();
        std::thread::spawn(move || {
            loop {
                std::thread::sleep(std::time::Duration::from_millis(500));
                look(&app);
            }
        });
    }

    fn look(app: &AppHandle) {
        let front = system::front_app();
        let store = store(app);
        let (is_on, is_excluded) = {
            let mut data = store.data();
            if front.is_some() {
                data.other = front.clone();
            }
            let has = |a: &system::App| data.settings.excluded.iter().any(|e| e.id == a.id);
            (data.settings.clipboard, front.as_ref().is_some_and(has))
        };
        let changes = system::clipboard_changes();
        // What was copied while it was off was copied before the history was wanted.
        if SEEN.swap(changes, Ordering::SeqCst) == changes || !is_on || is_excluded {
            return;
        }
        if system::clipboard_is_secret() {
            return;
        }
        let from = front.map(|a| a.name);
        let Ok(Some((clip, png))) = using(app, |c| Ok(read(c, from))) else { return };
        // Something else was copied meanwhile, and it may be a secret: it has its own turn.
        if system::clipboard_changes() == changes {
            keep(app, clip, png);
        }
    }
}

/// GTK says when the clipboard changes, so nothing is asked in between.
#[cfg(target_os = "linux")]
mod watching {
    use gtk::prelude::*;

    use super::*;

    /// A clip that is copied again only moves up, so its own turn does no harm.
    pub fn seen() {}

    pub fn start(app: &AppHandle) {
        let app = app.clone();
        let clipboard = gtk::Clipboard::get(&gtk::gdk::SELECTION_CLIPBOARD);
        clipboard.connect_local("owner-change", false, move |values| {
            let clipboard = values.first()?.get::<gtk::Clipboard>().ok()?;
            if store(&app).data().settings.clipboard
                && let Some((clip, png)) = read(&clipboard)
            {
                let app = app.clone();
                // Saving waits for the disk, and this is the thread that draws.
                std::thread::spawn(move || keep(&app, clip, png));
            }
            None
        });
    }

    fn read(clipboard: &gtk::Clipboard) -> Option<(Clip, Option<Vec<u8>>)> {
        let kinds: Vec<String> = clipboard.wait_for_targets()?.iter().map(|k| k.name().to_string()).collect();
        // How password managers on Linux say that it isn't to be remembered.
        if kinds.iter().any(|k| k == "x-kde-passwordManagerHint") {
            return None;
        }
        if kinds.iter().any(|k| k == "text/uri-list") {
            let files: Vec<PathBuf> = clipboard
                .wait_for_uris()
                .iter()
                .filter_map(|u| gtk::glib::filename_from_uri(u).ok().map(|(path, _)| path))
                .collect();
            if !files.is_empty() {
                return Clip::from_files(&files, None).map(|c| (c, None));
            }
        }
        if let Some(text) = clipboard.wait_for_text() {
            let html = kinds.iter().find(|k| *k == "text/html").and_then(|k| {
                let data = clipboard.wait_for_contents(&gtk::gdk::Atom::intern(k))?.data();
                String::from_utf8(data).ok()
            });
            return Clip::from_text(text.into(), html, None).map(|c| (c, None));
        }
        let png = clipboard.wait_for_image()?.save_to_bufferv("png", &[]).ok()?;
        let image: DynamicImage = RgbaImage::from(picture::decode(&png)?.into_rgba8()).into();
        Clip::from_image(&image, None).map(|(c, png)| (c, Some(png)))
    }
}

#[cfg(all(test, windows))]
mod tests {
    use std::ptr::null;

    use windows_sys::Win32::System::DataExchange::*;
    use windows_sys::Win32::System::Memory::*;
    use windows_sys::Win32::System::StationsAndDesktops::*;

    use super::*;
    use crate::system;

    /// Every window station has a clipboard of its own, so the tests never touch the real one.
    fn own_clipboard() -> Clipboard {
        // SAFETY: a new station without a name, which goes away with the tests.
        unsafe {
            let station = CreateWindowStationW(null(), 0, 0x037F, null());
            assert!(!station.is_null() && SetProcessWindowStation(station) != 0);
        }
        Clipboard::new().unwrap()
    }

    fn mark(name: &str, value: u32) {
        // SAFETY: the memory is given to the clipboard, which frees it.
        unsafe {
            assert!(OpenClipboard(std::ptr::null_mut()) != 0);
            let memory = GlobalAlloc(GMEM_MOVEABLE, 4);
            GlobalLock(memory).cast::<u32>().write_unaligned(value);
            GlobalUnlock(memory);
            let format = RegisterClipboardFormatW(system::wide(name).as_ptr());
            assert!(!SetClipboardData(format, memory).is_null());
            CloseClipboard();
        }
    }

    #[test]
    fn copies_are_read_as_what_they_are_and_secrets_are_noticed() {
        let mut clipboard = own_clipboard();
        let before = system::clipboard_changes();
        clipboard.set_html("<b>Hello</b>", Some("Hello")).unwrap();
        assert_ne!(system::clipboard_changes(), before);
        let (clip, _) = read(&mut clipboard, Some("Notes".into())).unwrap();
        assert_eq!(
            (clip.kind, clip.text.as_str(), clip.app.as_deref()),
            (Kind::Text, "Hello", Some("Notes"))
        );
        assert!(clip.html.unwrap().contains("<b>Hello</b>"));

        let file = std::env::current_exe().unwrap();
        clipboard.set().file_list(&[&file]).unwrap();
        assert_eq!(read(&mut clipboard, None).unwrap().0.kind, Kind::Files);

        let bytes = [255, 0, 0, 255].repeat(6);
        clipboard.set_image(ImageData { width: 3, height: 2, bytes: bytes.into() }).unwrap();
        let (clip, png) = read(&mut clipboard, None).unwrap();
        assert_eq!((clip.kind, clip.text.as_str()), (Kind::Image, "Image 3 × 2"));
        assert_eq!(picture::decode(&png.unwrap()).unwrap().into_rgb8().get_pixel(2, 1).0, [255, 0, 0]);

        assert!(!system::clipboard_is_secret());
        for (name, value, is_secret) in [
            ("ExcludeClipboardContentFromMonitorProcessing", 0, true),
            ("Clipboard Viewer Ignore", 0, true),
            ("CanIncludeInClipboardHistory", 0, true),
            ("CanIncludeInClipboardHistory", 1, false),
        ] {
            clipboard.set_text("example").unwrap();
            mark(name, value);
            assert_eq!(system::clipboard_is_secret(), is_secret, "{name} {value}");
        }
    }
}
