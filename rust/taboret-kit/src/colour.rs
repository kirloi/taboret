use serde::{Deserialize, Serialize};

/// An opaque sRGB colour. Channels are 0 to 1.
/// sRGB only, so a colour means the same in every file format written here.
#[derive(Clone, Copy, Debug, PartialEq, Serialize, Deserialize)]
#[serde(from = "Channels")]
pub struct Colour {
    pub red: f64,
    pub green: f64,
    pub blue: f64,
}

/// What a file holds, before it is known to be a colour.
#[derive(Deserialize)]
struct Channels {
    red: f64,
    green: f64,
    blue: f64,
}

impl From<Channels> for Colour {
    fn from(c: Channels) -> Self {
        Self::new(c.red, c.green, c.blue)
    }
}

#[derive(Clone, Copy, Debug, PartialEq)]
pub struct Oklch {
    pub lightness: f64,
    pub chroma: f64,
    /// Degrees.
    pub hue: f64,
}

impl Colour {
    pub const WHITE: Self = Self { red: 1.0, green: 1.0, blue: 1.0 };
    pub const BLACK: Self = Self { red: 0.0, green: 0.0, blue: 0.0 };

    /// Hand-edited files can fall outside sRGB, or not be numbers.
    pub fn new(red: f64, green: f64, blue: f64) -> Self {
        let clamp = |v: f64| if v.is_finite() { v.clamp(0.0, 1.0) } else { 0.0 };
        Self { red: clamp(red), green: clamp(green), blue: clamp(blue) }
    }

    pub fn from_bytes(red: u8, green: u8, blue: u8) -> Self {
        Self::new(f64::from(red) / 255.0, f64::from(green) / 255.0, f64::from(blue) / 255.0)
    }

    /// Reads `#RGB` or `#RRGGBB`, with or without `#`.
    pub fn from_hex(hex: &str) -> Option<Self> {
        let digits = hex.trim();
        let digits = digits.strip_prefix('#').unwrap_or(digits);
        if !digits.bytes().all(|b| b.is_ascii_hexdigit()) {
            return None;
        }
        let digits: String = match digits.len() {
            3 => digits.chars().flat_map(|c| [c, c]).collect(),
            6 => digits.to_string(),
            _ => return None,
        };
        let value = u32::from_str_radix(&digits, 16).ok()?;
        Some(Self::from_bytes((value >> 16) as u8, (value >> 8) as u8, value as u8))
    }

    pub fn bytes(self) -> [u8; 3] {
        [self.red, self.green, self.blue].map(|v| (v * 255.0).round() as u8)
    }

    /// Upper case, without `#`.
    pub fn hex(self) -> String {
        let [r, g, b] = self.bytes();
        format!("{r:02X}{g:02X}{b:02X}")
    }

    /// Hue in degrees, saturation and lightness 0 to 1.
    pub fn hsl(self) -> (f64, f64, f64) {
        let Self { red, green, blue } = self;
        let (high, low) = (red.max(green).max(blue), red.min(green).min(blue));
        let (lightness, delta) = ((high + low) / 2.0, high - low);
        if delta <= 0.0 {
            return (0.0, 0.0, lightness);
        }
        let saturation = delta / (1.0 - (2.0 * lightness - 1.0).abs());
        let sector = if high == red {
            (green - blue) / delta
        } else if high == green {
            (blue - red) / delta + 2.0
        } else {
            (red - green) / delta + 4.0
        };
        let hue = sector * 60.0;
        (if hue < 0.0 { hue + 360.0 } else { hue }, saturation.min(1.0), lightness)
    }

    pub(crate) fn linear(v: f64) -> f64 {
        if v <= 0.04045 { v / 12.92 } else { ((v + 0.055) / 1.055).powf(2.4) }
    }

    pub(crate) fn encoded(v: f64) -> f64 {
        if v <= 0.0031308 { v * 12.92 } else { 1.055 * v.powf(1.0 / 2.4) - 0.055 }
    }

    /// Björn Ottosson's OKLab matrices.
    pub fn oklch(self) -> Oklch {
        let (r, g, b) = (Self::linear(self.red), Self::linear(self.green), Self::linear(self.blue));
        let l = (0.4122214708 * r + 0.5363325363 * g + 0.0514459929 * b).cbrt();
        let m = (0.2119034982 * r + 0.6806995451 * g + 0.1073969566 * b).cbrt();
        let s = (0.0883024619 * r + 0.2817188376 * g + 0.6299787005 * b).cbrt();
        let lightness = 0.2104542553 * l + 0.7936177850 * m - 0.0040720468 * s;
        let a = 1.9779984951 * l - 2.4285922050 * m + 0.4505937099 * s;
        let bb = 0.0259040371 * l + 0.7827717662 * m - 0.8086757660 * s;
        let chroma = a.hypot(bb);
        let hue = bb.atan2(a).to_degrees();
        let hue = if hue < 0.0 { hue + 360.0 } else { hue };
        // Greys have no hue; without this they show a meaningless angle.
        Oklch { lightness, chroma, hue: if chroma < 0.0005 { 0.0 } else { hue } }
    }

    /// Colours outside sRGB are clipped.
    pub fn from_oklch(lightness: f64, chroma: f64, hue: f64) -> Self {
        let (sin, cos) = hue.to_radians().sin_cos();
        let (a, b) = (chroma * cos, chroma * sin);
        let l = (lightness + 0.3963377774 * a + 0.2158037573 * b).powi(3);
        let m = (lightness - 0.1055613458 * a - 0.0638541728 * b).powi(3);
        let s = (lightness - 0.0894841775 * a - 1.2914855480 * b).powi(3);
        Self::new(
            Self::encoded(4.0767416621 * l - 3.3077115913 * m + 0.2309699292 * s),
            Self::encoded(-1.2684380046 * l + 2.6097574011 * m - 0.3413193965 * s),
            Self::encoded(-0.0041960863 * l - 0.7034186147 * m + 1.7076147010 * s),
        )
    }

    /// OKLab, where distance is close to how different colours look.
    pub(crate) fn lab(self) -> [f64; 3] {
        let ok = self.oklch();
        let (sin, cos) = ok.hue.to_radians().sin_cos();
        [ok.lightness, ok.chroma * cos, ok.chroma * sin]
    }
}

pub(crate) fn distance(a: [f64; 3], b: [f64; 3]) -> f64 {
    (0..3).map(|i| (a[i] - b[i]).powi(2)).sum()
}
