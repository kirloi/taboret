use std::fs;
use std::path::PathBuf;

use taboret_kit::contrast::{self, AA, AAA, LARGE};
use taboret_kit::hsl::BoardField;
use taboret_kit::palette_file::PaletteFile;
use taboret_kit::scale::{self, Sort};
use taboret_kit::vision::Vision;
use taboret_kit::{Colour, ColourFormat, Hsl, Library, Palette, Swatch, ase, palette_file, picture};

fn c(hex: &str) -> Colour {
    Colour::from_hex(hex).unwrap()
}

fn folder() -> PathBuf {
    let folder = std::env::temp_dir().join(format!("taboret-test-{}", taboret_kit::new_id()));
    fs::create_dir_all(&folder).unwrap();
    folder
}

#[test]
fn grades_never_round_up() {
    let grades = [21.0, 7.0, 6.999, 4.5, 4.499, 3.0, 2.999].map(contrast::grade);
    assert_eq!(grades, ["AAA", "AAA", "AA", "AA", "AA Large", "AA Large", "Fail"]);
    assert_eq!([4.499, 6.999, 21.0].map(contrast::shown), ["4.49", "6.99", "21.00"]);
}

#[test]
fn reads_and_writes_hex() {
    assert_eq!(c("#E62B21").hex(), "E62B21");
    assert_eq!(c("#abc").hex(), "AABBCC");
    for bad in ["", "#12", "#GGGGGG", "#1234567", "+12345", "é1234"] {
        assert_eq!(Colour::from_hex(bad), None, "{bad}");
    }
}

#[test]
fn clamps_what_is_outside() {
    assert_eq!(Colour::new(f64::NAN, 2.0, -1.0).bytes(), [0, 255, 0]);
    let read: Colour = serde_json::from_str(r#"{"red":7,"green":-2,"blue":0.5}"#).unwrap();
    assert_eq!(read, Colour::new(1.0, 0.0, 0.5));
}

#[test]
fn formats() {
    let all = ColourFormat::built_in();
    let text = |id: &str| all.iter().find(|f| f.id == id).unwrap().string(c("E62B21"));
    assert_eq!(text("hex"), "#E62B21");
    assert_eq!(text("rgb"), "rgb(230 43 33)");
    assert_eq!(text("hsl"), "hsl(3 80% 52%)");
    assert_eq!(ColourFormat::new("x", "{L} {C}").string(Colour::WHITE), "100.0 0.000");
}

#[test]
fn oklch_round_trips() {
    for hex in ["E62B21", "00FF00", "0000FF", "808080", "000000", "FFFFFF"] {
        let ok = c(hex).oklch();
        assert_eq!(Colour::from_oklch(ok.lightness, ok.chroma, ok.hue).hex(), hex);
    }
}

#[test]
fn contrast_is_measured_and_fixed() {
    assert!((contrast::ratio(Colour::BLACK, Colour::WHITE) - 21.0).abs() < 0.001);
    assert_eq!(contrast::ratio(Colour::WHITE, Colour::WHITE), 1.0);
    for level in [LARGE, AA, AAA] {
        for background in ["FFFFFF", "000000", "F2F2F2", "E62B21", "1B4D89"].map(c) {
            for text in ["E62B21", "FFFFFF", "000000", "888888"].map(c) {
                match contrast::fix(text, background, level) {
                    Some(fixed) => assert!(contrast::ratio(fixed, background) >= level),
                    // Only acceptable when not even black or white gets there.
                    None => assert!(
                        [Colour::BLACK, Colour::WHITE]
                            .iter()
                            .all(|end| contrast::ratio(*end, background) < level)
                    ),
                }
            }
        }
    }
}

#[test]
fn board_shows_known_values() {
    let v = Hsl::from_colour(c("FB542B"), None);
    let shown = BoardField::ALL.map(|f| f.string(v));
    assert_eq!(shown, ["#FB542B", "251, 84, 43", "0, 67, 83, 2", "12°, 83, 98", "12°, 96, 58"]);
}

#[test]
fn every_board_colour_comes_back() {
    for r in (0..=255).step_by(51) {
        for g in (0..=255).step_by(17) {
            for b in (0..=255).step_by(15) {
                let colour = Colour::from_bytes(r, g, b);
                let v = Hsl::from_colour(colour, None);
                assert_eq!(v.colour().hex(), colour.hex());
                let (across, up) = v.square();
                assert_eq!(Hsl::from_square(v.hue, across, up, None).colour().hex(), colour.hex());
            }
        }
    }
}

#[test]
fn grey_black_and_white_keep_the_hue() {
    let old = Some(Hsl::new(200.0, 0.5, 0.5));
    assert_eq!(Hsl::from_colour(c("808080"), old).hue, 200.0);
    assert_eq!(Hsl::from_colour(c("000000"), old), Hsl::new(200.0, 0.5, 0.0));
    // Dragged along the bottom of the square, the marker follows.
    assert!((Hsl::from_square(200.0, 0.7, 0.0, None).square().0 - 0.7).abs() < 1e-9);
}

#[test]
fn board_reads_what_is_typed() {
    let old = Hsl::new(10.0, 1.0, 0.5);
    let read = |field: BoardField, text: &str| field.read(text, old).map(|v| v.colour().hex());
    assert_eq!(read(BoardField::Rgb, "rgb(251 84 43)").as_deref(), Some("FB542B"));
    assert_eq!(read(BoardField::Hsl, "0, 100%, 50%").as_deref(), Some("FF0000"));
    assert_eq!(read(BoardField::Cmyk, "0 100 100 0").as_deref(), Some("FF0000"));
    assert_eq!(read(BoardField::Hsv, "120° 100 100").as_deref(), Some("00FF00"));
    assert_eq!(BoardField::Hsl.read("999, 500, 50", old).unwrap().saturation, 1.0);
    assert_eq!(read(BoardField::Rgb, "1, 2"), None);
    assert_eq!(read(BoardField::Hex, "nope"), None);
}

#[test]
fn sliders_show_what_they_would_give() {
    let value = Hsl::new(120.0, 0.5, 0.4);
    let [hues, saturations, lights] = value.stops();
    assert_eq!(hues.len(), 7);
    assert_eq!(saturations[1], Hsl::new(120.0, 1.0, 0.4).colour());
    assert_eq!(lights[4], Hsl::new(120.0, 0.5, 1.0).colour());
}

#[test]
fn scale_keeps_the_base_and_gets_darker() {
    for hex in ["E62B21", "609438", "1B4D89", "FFFFFF", "000000", "FFE600"] {
        let scale = scale::make(c(hex));
        assert_eq!(scale.len(), 10);
        assert!(scale.iter().any(|s| s.colour.hex() == hex));
        let light: Vec<f64> = scale.iter().map(|s| s.colour.oklch().lightness).collect();
        assert!(light.windows(2).all(|w| w[0] > w[1]), "{hex}: {light:?}");
    }
}

#[test]
fn vision_keeps_greys_and_merges_red_and_green() {
    for vision in Vision::ALL {
        assert_eq!(vision.see(Colour::WHITE).hex(), "FFFFFF");
        assert_eq!(vision.see(c("808080")).hex(), "808080");
    }
    let gap = |v: Vision| (v.see(c("C04040")).oklch().hue - v.see(c("508020")).oklch().hue).abs();
    assert!(gap(Vision::Deuteranopia) < gap(Vision::Normal));
}

#[test]
fn finds_the_colours_of_a_picture() {
    let blue = |x, _| image::Rgba(if x < 25 { [0, 0, 255, 255] } else { [255, 255, 255, 255] });
    let picture = image::RgbaImage::from_fn(100, 100, blue).into();
    let colours = picture::colours(&picture, 4).unwrap();
    assert_eq!(colours[0].hex(), "FFFFFF");
    assert!(colours.iter().any(|c| c.blue > 0.95 && c.red < 0.1));
    assert!(picture::colours(&image::RgbaImage::new(9, 9).into(), 4).is_none());
}

#[test]
fn app_format_wins_and_unknown_falls_back() {
    let mut library = Library { default_format: "rgb".into(), ..Library::default() };
    library.app_formats =
        [("code", "swiftui"), ("gone", "deleted")].map(|(a, f)| (a.into(), f.into())).into();
    assert_eq!(library.format_for(Some("code")).id, "swiftui");
    assert_eq!(library.format_for(Some("gone")).id, "rgb");
    assert_eq!(library.format_for(None).id, "rgb");
}

#[test]
fn history_has_no_repeats_and_a_limit() {
    let mut library = Library::default();
    (0..100).for_each(|i| library.remember(Colour::from_bytes(i, 0, 0)));
    let again = library.history[5];
    library.remember(again);
    assert_eq!(library.history.len(), Library::HISTORY_LIMIT);
    assert_eq!(library.history.iter().filter(|c| **c == again).count(), 1);
    assert_eq!(library.history[0], again);
}

#[test]
fn library_saves_and_keeps_an_unreadable_file() {
    let path = folder().join("library.json");
    let palettes = vec![Palette::new("Brand", vec![Swatch::new("Red", c("E62B21"))])];
    let library = Library { palettes, ..Library::default() };
    library.save(&path).unwrap();
    assert_eq!(Library::load(&path), (library, None));

    fs::write(&path, "not json").unwrap();
    let (fresh, aside) = Library::load(&path);
    assert_eq!(fresh, Library::default());
    assert_eq!(fs::read_to_string(aside.unwrap()).unwrap(), "not json");
}

#[test]
fn opens_a_library_from_the_mac() {
    let old = r##"{"appFormats":{},"customFormats":[],"defaultFormat":"hex","history":[{"red":1,"green":0,"blue":0}],"palettes":[{"id":"6F1C1D0E-0000-4000-8000-000000000001","name":"Old","swatches":[],"created":788000000.5}]}"##;
    let library: Library = serde_json::from_str(old).unwrap();
    assert_eq!(library.palettes[0].name, "Old");
    assert!(!library.palettes[0].is_locked());
}

#[test]
fn a_locked_palette_refuses_edits() {
    let mut library = Library::default();
    library.palettes.push(Palette::new("A", vec![Swatch::new("red", c("E62B21"))]));
    let id = library.palettes[0].id.clone();
    assert!(library.change(&id, |p| p.name = "B".into()));
    assert!(!library.change(&id, |_| {}));
    library.palettes[0].locked = Some(true);
    assert!(!library.change(&id, |p| p.swatches.clear()));
    let copy = library.palettes[0].duplicate();
    assert!(!copy.is_locked() && copy.id != id && copy.swatches[0].id != library.palettes[0].swatches[0].id);
    library.active_palette = Some(id.clone());
    library.delete(&id);
    assert_eq!(library, Library::default());
}

#[test]
fn palettes_round_trip() {
    let colours = [("red", "E62B21"), ("white", "FFFFFF"), ("red", "000000")];
    let palette = Palette::new("brand", colours.map(|(n, h)| Swatch::new(n, c(h))).into());
    let folder = folder();
    for kind in PaletteFile::ALL {
        let path = folder.join(format!("brand.{}", kind.extension()));
        fs::write(&path, kind.data(&palette)).unwrap();
        let back = palette_file::read(&path).unwrap();
        let hex: Vec<_> = back.swatches.iter().map(|s| s.colour.hex()).collect();
        assert_eq!(hex, ["E62B21", "FFFFFF", "000000"], "{kind:?}");
        assert_eq!(back.name, "brand");
    }
}

#[test]
fn refuses_damaged_files() {
    let good = ase::data(&Palette::new("x", vec![Swatch::new("red", c("E62B21"))]));
    assert!(ase::read(&good, "x").is_ok());
    for length in 0..good.len() {
        assert!(ase::read(&good[..length], "x").is_err());
    }
    let path = folder().join("empty.css");
    fs::write(&path, "body { margin: 0 } :root { --see-through: #11223344; }").unwrap();
    assert!(palette_file::read(&path).is_err());
}

#[test]
fn variable_names_are_safe() {
    let slugs = ["Azul Céu 2", "500", "···"].map(palette_file::slug);
    assert_eq!(slugs, ["azul-ceu-2", "colour-500", "colour"]);
}

#[test]
fn sorting_puts_greys_last_and_names_in_order() {
    let named = |names: &[&str]| -> Vec<Swatch> {
        names.iter().map(|h| Swatch::new(h, Colour::from_hex(h).unwrap_or(Colour::WHITE))).collect()
    };
    let order = |sort: Sort, names: &[&str]| -> Vec<String> {
        sort.apply(&named(names)).into_iter().map(|s| s.name).collect()
    };
    let colours = ["FFFFFF", "E62B21", "1B4D89", "000000"];
    assert_eq!(order(Sort::Hue, &colours), ["E62B21", "1B4D89", "FFFFFF", "000000"]);
    assert_eq!(order(Sort::Lightness, &colours)[0], "FFFFFF");
    assert_eq!(order(Sort::Manual, &colours), colours);
    assert_eq!(
        order(Sort::Name, &["Red 10", "red 2", "Âmbar", "Blue"]),
        ["Âmbar", "Blue", "red 2", "Red 10"]
    );
}

#[test]
fn names_come_from_the_crayons() {
    let names = ["FF0000", "FFFFFF", "004080", "E62B21"].map(|h| taboret_kit::names::name(c(h)));
    assert_eq!(names, ["Maraschino", "Snow", "Ocean", "Maraschino"]);
}
