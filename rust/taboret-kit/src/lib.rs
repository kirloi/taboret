//! Taboret's engine for Windows and Linux: what `Sources/TaboretKit` is on the Mac. The two
//! give the same answers, and the tests are the Mac's.

pub mod ase;
pub mod clip;
pub mod colour;
pub mod contrast;
pub mod format;
pub mod hsl;
pub mod library;
pub mod names;
pub mod palette_file;
pub mod picture;
pub mod rename;
pub mod saved_file;
pub mod scale;
pub mod shortcuts;
pub mod text;
pub mod update_check;
pub mod update_install;
pub mod vision;
pub mod window_zone;

pub use colour::Colour;
pub use format::ColourFormat;
pub use hsl::Hsl;
pub use library::{Library, Palette, Swatch};

/// Seconds since 2001, which is how the Mac's files write a date.
pub fn now() -> f64 {
    let since_1970 = std::time::SystemTime::now().duration_since(std::time::UNIX_EPOCH);
    since_1970.map_or(0.0, |d| d.as_secs_f64()) - 978_307_200.0
}

/// An identifier written as the Mac writes it, in capitals.
pub fn new_id() -> String {
    uuid::Uuid::new_v4().to_string().to_uppercase()
}
