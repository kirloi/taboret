//! What only the system knows: the app in front, and what is said about the clipboard.

use serde::{Deserialize, Serialize};

/// An app as Taboret remembers it: `code.exe`, shown as “Visual Studio Code”.
#[derive(Clone, Debug, PartialEq, Serialize, Deserialize)]
pub struct App {
    pub id: String,
    pub name: String,
}

#[cfg(windows)]
pub use windows::*;

#[cfg(windows)]
mod windows {
    use std::ffi::c_void;
    use std::path::{Path, PathBuf};
    use std::ptr::null_mut;
    use std::sync::Mutex;

    use windows_sys::Win32::Foundation::CloseHandle;
    use windows_sys::Win32::Storage::FileSystem::{
        GetFileVersionInfoSizeW, GetFileVersionInfoW, VerQueryValueW,
    };
    use windows_sys::Win32::System::DataExchange::{
        CloseClipboard, GetClipboardData, GetClipboardSequenceNumber, IsClipboardFormatAvailable,
        OpenClipboard, RegisterClipboardFormatW,
    };
    use windows_sys::Win32::System::Memory::{GlobalLock, GlobalSize, GlobalUnlock};
    use windows_sys::Win32::System::Threading::{
        OpenProcess, PROCESS_QUERY_LIMITED_INFORMATION, QueryFullProcessImageNameW,
    };
    use windows_sys::Win32::UI::WindowsAndMessaging::{GetForegroundWindow, GetWindowThreadProcessId};

    use super::App;

    pub fn wide(text: &str) -> Vec<u16> {
        text.encode_utf16().chain([0]).collect()
    }

    /// None while Taboret itself is in front, or when Windows doesn't say.
    pub fn front_app() -> Option<App> {
        let mut process = 0;
        // SAFETY: a window that is gone gives no process.
        unsafe { GetWindowThreadProcessId(GetForegroundWindow(), &mut process) };
        if process == 0 || process == std::process::id() {
            return None;
        }
        // Asked twice a second, and nearly always the same one.
        static LAST: Mutex<Option<(PathBuf, App)>> = Mutex::new(None);
        let path = program(process)?;
        let mut last = LAST.lock().ok()?;
        if let Some((_, app)) = last.as_ref().filter(|(known, _)| *known == path) {
            return Some(app.clone());
        }
        let app = app_at(&path)?;
        *last = Some((path, app.clone()));
        Some(app)
    }

    /// The program a window belongs to.
    pub fn app_of(process: u32) -> Option<App> {
        app_at(&program(process)?)
    }

    fn program(process: u32) -> Option<PathBuf> {
        let mut path = [0u16; 1024];
        let mut length = path.len() as u32;
        // SAFETY: the handle is checked and closed, and the length is the buffer's.
        let done = unsafe {
            let handle = OpenProcess(PROCESS_QUERY_LIMITED_INFORMATION, 0, process);
            if handle.is_null() {
                return None;
            }
            let done = QueryFullProcessImageNameW(handle, 0, path.as_mut_ptr(), &mut length);
            CloseHandle(handle);
            done
        };
        (done != 0).then(|| String::from_utf16_lossy(&path[..length as usize]).into())
    }

    pub fn app_at(path: &Path) -> Option<App> {
        let id = path.file_name()?.to_str()?.to_lowercase();
        let stem = path.file_stem()?.to_string_lossy().into_owned();
        Some(App { id, name: description(path).unwrap_or(stem) })
    }

    /// The name a program gives itself.
    fn description(path: &Path) -> Option<String> {
        let path = wide(path.to_str()?);
        // SAFETY: the buffer has the size Windows asked for, and what is found points inside it.
        unsafe {
            let size = GetFileVersionInfoSizeW(path.as_ptr(), null_mut());
            if size == 0 {
                return None;
            }
            // Of numbers, so that it is aligned for what is read from it.
            let mut data = vec![0u32; size as usize / 4 + 1];
            if GetFileVersionInfoW(path.as_ptr(), 0, size, data.as_mut_ptr().cast()) == 0 {
                return None;
            }
            let find = |what: &str| {
                let (mut found, mut length): (*mut c_void, u32) = (null_mut(), 0);
                let done = VerQueryValueW(data.as_ptr().cast(), wide(what).as_ptr(), &mut found, &mut length);
                (done != 0 && length > 0 && !found.is_null()).then_some((found, length as usize))
            };
            let (languages, length) = find("\\VarFileInfo\\Translation")?;
            if length < 4 {
                return None;
            }
            let (language, page) = *languages.cast::<(u16, u16)>();
            let (text, length) =
                find(&format!("\\StringFileInfo\\{language:04x}{page:04x}\\FileDescription"))?;
            let text = String::from_utf16_lossy(std::slice::from_raw_parts(text.cast(), length));
            let text = text.trim_end_matches('\0').trim();
            (!text.is_empty()).then(|| text.to_string())
        }
    }

    /// A number that goes up with every copy. Reading it reads nothing of what was copied.
    pub fn clipboard_changes() -> u32 {
        // SAFETY: takes nothing.
        unsafe { GetClipboardSequenceNumber() }
    }

    /// Whether what is there was marked as not to be remembered, as password managers do.
    pub fn clipboard_is_secret() -> bool {
        // SAFETY: names are null-terminated.
        let format = |name: &str| unsafe { RegisterClipboardFormatW(wide(name).as_ptr()) };
        let has = |format: u32| unsafe { IsClipboardFormatAvailable(format) != 0 };
        if has(format("ExcludeClipboardContentFromMonitorProcessing"))
            || has(format("Clipboard Viewer Ignore"))
        {
            return true;
        }
        let history = format("CanIncludeInClipboardHistory");
        // One that says neither yes nor no is taken as a no.
        has(history) && number(history) != Some(1)
    }

    fn number(format: u32) -> Option<u32> {
        // SAFETY: the memory is the clipboard's, read only while it is open and only if large enough.
        unsafe {
            if OpenClipboard(null_mut()) == 0 {
                return None;
            }
            let handle = GetClipboardData(format);
            let mut value = None;
            if !handle.is_null() && GlobalSize(handle) >= 4 {
                let data = GlobalLock(handle).cast::<u32>();
                if !data.is_null() {
                    value = Some(data.read_unaligned());
                    GlobalUnlock(handle);
                }
            }
            CloseClipboard();
            value
        }
    }
}
