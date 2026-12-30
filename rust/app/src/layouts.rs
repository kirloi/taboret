//! Puts the windows of other apps in their places: by shortcut, by a click, or by dragging one
//! to an edge of the screen. Only Windows lets an app do this everywhere.

#[cfg(not(windows))]
mod nowhere {
    use tauri::AppHandle;

    use crate::shortcuts::Action;

    pub fn update(_: &AppHandle) {}
    pub fn stop() {}
    pub fn perform(_: &AppHandle, _: &Action) -> Result<(), String> {
        Ok(())
    }
    pub fn app_in_use() -> Option<String> {
        None
    }
    pub fn snap_is_on() -> bool {
        false
    }
}

#[cfg(not(windows))]
pub use nowhere::*;
#[cfg(windows)]
pub use snap::snap_is_on;
#[cfg(windows)]
pub use watching::{app_in_use, perform, stop, update};

/// Windows' own way of placing windows, which can step aside for ours.
#[cfg(windows)]
mod snap {
    use std::ffi::c_void;
    use std::ptr::null_mut;
    use std::sync::Mutex;

    use windows_sys::Win32::System::Registry::{HKEY_CURRENT_USER, RRF_RT_REG_SZ, RegGetValueW};
    use windows_sys::Win32::UI::WindowsAndMessaging::{
        SPI_GETDOCKMOVING, SPI_GETWINARRANGING, SPI_SETDOCKMOVING, SPIF_SENDCHANGE, SystemParametersInfoW,
    };

    use crate::system::wide;

    /// Whether Taboret has the edges off now.
    static IS_OURS: Mutex<bool> = Mutex::new(false);

    fn is_on(what: u32) -> bool {
        let mut is_on = 1i32;
        // SAFETY: Windows writes one BOOL, which is this size.
        unsafe { SystemParametersInfoW(what, 0, (&raw mut is_on).cast::<c_void>(), 0) };
        is_on != 0
    }

    /// Whether Windows itself answers when a window is dragged to an edge.
    pub fn snap_is_on() -> bool {
        is_on(SPI_GETWINARRANGING) && is_on(SPI_GETDOCKMOVING)
    }

    /// Only the edges: without the rest of Snap a maximised window can't be dragged down, and
    /// Windows' keys for it do nothing. Changed until the user signs out and never saved, so that
    /// whatever happens to Taboret the setting they chose comes back.
    fn turn(on: bool) {
        if on != is_on(SPI_GETDOCKMOVING) {
            // SAFETY: this one takes its answer in the second argument.
            unsafe { SystemParametersInfoW(SPI_SETDOCKMOVING, on.into(), null_mut(), SPIF_SENDCHANGE) };
        }
    }

    /// What the user chose in Windows' settings.
    fn is_wanted() -> bool {
        let (mut text, mut size) = ([0u16; 4], 8u32);
        // SAFETY: the size is the buffer's, in bytes.
        let failed = unsafe {
            RegGetValueW(
                HKEY_CURRENT_USER,
                wide("Control Panel\\Desktop").as_ptr(),
                wide("DockMoving").as_ptr(),
                RRF_RT_REG_SZ,
                null_mut(),
                text.as_mut_ptr().cast(),
                &mut size,
            )
        };
        failed != 0 || text[0] != u16::from(b'0')
    }

    pub fn replace(with_ours: bool) {
        let mut is_ours = IS_OURS.lock().unwrap_or_else(|broken| broken.into_inner());
        if with_ours {
            turn(false);
        } else if *is_ours {
            turn(is_wanted());
        }
        *is_ours = with_ours;
    }
}

/// One window of another app.
#[cfg(windows)]
mod window {
    use std::mem::{size_of, zeroed};
    use std::ptr::null_mut;

    use taboret_kit::window_zone::Rect;
    use windows_sys::Win32::Foundation::{ERROR_ACCESS_DENIED, GetLastError, HWND, LPARAM, RECT};
    use windows_sys::Win32::Graphics::Dwm::{
        DWMWA_CLOAKED, DWMWA_EXTENDED_FRAME_BOUNDS, DwmGetWindowAttribute,
    };
    use windows_sys::Win32::Graphics::Gdi::*;
    use windows_sys::Win32::UI::HiDpi::{GetDpiForMonitor, MDT_EFFECTIVE_DPI};
    use windows_sys::Win32::UI::WindowsAndMessaging::*;

    use crate::system;

    fn rect(r: RECT) -> Rect {
        Rect { left: r.left, top: r.top, right: r.right, bottom: r.bottom }
    }

    #[derive(Clone, Copy, PartialEq)]
    pub struct Screen {
        pub whole: Rect,
        /// Without the taskbar.
        pub free: Rect,
        pub scale: f64,
    }

    impl Screen {
        fn of(monitor: HMONITOR) -> Self {
            // SAFETY: the structure says its own size.
            unsafe {
                let mut about: MONITORINFO = zeroed();
                about.cbSize = size_of::<MONITORINFO>() as u32;
                GetMonitorInfoW(monitor, &mut about);
                let (mut dpi, mut same) = (96, 96);
                GetDpiForMonitor(monitor, MDT_EFFECTIVE_DPI, &mut dpi, &mut same);
                Self {
                    whole: rect(about.rcMonitor),
                    free: rect(about.rcWork),
                    scale: f64::from(dpi.max(96)) / 96.0,
                }
            }
        }

        pub fn at((x, y): (i32, i32)) -> Self {
            // SAFETY: the nearest one, so there always is one.
            Self::of(unsafe {
                MonitorFromPoint(windows_sys::Win32::Foundation::POINT { x, y }, MONITOR_DEFAULTTONEAREST)
            })
        }

        /// From left to right.
        pub fn all() -> Vec<Self> {
            unsafe extern "system" fn add(monitor: HMONITOR, _: HDC, _: *mut RECT, all: LPARAM) -> i32 {
                // SAFETY: the list below, which outlives the call.
                unsafe { (*(all as *mut Vec<Screen>)).push(Screen::of(monitor)) };
                1
            }
            let mut all: Vec<Self> = Vec::new();
            // SAFETY: called back before it returns.
            unsafe { EnumDisplayMonitors(null_mut(), std::ptr::null(), Some(add), &raw mut all as LPARAM) };
            all.sort_by_key(|s| (s.whole.left, s.whole.top));
            all
        }
    }

    /// The number Windows knows it by. One that is gone answers nothing, and does nothing.
    #[derive(Clone, Copy, PartialEq)]
    pub struct Window(pub isize);

    /// Where one was, to go back to.
    #[derive(Clone, Copy)]
    pub struct Place {
        pub frame: Rect,
        whole: WINDOWPLACEMENT,
    }

    impl Window {
        fn handle(self) -> HWND {
            self.0 as HWND
        }

        fn style(self) -> u32 {
            unsafe { GetWindowLongPtrW(self.handle(), GWL_STYLE) as u32 }
        }

        pub fn exists(self) -> bool {
            unsafe { IsWindow(self.handle()) != 0 }
        }

        pub fn process(self) -> u32 {
            let mut process = 0;
            // SAFETY: a window that is gone gives no process.
            unsafe { GetWindowThreadProcessId(self.handle(), &mut process) };
            process
        }

        fn is_ours(self) -> bool {
            self.process() == std::process::id()
        }

        /// Whether it is a window people see as one: not the desktop, the taskbar or a tooltip.
        pub fn can_move(self) -> bool {
            let window = self.handle();
            // SAFETY: only questions, into buffers of the sizes given.
            unsafe {
                if IsWindowVisible(window) == 0 || IsIconic(window) != 0 || self.is_ours() {
                    return false;
                }
                let more = GetWindowLongPtrW(window, GWL_EXSTYLE) as u32;
                if self.style() & WS_CHILD != 0 || more & (WS_EX_TOOLWINDOW | WS_EX_NOACTIVATE) != 0 {
                    return false;
                }
                // Store apps that sleep and windows on other desktops are there, unseen.
                let mut cloaked = 0u32;
                DwmGetWindowAttribute(window, DWMWA_CLOAKED as u32, (&raw mut cloaked).cast(), 4);
                let mut class = [0u16; 64];
                let length = GetClassNameW(window, class.as_mut_ptr(), class.len() as i32).max(0);
                let class = String::from_utf16_lossy(&class[..length as usize]);
                let is_shell = ["Progman", "WorkerW", "Shell_TrayWnd", "Shell_SecondaryTrayWnd"]
                    .contains(&class.as_str());
                let frame = self.frame();
                cloaked == 0 && !is_shell && frame.width() > 0 && frame.height() > 0
            }
        }

        /// The one in front, or the first one behind Taboret when that is Taboret.
        pub fn in_use() -> Option<Self> {
            // SAFETY: only questions. A window that goes away meanwhile ends the walk.
            unsafe {
                let front = Self(GetAncestor(GetForegroundWindow(), GA_ROOT) as isize);
                if !front.is_ours() {
                    return Some(front).filter(|w| w.can_move());
                }
                let mut next = GetTopWindow(null_mut());
                let mut above = None;
                while !next.is_null() {
                    let window = Self(next as isize);
                    if window.can_move() {
                        // Those kept above the others are there whether they were in use or not.
                        if GetWindowLongPtrW(next, GWL_EXSTYLE) as u32 & WS_EX_TOPMOST == 0 {
                            return Some(window);
                        }
                        above = above.or(Some(window));
                    }
                    next = GetWindow(next, GW_HWNDNEXT);
                }
                above
            }
        }

        pub fn app_name(self) -> Option<String> {
            let app = system::app_of(self.process())?;
            if app.id != "applicationframehost.exe" {
                return Some(app.name);
            }
            // Store apps live in a window of the system's, which only has their title.
            let mut title = [0u16; 128];
            // SAFETY: the size is the buffer's.
            let length = unsafe { GetWindowTextW(self.handle(), title.as_mut_ptr(), title.len() as i32) };
            Some(String::from_utf16_lossy(&title[..length.max(0) as usize]))
        }

        fn outside(self) -> Rect {
            // SAFETY: Windows writes the rectangle.
            unsafe {
                let mut outside: RECT = zeroed();
                GetWindowRect(self.handle(), &mut outside);
                rect(outside)
            }
        }

        /// As it is seen. Windows counts a few invisible pixels around it, for its edges to be
        /// easy to catch, and places set by those would never meet.
        pub fn frame(self) -> Rect {
            // SAFETY: Windows writes the rectangle, which has the size given.
            unsafe {
                let mut seen: RECT = zeroed();
                let size = size_of::<RECT>() as u32;
                let kind = DWMWA_EXTENDED_FRAME_BOUNDS as u32;
                match DwmGetWindowAttribute(self.handle(), kind, (&raw mut seen).cast(), size) {
                    0 => rect(seen),
                    _ => self.outside(),
                }
            }
        }

        pub fn place(self) -> Place {
            // SAFETY: the structure says its own size.
            unsafe {
                let mut whole: WINDOWPLACEMENT = zeroed();
                whole.length = size_of::<WINDOWPLACEMENT>() as u32;
                GetWindowPlacement(self.handle(), &mut whole);
                Place { frame: self.frame(), whole }
            }
        }

        pub fn screen(self) -> Screen {
            Screen::of(unsafe { MonitorFromWindow(self.handle(), MONITOR_DEFAULTTONEAREST) })
        }

        pub fn is_maximised(self) -> bool {
            unsafe { IsZoomed(self.handle()) != 0 }
        }

        /// A film or a game: it has the whole screen, and no title to drag.
        pub fn is_full_screen(self) -> bool {
            self.style() & WS_CAPTION != WS_CAPTION && self.outside() == self.screen().whole
        }

        /// Waiting for one that has stopped answering would stop Taboret too.
        pub fn is_stuck(self) -> bool {
            unsafe { IsHungAppWindow(self.handle()) != 0 }
        }

        /// To its size from before it was maximised, without coming to the front.
        pub fn unmaximise(self) {
            if self.is_maximised() {
                unsafe { ShowWindow(self.handle(), SW_SHOWNOACTIVATE) };
            }
        }

        /// False when it has no button for it.
        pub fn maximise(self) -> bool {
            let can = self.style() & WS_MAXIMIZEBOX != 0;
            if can {
                unsafe { ShowWindow(self.handle(), SW_MAXIMIZE) };
            }
            can
        }

        pub fn put(self, goal: &Rect, screen: &Screen) -> Result<(), String> {
            let can_resize = self.style() & WS_THICKFRAME != 0;
            // On a screen with another scale the app changes the window's size itself, once it
            // is there. The second time puts that right.
            for _ in 0..2 {
                let (seen, outside) = (self.frame(), self.outside());
                let goal = if can_resize { *goal } else { seen.keeping_size(goal, &screen.free) };
                if seen == goal {
                    break;
                }
                let (left, top) =
                    (goal.left - (seen.left - outside.left), goal.top - (seen.top - outside.top));
                let width = goal.right + (outside.right - seen.right) - left;
                let height = goal.bottom + (outside.bottom - seen.bottom) - top;
                let how = SWP_NOZORDER | SWP_NOOWNERZORDER | SWP_NOACTIVATE;
                let how = if can_resize { how } else { how | SWP_NOSIZE };
                // SAFETY: a window that is gone only makes it fail.
                let failed = unsafe {
                    (SetWindowPos(self.handle(), null_mut(), left, top, width, height, how) == 0)
                        .then(|| GetLastError())
                };
                match failed {
                    None => {}
                    Some(ERROR_ACCESS_DENIED) => {
                        let name = self.app_name().unwrap_or("This app".into());
                        return Err(format!(
                            "{name} runs as administrator, so Windows doesn’t let Taboret move it."
                        ));
                    }
                    Some(_) => return Err("Windows didn’t let this window be moved.".into()),
                }
            }
            Ok(())
        }

        pub fn put_back(self, place: &Place) -> Result<(), String> {
            if place.whole.showCmd == SW_SHOWMAXIMIZED as u32 {
                unsafe { SetWindowPlacement(self.handle(), &place.whole) };
                return Ok(());
            }
            self.unmaximise();
            let middle =
                ((place.frame.left + place.frame.right) / 2, (place.frame.top + place.frame.bottom) / 2);
            self.put(&place.frame, &Screen::at(middle))
        }
    }
}

/// Moves them, and sees them being dragged.
#[cfg(windows)]
mod watching {
    use std::cell::RefCell;
    use std::mem::zeroed;
    use std::ptr::{null, null_mut};
    use std::sync::Mutex;
    use std::time::Duration;

    use taboret_kit::window_zone::{Rect, WindowZone};
    use tauri::AppHandle;
    use windows_sys::Win32::Foundation::{HWND, LPARAM, POINT, WPARAM};
    use windows_sys::Win32::Graphics::Dwm::{
        DWMWA_BORDER_COLOR, DWMWA_WINDOW_CORNER_PREFERENCE, DWMWCP_ROUND, DwmSetWindowAttribute,
    };
    use windows_sys::Win32::Graphics::Gdi::CreateSolidBrush;
    use windows_sys::Win32::System::Diagnostics::Debug::MessageBeep;
    use windows_sys::Win32::System::LibraryLoader::GetModuleHandleW;
    use windows_sys::Win32::System::Threading::GetCurrentThreadId;
    use windows_sys::Win32::UI::Accessibility::{HWINEVENTHOOK, SetWinEventHook, UnhookWinEvent};
    use windows_sys::Win32::UI::WindowsAndMessaging::*;

    use super::snap;
    use super::window::{Place, Screen, Window};
    use crate::shortcuts::Action;
    use crate::state::{Windows, problem, store};
    use crate::system::wide;

    /// Where a window was before Taboret moved it, and where Taboret left it.
    struct Moved {
        window: Window,
        before: Place,
        after: Rect,
    }

    static MOVED: Mutex<Vec<Moved>> = Mutex::new(Vec::new());

    fn settings(app: &AppHandle) -> Windows {
        store(app).data().settings.windows.clone()
    }

    pub fn app_in_use() -> Option<String> {
        Window::in_use()?.app_name()
    }

    /// The answer says what stopped it.
    pub fn perform(app: &AppHandle, action: &Action) -> Result<(), String> {
        let done = act(&settings(app), action);
        if done.is_err() {
            // From a shortcut there may be no window of ours to say it in.
            unsafe { MessageBeep(MB_ICONWARNING) };
        }
        done
    }

    fn act(settings: &Windows, action: &Action) -> Result<(), String> {
        let window = Window::in_use().ok_or("Click a window first, then choose its place.")?;
        if window.is_stuck() {
            return Err("This app isn’t answering. Try again when it is.".into());
        }
        if window.is_full_screen() {
            return Err("This window has the whole screen. Leave full screen first.".into());
        }
        match action {
            Action::Zone(id) => match settings.plan.zone(id) {
                Some(zone) => put(window, zone, settings.gap, window.place(), window.screen()),
                None => Ok(()),
            },
            Action::NextScreen => next_screen(window),
            Action::PutBack => {
                let mut moved = MOVED.lock().unwrap_or_else(|broken| broken.into_inner());
                let at = moved.iter().position(|m| m.window == window);
                let before = moved.remove(at.ok_or("Taboret hasn’t moved this window.")?).before;
                drop(moved);
                window.put_back(&before)
            }
            _ => Ok(()),
        }
    }

    pub(super) fn put(
        window: Window, zone: &WindowZone, gap: i32, before: Place, screen: Screen,
    ) -> Result<(), String> {
        let gap = (f64::from(gap) * screen.scale).round() as i32;
        // It keeps this size when the layout is only a centre.
        window.unmaximise();
        let goal = zone.frame(&window.frame(), &screen.free, gap, screen.scale);
        let is_whole = zone.is_whole_screen() && gap == 0;
        // Truly maximised, so that a double click on its title brings it back. It maximises on
        // the screen where it is.
        if !(is_whole && window.screen() == screen && window.maximise()) {
            window.put(&goal, &screen)?;
            if is_whole {
                window.maximise();
            }
        }
        remember(window, before);
        Ok(())
    }

    /// Same place and proportions on the next screen.
    fn next_screen(window: Window) -> Result<(), String> {
        let (screens, screen, before) = (Screen::all(), window.screen(), window.place());
        let at = screens.iter().position(|s| *s == screen).unwrap_or(0);
        if screens.len() < 2 {
            return Err("There is only one screen.".into());
        }
        let next = screens[(at + 1) % screens.len()];
        let was_maximised = window.is_maximised();
        window.unmaximise();
        window.put(&window.frame().moved(&screen.free, &next.free), &next)?;
        if was_maximised {
            window.maximise();
        }
        remember(window, before);
        Ok(())
    }

    fn remember(window: Window, mut before: Place) {
        let mut moved = MOVED.lock().unwrap_or_else(|broken| broken.into_inner());
        // Several layouts in a row still go back to the first place; a window moved by hand
        // since starts afresh.
        if let Some(last) = moved.iter().find(|m| m.window == window && m.after == before.frame) {
            before = last.before;
        }
        moved.retain(|m| m.window != window && m.window.exists());
        moved.push(Moved { window, before, after: window.frame() });
    }

    // Dragging to an edge.

    struct Drag {
        window: Window,
        start: Place,
        is_moving: bool,
        timer: usize,
        /// Where it would land now.
        goal: Option<(WindowZone, Screen)>,
    }

    struct Watch {
        app: AppHandle,
        shade: HWND,
        drag: Option<Drag>,
    }

    thread_local! {
        static WATCH: RefCell<Option<Watch>> = const { RefCell::new(None) };
    }

    /// The thread that watches, while there is one.
    static THREAD: Mutex<Option<u32>> = Mutex::new(None);

    /// Does what the settings say now.
    pub fn update(app: &AppHandle) {
        let settings = settings(app);
        snap::replace(settings.on && settings.takes_over);
        let mut thread = THREAD.lock().unwrap_or_else(|broken| broken.into_inner());
        match *thread {
            None if settings.on => {
                let (app, (tell, told)) = (app.clone(), std::sync::mpsc::channel());
                std::thread::spawn(move || watch(app, &tell));
                // Once it can be told to stop.
                *thread = told.recv().ok();
            }
            Some(id) if !settings.on => {
                // SAFETY: that thread's own loop takes it as the end.
                unsafe { PostThreadMessageW(id, WM_QUIT, 0, 0) };
                *thread = None;
            }
            _ => {}
        }
    }

    /// The last thing: Snap goes back to what the user chose.
    pub fn stop() {
        snap::replace(false);
    }

    fn watch(app: AppHandle, tell: &std::sync::mpsc::Sender<u32>) {
        // SAFETY: everything made here is let go here, on this same thread.
        unsafe {
            let mut message: MSG = zeroed();
            // Makes the queue that the end is sent to.
            PeekMessageW(&mut message, null_mut(), 0, 0, PM_NOREMOVE);
            let _ = tell.send(GetCurrentThreadId());
            // Windows says when a window starts and stops being moved, whoever moves it, so
            // neither the mouse nor the keys have to be watched.
            let how = WINEVENT_OUTOFCONTEXT | WINEVENT_SKIPOWNPROCESS;
            let (from, to) = (EVENT_SYSTEM_MOVESIZESTART, EVENT_SYSTEM_MOVESIZEEND);
            let hook = SetWinEventHook(from, to, null_mut(), Some(on_event), 0, 0, how);
            if hook.is_null() {
                problem(&app, "Dragging windows to an edge doesn’t work now. Restart Taboret to try again.");
            }
            let shade = make_shade();
            WATCH.set(Some(Watch { app, shade, drag: None }));
            while GetMessageW(&mut message, null_mut(), 0, 0) > 0 {
                DispatchMessageW(&message);
            }
            UnhookWinEvent(hook);
            if let Some(Watch { drag: Some(drag), .. }) = WATCH.take() {
                KillTimer(null_mut(), drag.timer);
            }
            DestroyWindow(shade);
        }
    }

    unsafe extern "system" fn on_event(
        _: HWINEVENTHOOK, event: u32, window: HWND, object: i32, _: i32, _: u32, _: u32,
    ) {
        if object != OBJID_WINDOW {
            return;
        }
        WATCH.with(|watch| {
            // Busy only if Windows called from inside this very thread; then it is not a drag.
            let Ok(mut watch) = watch.try_borrow_mut() else { return };
            let Some(watch) = watch.as_mut() else { return };
            if event == EVENT_SYSTEM_MOVESIZESTART {
                watch.started(Window(window as isize));
            } else {
                watch.ended();
            }
        });
    }

    unsafe extern "system" fn on_timer(_: HWND, _: u32, _: usize, _: u32) {
        WATCH.with(|watch| {
            if let Ok(mut watch) = watch.try_borrow_mut()
                && let Some(watch) = watch.as_mut()
            {
                watch.moved();
            }
        });
    }

    impl Watch {
        fn started(&mut self, window: Window) {
            self.leave();
            // With Snap on, Windows places it. Two answers to one drag would be worse than none.
            if !settings(&self.app).drags || snap::snap_is_on() || !window.can_move() {
                return;
            }
            // SAFETY: the callback has the shape Windows asks for, and the timer ends with the drag.
            let timer = unsafe { SetTimer(null_mut(), 0, 16, Some(on_timer)) };
            let start = window.place();
            self.drag = Some(Drag { window, start, is_moving: false, timer, goal: None });
        }

        /// Shows where the window would land.
        fn moved(&mut self) {
            let Some(drag) = self.drag.as_mut() else { return };
            drag.is_moving |= drag.start.frame.was_dragged_to(&drag.window.frame());
            if !drag.is_moving {
                return;
            }
            let mut at = POINT { x: 0, y: 0 };
            unsafe { GetCursorPos(&mut at) };
            let screen = Screen::at((at.x, at.y));
            let settings = settings(&self.app);
            let zone = settings.plan.zone_at((at.x, at.y), &screen.whole, &screen.free, screen.scale);
            let goal = zone.map(|zone| (zone.clone(), screen));
            if goal == drag.goal {
                return;
            }
            drag.goal = goal;
            match &drag.goal {
                Some((zone, screen)) => {
                    let gap = (f64::from(settings.gap) * screen.scale).round() as i32;
                    let place = zone.frame(&drag.window.frame(), &screen.free, gap, screen.scale);
                    show_shade(self.shade, drag.window, &place, screen.scale);
                }
                None => drop(unsafe { ShowWindow(self.shade, SW_HIDE) }),
            }
        }

        fn ended(&mut self) {
            // The last few pixels, which the timer may not have seen.
            self.moved();
            let Some(drag) = self.leave() else { return };
            let Some((zone, screen)) = drag.goal else { return };
            // Esc puts it back where it was, and that is where it should stay.
            if drag.window.frame() == drag.start.frame {
                return;
            }
            let app = self.app.clone();
            std::thread::spawn(move || {
                // After the app has finished its own drag, which would move the window again.
                std::thread::sleep(Duration::from_millis(40));
                if let Err(reason) = put(drag.window, &zone, settings(&app).gap, drag.start, screen) {
                    problem(&app, reason);
                }
            });
        }

        fn leave(&mut self) -> Option<Drag> {
            let drag = self.drag.take()?;
            unsafe {
                KillTimer(null_mut(), drag.timer);
                ShowWindow(self.shade, SW_HIDE);
            }
            Some(drag)
        }
    }

    unsafe extern "system" fn on_shade(window: HWND, message: u32, a: WPARAM, b: LPARAM) -> isize {
        unsafe { DefWindowProcW(window, message, a, b) }
    }

    /// The rectangle that shows where a dragged window will land. Never clicked or focused.
    fn make_shade() -> HWND {
        // SAFETY: the names live through the calls that read them.
        unsafe {
            let program = GetModuleHandleW(null());
            let class = wide("TaboretShade");
            let about = WNDCLASSW {
                lpfnWndProc: Some(on_shade),
                hInstance: program,
                lpszClassName: class.as_ptr(),
                hbrBackground: CreateSolidBrush(0x0080_8080),
                ..zeroed()
            };
            // The second time it is there already, which is as good.
            RegisterClassW(&about);
            let style = WS_EX_LAYERED | WS_EX_TRANSPARENT | WS_EX_TOOLWINDOW | WS_EX_NOACTIVATE;
            let (none, class) = (null_mut(), class.as_ptr());
            let shade = CreateWindowExW(
                style,
                class,
                null(),
                WS_POPUP,
                0,
                0,
                1,
                1,
                none,
                null_mut(),
                program,
                null(),
            );
            SetLayeredWindowAttributes(shade, 0, 110, LWA_ALPHA);
            for (what, value) in
                [(DWMWA_WINDOW_CORNER_PREFERENCE, DWMWCP_ROUND as u32), (DWMWA_BORDER_COLOR, 0x00FF_FFFF)]
            {
                DwmSetWindowAttribute(shade, what as u32, (&raw const value).cast(), 4);
            }
            shade
        }
    }

    /// Right behind the window being dragged, and over all the others.
    fn show_shade(shade: HWND, behind: Window, place: &Rect, scale: f64) {
        let inset = (6.0 * scale) as i32;
        let (width, height) = (place.width() - 2 * inset, place.height() - 2 * inset);
        let how = SWP_NOACTIVATE | SWP_SHOWWINDOW;
        // SAFETY: if the other window is gone, it only isn't shown.
        unsafe {
            SetWindowPos(shade, behind.0 as HWND, place.left + inset, place.top + inset, width, height, how)
        };
    }
}
