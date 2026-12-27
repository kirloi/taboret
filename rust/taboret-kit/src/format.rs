use serde::{Deserialize, Serialize};

use crate::Colour;

/// How a colour is written when copied: a name and a template with `{placeholders}`.
#[derive(Clone, Debug, PartialEq, Serialize, Deserialize)]
pub struct ColourFormat {
    pub id: String,
    pub name: String,
    pub template: String,
}

pub const PLACEHOLDERS: &str =
    "{HEX} {hex} {r} {g} {b} (0–255), {rf} {gf} {bf} (0–1), {h} {s} {l} (HSL), {L} {C} {H} (OKLCH)";

impl ColourFormat {
    pub fn new(name: &str, template: &str) -> Self {
        Self { id: crate::new_id(), name: name.into(), template: template.into() }
    }

    pub fn built_in() -> Vec<Self> {
        [
            ("hex", "Hex", "#{HEX}"),
            ("hex-lower", "Hex, lower case", "#{hex}"),
            ("rgb", "CSS rgb()", "rgb({r} {g} {b})"),
            ("hsl", "CSS hsl()", "hsl({h} {s}% {l}%)"),
            ("oklch", "CSS oklch()", "oklch({L}% {C} {H})"),
            ("swiftui", "SwiftUI", "Color(red: {rf}, green: {gf}, blue: {bf})"),
            ("appkit", "AppKit", "NSColor(srgbRed: {rf}, green: {gf}, blue: {bf}, alpha: 1)"),
        ]
        .map(|(id, name, template)| Self { id: id.into(), name: name.into(), template: template.into() })
        .into()
    }

    pub fn string(&self, colour: Colour) -> String {
        let ([r, g, b], (h, s, l), ok) = (colour.bytes(), colour.hsl(), colour.oklch());
        let hex = colour.hex();
        let values = [
            ("HEX", hex.clone()),
            ("hex", hex.to_lowercase()),
            ("r", r.to_string()),
            ("g", g.to_string()),
            ("b", b.to_string()),
            ("rf", format!("{:.3}", colour.red)),
            ("gf", format!("{:.3}", colour.green)),
            ("bf", format!("{:.3}", colour.blue)),
            ("h", format!("{h:.0}")),
            ("s", format!("{:.0}", s * 100.0)),
            ("l", format!("{:.0}", l * 100.0)),
            ("L", format!("{:.1}", ok.lightness * 100.0)),
            ("C", format!("{:.3}", ok.chroma)),
            ("H", format!("{:.1}", ok.hue)),
        ];
        values.iter().fold(self.template.clone(), |t, (key, value)| t.replace(&format!("{{{key}}}"), value))
    }
}
