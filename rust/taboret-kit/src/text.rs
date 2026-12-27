//! Comparing words the way people do.

use unicode_normalization::{UnicodeNormalization, char::is_combining_mark};

/// Lower case and without accents.
pub fn fold(text: &str) -> String {
    text.nfd().filter(|c| !is_combining_mark(*c)).flat_map(char::to_lowercase).collect()
}

/// Letters and digits in lower case, with one hyphen between words.
pub fn hyphenated(text: &str) -> String {
    let plain = fold(text);
    let words = plain.split(|c: char| !c.is_ascii_alphanumeric()).filter(|w| !w.is_empty());
    words.collect::<Vec<_>>().join("-")
}

/// Sorts “Red 2” before “Red 10”.
pub fn natural_key(text: &str) -> Vec<(u64, String)> {
    let mut parts: Vec<(u64, String)> = Vec::new();
    let (mut digits, mut words) = (String::new(), String::new());
    for c in fold(text).chars() {
        if c.is_ascii_digit() {
            if !words.is_empty() {
                parts.push((u64::MAX, std::mem::take(&mut words)));
            }
            digits.push(c);
        } else {
            if !digits.is_empty() {
                parts.push((std::mem::take(&mut digits).parse().unwrap_or(u64::MAX - 1), String::new()));
            }
            words.push(c);
        }
    }
    if !digits.is_empty() {
        parts.push((digits.parse().unwrap_or(u64::MAX - 1), String::new()));
    }
    if !words.is_empty() {
        parts.push((u64::MAX, words));
    }
    parts
}
