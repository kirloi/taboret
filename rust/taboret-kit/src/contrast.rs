//! WCAG 2.1 contrast between text and background.

use crate::Colour;

/// Large text at AA and interface parts, then AA, then AAA.
pub const LARGE: f64 = 3.0;
pub const AA: f64 = 4.5;
pub const AAA: f64 = 7.0;

pub fn luminance(c: Colour) -> f64 {
    0.2126 * Colour::linear(c.red) + 0.7152 * Colour::linear(c.green) + 0.0722 * Colour::linear(c.blue)
}

/// 1 to 21, the same whichever colour is given first.
pub fn ratio(a: Colour, b: Colour) -> f64 {
    let (x, y) = (luminance(a), luminance(b));
    (x.max(y) + 0.05) / (x.min(y) + 0.05)
}

/// Truncated, never rounded up: 4.499 must not read as 4.50 and fail.
pub fn shown(ratio: f64) -> String {
    format!("{:.2}", (ratio * 100.0).floor() / 100.0)
}

pub fn grade(ratio: f64) -> &'static str {
    match ratio {
        r if r >= AAA => "AAA",
        r if r >= AA => "AA",
        r if r >= LARGE => "AA Large",
        _ => "Fail",
    }
}

pub fn meaning(ratio: f64) -> &'static str {
    match ratio {
        r if r >= AAA => "Enhanced contrast: 7 or more. Good for any text.",
        r if r >= AA => "Good for body text: 4.5 or more. AAA asks for 7.",
        r if r >= LARGE => "Only for text of 24 px or more, and for icons.",
        _ => "Under 3. Too close to read at any size.",
    }
}

/// The nearest colour to `text`, changing only its OKLCH lightness, that reaches `level` on
/// `background`. None when neither towards black nor towards white gets there.
pub fn fix(text: Colour, background: Colour, level: f64) -> Option<Colour> {
    if ratio(text, background) >= level {
        return Some(text);
    }
    let start = text.oklch();
    let mut best: Option<(f64, Colour)> = None;
    // Walks away from the current lightness both ways, in steps too small to see.
    for direction in [-1.0, 1.0] {
        let mut distance = 0.0;
        while distance <= 1.0 {
            distance += 0.002;
            let lightness = (start.lightness + direction * distance).clamp(0.0, 1.0);
            // Judges the 8-bit colour that will actually be copied.
            let [r, g, b] = Colour::from_oklch(lightness, start.chroma, start.hue).bytes();
            let rounded = Colour::from_bytes(r, g, b);
            if ratio(rounded, background) < level {
                continue;
            }
            if best.is_none_or(|(d, _)| distance < d) {
                best = Some((distance, rounded));
            }
            break;
        }
    }
    // Clipped chroma can stop short of pure black or white.
    let ends = [Colour::BLACK, Colour::WHITE];
    best.map(|(_, colour)| colour).or_else(|| ends.into_iter().find(|c| ratio(*c, background) >= level))
}
