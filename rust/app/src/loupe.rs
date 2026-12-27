//! Picking a colour from the screen. On Linux the desktop's own picker does it.
//! Windows has none, so this is Taboret's: it reads the few pixels around the pointer, only
//! while you pick, and keeps only the one you choose.

use taboret_kit::Colour;

/// None when it was given up.
#[cfg(target_os = "linux")]
pub fn pick() -> Result<Option<Colour>, String> {
    use ashpd::desktop::{Color, ResponseError};
    let picked = tauri::async_runtime::block_on(async { Color::pick().send().await?.response() });
    match picked {
        Ok(c) => Ok(Some(Colour::new(c.red(), c.green(), c.blue()))),
        Err(ashpd::Error::Response(ResponseError::Cancelled)) => Ok(None),
        Err(_) => Err("This desktop has no colour picker that apps can use.".into()),
    }
}

#[cfg(windows)]
pub use screen::pick;

/// How many pixels across, with the chosen one in the middle.
#[cfg(any(windows, test))]
const ACROSS: usize = 11;

/// The loupe as premultiplied BGRA, `side(cell)` pixels square: the pixels enlarged in a disc,
/// inside a ring of the colour in the middle.
#[cfg(any(windows, test))]
fn draw(pixels: &[[u8; 3]], cell: usize) -> Vec<u32> {
    let side = side(cell);
    let (centre, disc) = (side as f64 / 2.0, (ACROSS * cell) as f64 / 2.0);
    let line = cell as f64 / 12.0;
    let ring = disc + 9.0 * line;
    let middle = pixels[pixels.len() / 2];
    let edge = (side - ACROSS * cell) / 2;
    let mut out = Vec::with_capacity(side * side);
    for y in 0..side {
        for x in 0..side {
            let far = (x as f64 + 0.5 - centre).hypot(y as f64 + 0.5 - centre);
            // How much of this pixel is inside a circle, for smooth edges.
            let inside = |radius: f64| (radius - far + 0.5).clamp(0.0, 1.0);
            let mut colour = [255.0; 3];
            let mut over = |top: [f64; 3], amount: f64| {
                (0..3).for_each(|i| colour[i] += (top[i] - colour[i]) * amount);
            };
            over(middle.map(f64::from), inside(ring));
            if inside(disc) > 0.0 {
                let place = |v: usize| (v.saturating_sub(edge) / cell).min(ACROSS - 1);
                over(pixels[place(y) * ACROSS + place(x)].map(f64::from), inside(disc));
                // A box around the chosen one, dark on light and light on dark.
                let off = |v: usize| (v as f64 + 0.5 - centre).abs().max(0.0);
                let reach = off(x).max(off(y)) - cell as f64 / 2.0;
                if (0.0..2.0 * line).contains(&reach) {
                    let light = middle.iter().map(|v| u32::from(*v)).sum::<u32>() > 380;
                    over(if light { [0.0; 3] } else { [255.0; 3] }, 1.0);
                }
            }
            let alpha = inside(ring + 2.0 * line);
            let [r, g, b] = colour.map(|v| (v * alpha).round() as u32);
            out.push(((alpha * 255.0).round() as u32) << 24 | r << 16 | g << 8 | b);
        }
    }
    out
}

#[cfg(any(windows, test))]
fn side(cell: usize) -> usize {
    ACROSS * cell + 2 * cell
}

#[cfg(windows)]
mod screen {
    use std::cell::Cell;
    use std::mem::{size_of, zeroed};
    use std::ptr::{null, null_mut};

    use windows_sys::Win32::Foundation::{LPARAM, LRESULT, POINT, SIZE, WPARAM};
    use windows_sys::Win32::Graphics::Gdi::*;
    use windows_sys::Win32::System::LibraryLoader::GetModuleHandleW;
    use windows_sys::Win32::UI::Input::KeyboardAndMouse::*;
    use windows_sys::Win32::UI::WindowsAndMessaging::*;

    use super::{ACROSS, Colour, draw, side};
    use crate::system::wide;

    #[derive(Clone, Copy, PartialEq)]
    enum Step {
        Looking,
        /// The button is down, here. It ends when the button comes up, so that the app
        /// underneath sees neither.
        Chosen(i32, i32),
        Leaving,
        Done(Option<(i32, i32)>),
    }

    thread_local! {
        static STEP: Cell<Step> = const { Cell::new(Step::Looking) };
    }

    /// While picking, clicks are Taboret's. Everything else passes.
    unsafe extern "system" fn on_mouse(code: i32, message: WPARAM, about: LPARAM) -> LRESULT {
        if code == HC_ACTION as i32 {
            // SAFETY: Windows gives this structure with this kind of message.
            let at = unsafe { (*(about as *const MSLLHOOKSTRUCT)).pt };
            let next = match (message as u32, STEP.get()) {
                (WM_LBUTTONDOWN, Step::Looking) => Some(Step::Chosen(at.x, at.y)),
                (WM_RBUTTONDOWN, Step::Looking) => Some(Step::Leaving),
                (WM_LBUTTONUP, Step::Chosen(x, y)) => Some(Step::Done(Some((x, y)))),
                (WM_RBUTTONUP, Step::Leaving) => Some(Step::Done(None)),
                (WM_LBUTTONDOWN | WM_LBUTTONUP | WM_RBUTTONDOWN | WM_RBUTTONUP, step) => Some(step),
                _ => None,
            };
            if let Some(next) = next {
                STEP.set(next);
                return 1;
            }
        }
        unsafe { CallNextHookEx(null_mut(), code, message, about) }
    }

    /// Only Esc, and the arrows, which move the pointer by one pixel. No other key is looked at.
    unsafe extern "system" fn on_key(code: i32, message: WPARAM, about: LPARAM) -> LRESULT {
        if code == HC_ACTION as i32 {
            // SAFETY: as above.
            let key = unsafe { (*(about as *const KBDLLHOOKSTRUCT)).vkCode } as u16;
            let (x, y) = match key {
                VK_LEFT => (-1, 0),
                VK_RIGHT => (1, 0),
                VK_UP => (0, -1),
                VK_DOWN => (0, 1),
                VK_ESCAPE => (0, 0),
                _ => return unsafe { CallNextHookEx(null_mut(), code, message, about) },
            };
            if matches!(message as u32, WM_KEYDOWN | WM_SYSKEYDOWN) {
                if key == VK_ESCAPE {
                    STEP.set(Step::Done(None));
                } else {
                    let mut at = POINT { x: 0, y: 0 };
                    unsafe {
                        GetCursorPos(&mut at);
                        SetCursorPos(at.x + x, at.y + y);
                    }
                }
            }
            return 1;
        }
        unsafe { CallNextHookEx(null_mut(), code, message, about) }
    }

    /// A bitmap in memory, and the way to draw with it.
    struct Canvas {
        dc: HDC,
        bitmap: HBITMAP,
        old: HGDIOBJ,
        bits: *mut u32,
        count: usize,
    }

    impl Canvas {
        fn new(side: usize) -> Option<Self> {
            // SAFETY: Windows makes the memory, `side` squared numbers of it, and frees it with the bitmap.
            unsafe {
                let mut about: BITMAPINFO = zeroed();
                about.bmiHeader = BITMAPINFOHEADER {
                    biSize: size_of::<BITMAPINFOHEADER>() as u32,
                    biWidth: side as i32,
                    // Negative: the first line is the top one.
                    biHeight: -(side as i32),
                    biPlanes: 1,
                    biBitCount: 32,
                    ..zeroed()
                };
                let mut bits = null_mut();
                let dc = CreateCompatibleDC(null_mut());
                let bitmap = CreateDIBSection(dc, &about, DIB_RGB_COLORS, &mut bits, null_mut(), 0);
                if bitmap.is_null() || bits.is_null() {
                    DeleteDC(dc);
                    return None;
                }
                let old = SelectObject(dc, bitmap);
                Some(Self { dc, bitmap, old, bits: bits.cast(), count: side * side })
            }
        }

        fn pixels(&mut self) -> &mut [u32] {
            // SAFETY: made with this size, and GDI has finished with it.
            unsafe {
                GdiFlush();
                std::slice::from_raw_parts_mut(self.bits, self.count)
            }
        }
    }

    impl Drop for Canvas {
        fn drop(&mut self) {
            unsafe {
                SelectObject(self.dc, self.old);
                DeleteObject(self.bitmap);
                DeleteDC(self.dc);
            }
        }
    }

    /// The pixels around a point. Past the edge of the screen they are black.
    fn look(canvas: &mut Canvas, x: i32, y: i32) -> Vec<[u8; 3]> {
        let (across, half) = (ACROSS as i32, ACROSS as i32 / 2);
        canvas.pixels().fill(0);
        // SAFETY: the screen's context is given back.
        unsafe {
            let screen = GetDC(null_mut());
            BitBlt(canvas.dc, 0, 0, across, across, screen, x - half, y - half, SRCCOPY);
            ReleaseDC(null_mut(), screen);
        }
        canvas.pixels().iter().map(|p| [(p >> 16) as u8, (p >> 8) as u8, *p as u8]).collect()
    }

    /// Keeps the loupe beside the pointer and inside the screen, never over what it looks at.
    fn place(at: POINT, side: i32, screen: &windows_sys::Win32::Foundation::RECT) -> POINT {
        let gap = ACROSS as i32 / 2 + 14;
        let beside = |v: i32, end: i32| if v + gap + side <= end { v + gap } else { v - gap - side };
        POINT { x: beside(at.x, screen.right), y: beside(at.y, screen.bottom) }
    }

    struct Hook(HHOOK);

    impl Drop for Hook {
        fn drop(&mut self) {
            unsafe { UnhookWindowsHookEx(self.0) };
        }
    }

    struct Window(windows_sys::Win32::Foundation::HWND);

    impl Drop for Window {
        fn drop(&mut self) {
            unsafe { DestroyWindow(self.0) };
        }
    }

    /// Waits for a click, on a thread of its own. None when it was given up.
    pub fn pick() -> Result<Option<Colour>, String> {
        let fail = || "The colour picker couldn’t open.".to_string();
        STEP.set(Step::Looking);
        // SAFETY: everything made here is let go by its own Drop, on this same thread.
        unsafe {
            let program = GetModuleHandleW(null());
            let class = wide("TaboretLoupe");
            let about = WNDCLASSW {
                lpfnWndProc: Some(DefWindowProcW),
                hInstance: program,
                lpszClassName: class.as_ptr(),
                ..zeroed()
            };
            // The second time it is there already, which is as good.
            RegisterClassW(&about);
            // Seen, but never clicked, focused or in the taskbar.
            let style =
                WS_EX_LAYERED | WS_EX_TOPMOST | WS_EX_TRANSPARENT | WS_EX_TOOLWINDOW | WS_EX_NOACTIVATE;
            let window = CreateWindowExW(
                style,
                class.as_ptr(),
                null(),
                WS_POPUP,
                0,
                0,
                1,
                1,
                null_mut(),
                null_mut(),
                program,
                null(),
            );
            if window.is_null() {
                return Err(fail());
            }
            let window = Window(window);
            let mut small = Canvas::new(ACROSS).ok_or_else(fail)?;
            let mouse = SetWindowsHookExW(WH_MOUSE_LL, Some(on_mouse), program, 0);
            if mouse.is_null() {
                return Err(fail());
            }
            let _mouse = Hook(mouse);
            let keys = SetWindowsHookExW(WH_KEYBOARD_LL, Some(on_key), program, 0);
            if keys.is_null() {
                return Err(fail());
            }
            let _keys = Hook(keys);
            // Wakes it for what moves under a still pointer.
            SetTimer(window.0, 1, 16, None);
            let mut large: Option<(usize, Canvas)> = None;
            let mut shown = (Vec::new(), POINT { x: i32::MIN, y: 0 });
            let mut message: MSG = zeroed();
            while GetMessageW(&mut message, null_mut(), 0, 0) > 0 {
                DispatchMessageW(&message);
                match STEP.get() {
                    Step::Done(None) => return Ok(None),
                    Step::Done(Some((x, y))) => {
                        let [r, g, b] = look(&mut small, x, y)[ACROSS * ACROSS / 2];
                        return Ok(Some(Colour::from_bytes(r, g, b)));
                    }
                    _ => {}
                }
                let mut at = POINT { x: 0, y: 0 };
                GetCursorPos(&mut at);
                let pixels = look(&mut small, at.x, at.y);
                if shown.0 == pixels && (shown.1.x, shown.1.y) == (at.x, at.y) {
                    continue;
                }
                let mut screen: MONITORINFO = zeroed();
                screen.cbSize = size_of::<MONITORINFO>() as u32;
                GetMonitorInfoW(MonitorFromPoint(at, MONITOR_DEFAULTTONEAREST), &mut screen);
                let cell =
                    12 * windows_sys::Win32::UI::HiDpi::GetDpiForWindow(window.0).max(96) as usize / 96;
                let side = side(cell);
                if large.as_ref().is_none_or(|(known, _)| *known != side) {
                    large = Some((side, Canvas::new(side).ok_or_else(fail)?));
                }
                let Some((_, canvas)) = large.as_mut() else { return Err(fail()) };
                canvas.pixels().copy_from_slice(&draw(&pixels, cell));
                let to = place(at, side as i32, &screen.rcMonitor);
                let blend = BLENDFUNCTION {
                    BlendOp: AC_SRC_OVER as u8,
                    BlendFlags: 0,
                    SourceConstantAlpha: 255,
                    AlphaFormat: AC_SRC_ALPHA as u8,
                };
                let size = SIZE { cx: side as i32, cy: side as i32 };
                UpdateLayeredWindow(
                    window.0,
                    null_mut(),
                    &to,
                    &size,
                    canvas.dc,
                    &POINT { x: 0, y: 0 },
                    0,
                    &blend,
                    ULW_ALPHA,
                );
                ShowWindow(window.0, SW_SHOWNOACTIVATE);
                shown = (pixels, at);
            }
            Ok(None)
        }
    }

    #[cfg(test)]
    mod tests {
        use std::time::Duration;

        use super::*;

        /// Run by hand, because it takes the mouse for a moment: `cargo test -- --ignored`.
        #[test]
        #[ignore]
        fn a_click_picks_and_esc_gives_up_and_no_other_app_sees_either() {
            let shown = || unsafe {
                let window = FindWindowW(wide("TaboretLoupe").as_ptr(), null());
                !window.is_null() && IsWindowVisible(window) != 0
            };
            let act = |inputs: &[INPUT]| {
                let picking = std::thread::spawn(pick);
                // It is shown only once the hooks are there to take the click.
                while !shown() {
                    std::thread::sleep(Duration::from_millis(5));
                }
                unsafe { SendInput(inputs.len() as u32, inputs.as_ptr(), size_of::<INPUT>() as i32) };
                picking.join().unwrap().unwrap()
            };
            let mouse = |flags| INPUT {
                r#type: INPUT_MOUSE,
                Anonymous: INPUT_0 { mi: MOUSEINPUT { dwFlags: flags, ..unsafe { zeroed() } } },
            };
            let key = |flags| INPUT {
                r#type: INPUT_KEYBOARD,
                Anonymous: INPUT_0 {
                    ki: KEYBDINPUT { wVk: VK_ESCAPE, dwFlags: flags, ..unsafe { zeroed() } },
                },
            };
            assert!(act(&[mouse(MOUSEEVENTF_LEFTDOWN), mouse(MOUSEEVENTF_LEFTUP)]).is_some());
            assert!(act(&[key(0)]).is_none());
            unsafe { SendInput(1, &key(KEYEVENTF_KEYUP), size_of::<INPUT>() as i32) };
        }

        #[test]
        fn the_loupe_never_covers_what_it_looks_at() {
            let screen = windows_sys::Win32::Foundation::RECT { left: 0, top: 0, right: 1920, bottom: 1080 };
            let (side, half) = (156, ACROSS as i32 / 2);
            for (x, y) in [(0, 0), (960, 540), (1919, 1079), (1919, 0), (0, 1079), (1750, 900)] {
                let at = place(POINT { x, y }, side, &screen);
                let apart = |v: i32, from: i32| from > v + half || from + side < v - half;
                assert!(apart(x, at.x) && apart(y, at.y), "{x}, {y}");
                assert!(at.x >= 0 && at.y >= 0 && at.x + side <= 1920 && at.y + side <= 1080, "{x}, {y}");
            }
        }
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn the_loupe_shows_the_chosen_pixel_in_the_middle_and_nothing_at_the_corners() {
        let mut pixels = vec![[255, 255, 255]; ACROSS * ACROSS];
        pixels[ACROSS * ACROSS / 2] = [0xE6, 0x2B, 0x21];
        for cell in [12, 18, 24] {
            let (side, picture) = (side(cell), draw(&pixels, cell));
            assert_eq!(picture.len(), side * side);
            assert_eq!(picture[side / 2 * side + side / 2], 0xFFE6_2B21);
            // Two pixels to the left, what is there.
            assert_eq!(picture[side / 2 * side + side / 2 - 2 * cell], 0xFFFF_FFFF);
            // The ring has the chosen colour too.
            assert_eq!(picture[side / 2 * side + side / 2 - ACROSS * cell / 2 - cell / 3], 0xFFE6_2B21);
            assert_eq!((picture[0], picture[side * side - 1]), (0, 0));
        }
    }
}
