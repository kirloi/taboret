use serde::{Deserialize, Serialize};

use crate::Colour;

/// A colour as the board edits it. It remembers its hue and saturation in greys, black and
/// white, where a `Colour` has none, so a slider never jumps back to zero.
#[derive(Clone, Copy, Debug, PartialEq, Serialize, Deserialize)]
#[serde(from = "Raw")]
pub struct Hsl {
    /// Degrees, 0 to 360.
    pub hue: f64,
    /// 0 to 1, as the lightness.
    pub saturation: f64,
    pub lightness: f64,
}

#[derive(Deserialize)]
struct Raw {
    hue: f64,
    saturation: f64,
    lightness: f64,
}

impl From<Raw> for Hsl {
    fn from(v: Raw) -> Self {
        Self::new(v.hue, v.saturation, v.lightness)
    }
}

fn clamp(v: f64, top: f64) -> f64 {
    if v.is_finite() { v.clamp(0.0, top) } else { 0.0 }
}

impl Hsl {
    pub fn new(hue: f64, saturation: f64, lightness: f64) -> Self {
        Self { hue: clamp(hue, 360.0), saturation: clamp(saturation, 1.0), lightness: clamp(lightness, 1.0) }
    }

    /// `old` supplies what the colour itself can't say.
    pub fn from_colour(colour: Colour, old: Option<Self>) -> Self {
        let (hue, saturation, lightness) = colour.hsl();
        let is_end = lightness <= 0.0 || lightness >= 1.0;
        Self::new(
            if saturation == 0.0 { old.map_or(0.0, |o| o.hue) } else { hue },
            if is_end { old.map_or(0.0, |o| o.saturation) } else { saturation },
            lightness,
        )
    }

    /// From the board's square: saturation across, brightness up.
    pub fn from_square(hue: f64, across: f64, up: f64, old: Option<Self>) -> Self {
        let (across, up) = (clamp(across, 1.0), clamp(up, 1.0));
        let lightness = up * (1.0 - across / 2.0);
        let room = lightness.min(1.0 - lightness);
        // At black the limit is used, so the marker stays under the pointer; at white nothing says.
        let saturation = if room > 0.0 {
            (up - lightness) / room
        } else if up == 0.0 {
            across / (2.0 - across)
        } else {
            old.map_or(0.0, |o| o.saturation)
        };
        Self::new(hue, saturation, lightness)
    }

    /// HSV's saturation and value: where the colour sits in the square.
    pub fn square(self) -> (f64, f64) {
        let Self { saturation, lightness, .. } = self;
        let up = lightness + saturation * lightness.min(1.0 - lightness);
        let across =
            if up > 0.0 { 2.0 * (1.0 - lightness / up) } else { 2.0 * saturation / (1.0 + saturation) };
        (across, up)
    }

    pub fn colour(self) -> Colour {
        let chroma = (1.0 - (2.0 * self.lightness - 1.0).abs()) * self.saturation;
        let sector = (self.hue / 60.0) % 6.0;
        let x = chroma * (1.0 - (sector % 2.0 - 1.0).abs());
        let low = self.lightness - chroma / 2.0;
        let (r, g, b) = match sector as u8 {
            0 => (chroma, x, 0.0),
            1 => (x, chroma, 0.0),
            2 => (0.0, chroma, x),
            3 => (0.0, x, chroma),
            4 => (x, 0.0, chroma),
            _ => (chroma, 0.0, x),
        };
        Colour::new(r + low, g + low, b + low)
    }

    /// The colours along each slider, while the other two values stay. Hues are shown pure.
    pub fn stops(self) -> [Vec<Colour>; 3] {
        let Self { hue, saturation, lightness } = self;
        [
            (0..=6).map(|i| Self::new(f64::from(i) * 60.0, 1.0, 0.5).colour()).collect(),
            [0.0, 1.0].map(|s| Self::new(hue, s, lightness).colour()).into(),
            [0.0, 0.25, 0.5, 0.75, 1.0].map(|l| Self::new(hue, saturation, l).colour()).into(),
        ]
    }
}

/// How the board shows a colour, and reads it back when it is typed.
#[derive(Clone, Copy, Debug, PartialEq, Serialize, Deserialize)]
#[serde(rename_all = "UPPERCASE")]
pub enum BoardField {
    Hex,
    Rgb,
    Cmyk,
    Hsv,
    Hsl,
}

impl BoardField {
    pub const ALL: [Self; 5] = [Self::Hex, Self::Rgb, Self::Cmyk, Self::Hsv, Self::Hsl];

    pub fn string(self, value: Hsl) -> String {
        let percent = |v: f64| (v * 100.0).round() as i64;
        let (colour, hue) = (value.colour(), value.hue.round() as i64);
        match self {
            Self::Hex => format!("#{}", colour.hex()),
            Self::Rgb => {
                let [r, g, b] = colour.bytes();
                format!("{r}, {g}, {b}")
            }
            // Plain arithmetic, as in web tools. A printer's profile gives other numbers.
            Self::Cmyk => {
                let top = colour.red.max(colour.green).max(colour.blue);
                let ink = |v: f64| if top > 0.0 { percent((top - v) / top) } else { 0 };
                let k = percent(1.0 - top);
                format!("{}, {}, {}, {k}", ink(colour.red), ink(colour.green), ink(colour.blue))
            }
            Self::Hsv => {
                let (across, up) = value.square();
                format!("{hue}°, {}, {}", percent(across), percent(up))
            }
            Self::Hsl => format!("{hue}°, {}, {}", percent(value.saturation), percent(value.lightness)),
        }
    }

    /// None when it isn't a colour. Signs such as °, % and commas are ignored.
    pub fn read(self, text: &str, old: Hsl) -> Option<Hsl> {
        if self == Self::Hex {
            return Colour::from_hex(text).map(|c| Hsl::from_colour(c, Some(old)));
        }
        let n: Vec<f64> =
            text.split(|c: char| !(c.is_ascii_digit() || c == '.')).filter_map(|p| p.parse().ok()).collect();
        Some(match (self, n.as_slice()) {
            (Self::Rgb, &[r, g, b]) => {
                Hsl::from_colour(Colour::new(r / 255.0, g / 255.0, b / 255.0), Some(old))
            }
            (Self::Cmyk, &[c, m, y, k]) => {
                let light = |ink: f64| (1.0 - ink / 100.0) * (1.0 - k / 100.0);
                Hsl::from_colour(Colour::new(light(c), light(m), light(y)), Some(old))
            }
            (Self::Hsv, &[h, s, v]) => Hsl::from_square(h, s / 100.0, v / 100.0, Some(old)),
            (Self::Hsl, &[h, s, l]) => Hsl::new(h, s / 100.0, l / 100.0),
            _ => return None,
        })
    }
}
