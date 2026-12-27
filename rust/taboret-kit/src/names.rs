//! A readable name for a colour, from the 48 crayons the Mac's own colour window has.

use crate::Colour;
use crate::colour::distance;

const CRAYONS: [(&str, u32); 48] = [
    ("Licorice", 0x000000),
    ("Lead", 0x191919),
    ("Tungsten", 0x333333),
    ("Iron", 0x4C4C4C),
    ("Steel", 0x666666),
    ("Tin", 0x7F7F7F),
    ("Nickel", 0x808080),
    ("Aluminum", 0x999999),
    ("Magnesium", 0xB3B3B3),
    ("Silver", 0xCCCCCC),
    ("Mercury", 0xE6E6E6),
    ("Snow", 0xFFFFFF),
    ("Cayenne", 0x800000),
    ("Mocha", 0x804000),
    ("Asparagus", 0x808000),
    ("Fern", 0x408000),
    ("Clover", 0x008000),
    ("Moss", 0x008040),
    ("Teal", 0x008080),
    ("Ocean", 0x004080),
    ("Midnight", 0x000080),
    ("Eggplant", 0x400080),
    ("Plum", 0x800080),
    ("Maroon", 0x800040),
    ("Maraschino", 0xFF0000),
    ("Tangerine", 0xFF8000),
    ("Lemon", 0xFFFF00),
    ("Lime", 0x80FF00),
    ("Spring", 0x00FF00),
    ("Sea Foam", 0x00FF80),
    ("Turquoise", 0x00FFFF),
    ("Aqua", 0x0080FF),
    ("Blueberry", 0x0000FF),
    ("Grape", 0x8000FF),
    ("Magenta", 0xFF00FF),
    ("Strawberry", 0xFF0080),
    ("Salmon", 0xFF6666),
    ("Cantaloupe", 0xFFCC66),
    ("Banana", 0xFFFF66),
    ("Honeydew", 0xCCFF66),
    ("Flora", 0x66FF66),
    ("Spindrift", 0x66FFCC),
    ("Ice", 0x66FFFF),
    ("Sky", 0x66CCFF),
    ("Orchid", 0x6666FF),
    ("Lavender", 0xCC66FF),
    ("Bubblegum", 0xFF66FF),
    ("Carnation", 0xFF6FCF),
];

/// The nearest crayon in OKLab, which is close to how different colours look.
pub fn name(colour: Colour) -> &'static str {
    let wanted = colour.lab();
    let gap =
        |hex: u32| distance(Colour::from_bytes((hex >> 16) as u8, (hex >> 8) as u8, hex as u8).lab(), wanted);
    CRAYONS.iter().min_by(|a, b| gap(a.1).total_cmp(&gap(b.1))).map_or("Colour", |c| c.0)
}
