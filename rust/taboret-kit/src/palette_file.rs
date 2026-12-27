//! Reading and writing palettes in the formats design tools and stylesheets use. The Mac's
//! own colour lists (.clr) are left out: only macOS can read and write them.

use std::collections::HashSet;
use std::path::Path;
use std::sync::LazyLock;

use regex::Regex;
use serde::{Deserialize, Serialize};

use crate::{Colour, Palette, Swatch, ase, text};

#[derive(Clone, Copy, Debug, PartialEq, Serialize, Deserialize)]
#[serde(rename_all = "lowercase")]
pub enum PaletteFile {
    Ase,
    Gpl,
    Json,
    Css,
    Scss,
}

#[derive(Debug, thiserror::Error)]
#[error("{0}")]
pub struct Unreadable(pub String);

impl From<std::io::Error> for Unreadable {
    fn from(error: std::io::Error) -> Self {
        Self(error.to_string())
    }
}

#[derive(Serialize, Deserialize)]
struct JsonFile {
    colours: Vec<Entry>,
    name: String,
}

#[derive(Serialize, Deserialize)]
struct Entry {
    hex: String,
    name: String,
}

impl PaletteFile {
    pub const ALL: [Self; 5] = [Self::Ase, Self::Gpl, Self::Json, Self::Css, Self::Scss];

    pub fn extension(self) -> &'static str {
        match self {
            Self::Ase => "ase",
            Self::Gpl => "gpl",
            Self::Json => "json",
            Self::Css => "css",
            Self::Scss => "scss",
        }
    }

    pub fn name(self) -> &'static str {
        match self {
            Self::Ase => "Adobe Swatch Exchange (.ase)",
            Self::Gpl => "GIMP palette (.gpl)",
            Self::Json => "JSON",
            Self::Css => "CSS variables",
            Self::Scss => "SCSS variables",
        }
    }

    pub fn data(self, palette: &Palette) -> Vec<u8> {
        match self {
            Self::Ase => ase::data(palette),
            Self::Json => {
                let entry = |s: &Swatch| Entry { hex: format!("#{}", s.colour.hex()), name: s.name.clone() };
                let colours = palette.swatches.iter().map(entry).collect();
                let file = JsonFile { colours, name: palette.name.clone() };
                serde_json::to_vec_pretty(&file).unwrap_or_default()
            }
            Self::Gpl => {
                let mut out = format!("GIMP Palette\nName: {}\n#\n", one_line(&palette.name));
                for s in &palette.swatches {
                    let [r, g, b] = s.colour.bytes();
                    out += &format!("{r:3} {g:3} {b:3}\t{}\n", one_line(&s.name));
                }
                out.into_bytes()
            }
            Self::Css | Self::Scss => {
                let mut used = HashSet::new();
                let mut out = String::from(if self == Self::Css { ":root {\n" } else { "" });
                for s in &palette.swatches {
                    let hex = s.colour.hex();
                    let name = unique(&slug(if s.name.is_empty() { &hex } else { &s.name }), &mut used);
                    out += &match self {
                        Self::Css => format!("  --{name}: #{hex};\n"),
                        _ => format!("${name}: #{hex};\n"),
                    };
                }
                if self == Self::Css {
                    out += "}\n";
                }
                out.into_bytes()
            }
        }
    }
}

pub fn read(path: &Path) -> Result<Palette, Unreadable> {
    let part = |p: Option<&std::ffi::OsStr>| p.unwrap_or_default().to_string_lossy().into_owned();
    let (title, ext) = (part(path.file_stem()), part(path.extension()).to_lowercase());
    let Some(kind) = PaletteFile::ALL.into_iter().find(|k| k.extension() == ext) else {
        return Err(Unreadable("Taboret reads ASE, GPL, JSON, CSS and SCSS files.".into()));
    };
    let data = std::fs::read(path)?;
    let text = || String::from_utf8_lossy(&data);
    let palette = match kind {
        PaletteFile::Ase => ase::read(&data, &title)?,
        PaletteFile::Json => {
            let file: JsonFile = serde_json::from_slice(&data)
                .map_err(|_| Unreadable("This JSON file isn't a Taboret palette.".into()))?;
            let swatch = |e: &Entry| Colour::from_hex(&e.hex).map(|c| Swatch::new(&e.name, c));
            Palette::new(&file.name, file.colours.iter().filter_map(swatch).collect())
        }
        PaletteFile::Gpl => read_gpl(&text(), &title),
        PaletteFile::Css | PaletteFile::Scss => read_variables(&text(), &title),
    };
    if palette.swatches.is_empty() {
        return Err(Unreadable("No colours were found in this file.".into()));
    }
    Ok(palette)
}

fn unique(base: &str, used: &mut HashSet<String>) -> String {
    let mut name = base.to_string();
    let mut n = 2;
    while !used.insert(name.clone()) {
        name = format!("{base}-{n}");
        n += 1;
    }
    name
}

fn one_line(text: &str) -> String {
    text.split(['\r', '\n', '\u{85}', '\u{2028}', '\u{2029}']).collect::<Vec<_>>().join(" ")
}

/// A name safe in CSS and SCSS: letters, digits and hyphens.
pub fn slug(name: &str) -> String {
    let joined = text::hyphenated(name);
    match joined.chars().next() {
        None => "colour".into(),
        // SCSS names can't start with a digit.
        Some(first) if first.is_ascii_digit() => format!("colour-{joined}"),
        Some(_) => joined,
    }
}

fn read_gpl(text: &str, name: &str) -> Palette {
    let mut palette = Palette::new(name, Vec::new());
    for line in text.lines() {
        if let Some(name) = line.strip_prefix("Name:") {
            palette.name = name.trim().into();
            continue;
        }
        let mut rest = line;
        let mut channel = || -> Option<f64> {
            let start = rest.trim_start_matches([' ', '\t']);
            let end = start.find([' ', '\t']).unwrap_or(start.len());
            rest = &start[end..];
            start[..end].parse::<i64>().ok().map(|n| n as f64 / 255.0)
        };
        let (Some(r), Some(g), Some(b)) = (channel(), channel(), channel()) else { continue };
        let (colour, title) = (Colour::new(r, g, b), rest.trim());
        let hex = colour.hex();
        palette.swatches.push(Swatch::new(if title.is_empty() { &hex } else { title }, colour));
    }
    palette
}

/// `--name: #hex;` and `$name: #hex;`. Other values are skipped.
fn read_variables(text: &str, name: &str) -> Palette {
    static PATTERN: LazyLock<Regex> = LazyLock::new(|| {
        Regex::new(r"(?:--|\$)([A-Za-z0-9_-]+)\s*:\s*#([0-9A-Fa-f]+)").expect("a pattern that is tested")
    });
    // A value of any other length isn't an opaque colour, and `from_hex` refuses it.
    let swatch = |m: regex::Captures| Colour::from_hex(&m[2]).map(|c| Swatch::new(&m[1], c));
    Palette::new(name, PATTERN.captures_iter(text).filter_map(swatch).collect())
}
