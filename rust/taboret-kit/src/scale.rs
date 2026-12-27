//! Shades from one colour, numbered as CSS frameworks do, and the ways to sort a palette.

use serde::{Deserialize, Serialize};

use crate::{Colour, Swatch, text};

const STEPS: [(u16, f64); 10] = [
    (50, 0.975),
    (100, 0.945),
    (200, 0.89),
    (300, 0.81),
    (400, 0.72),
    (500, 0.64),
    (600, 0.56),
    (700, 0.48),
    (800, 0.40),
    (900, 0.32),
];

/// The base colour itself takes the step it is nearest to.
pub fn make(base: Colour) -> Vec<Swatch> {
    let ok = base.oklch();
    let gap = |i: &usize| (STEPS[*i].1 - ok.lightness).abs();
    let home = (0..STEPS.len()).min_by(|a, b| gap(a).total_cmp(&gap(b))).unwrap_or(0);
    let shade = |(i, &(name, lightness)): (usize, &(u16, f64))| {
        // Near white there is little room for colour: full chroma would be clipped and shift the hue.
        let room = ((1.0 - lightness) / (1.0 - ok.lightness).max(0.15)).min(1.0);
        let colour = if i == home { base } else { Colour::from_oklch(lightness, ok.chroma * room, ok.hue) };
        Swatch::new(&name.to_string(), colour)
    };
    STEPS.iter().enumerate().map(shade).collect()
}

/// How a palette is shown. The saved order is never changed.
#[derive(Clone, Copy, Debug, PartialEq, Serialize, Deserialize)]
#[serde(rename_all = "lowercase")]
pub enum Sort {
    Manual,
    Hue,
    Lightness,
    Name,
}

impl Sort {
    pub fn apply(self, swatches: &[Swatch]) -> Vec<Swatch> {
        let mut sorted = swatches.to_vec();
        // Greys have no hue: they go last, instead of mixing in with the reds.
        let hue = |c: Colour| {
            let ok = c.oklch();
            if ok.chroma < 0.02 { 1000.0 - ok.lightness } else { ok.hue }
        };
        match self {
            Self::Manual => {}
            Self::Hue => sorted.sort_by(|a, b| hue(a.colour).total_cmp(&hue(b.colour))),
            Self::Lightness => {
                sorted.sort_by(|a, b| b.colour.oklch().lightness.total_cmp(&a.colour.oklch().lightness))
            }
            Self::Name => sorted.sort_by_cached_key(|s| text::natural_key(&s.name)),
        }
        sorted
    }
}
