//! Renaming many files at once, with a plan to look at first and a way back.

use std::collections::{HashMap, HashSet};
use std::io;
use std::path::{Path, PathBuf};
use std::time::SystemTime;

use chrono::{DateTime, Local};
use regex::Regex;
use serde::{Deserialize, Serialize};
use unicode_normalization::UnicodeNormalization;
use unicode_segmentation::UnicodeSegmentation;

use crate::text;

#[derive(Clone, Copy, Debug, PartialEq, Serialize, Deserialize)]
#[serde(rename_all = "lowercase")]
pub enum Mode {
    Find,
    Sequence,
    Compose,
    Prefix,
    Suffix,
    Insert,
    Remove,
    Letters,
    Ext,
    Advanced,
}

#[derive(Clone, Copy, Debug, PartialEq, Serialize, Deserialize)]
#[serde(rename_all = "lowercase")]
pub enum Case {
    Keep,
    Lower,
    Upper,
    Title,
    Web,
}

/// How a batch of files is renamed: one mode at a time, or several together in `Advanced`.
#[derive(Clone, Debug, PartialEq, Serialize, Deserialize)]
#[serde(rename_all = "camelCase", default)]
pub struct Rule {
    pub mode: Mode,
    pub find: String,
    pub replace: String,
    pub uses_regex: bool,
    pub letters: Case,
    /// `{name}`, `{n}` and `{date}` are replaced.
    pub pattern: String,
    pub start: u32,
    pub digits: u8,
    /// What is added, or the name every numbered file gets.
    pub text: String,
    /// Letters to skip before inserting or removing.
    pub position: usize,
    /// Letters to remove.
    pub count: usize,
    /// Counts `position` from the end of the name.
    pub from_end: bool,
    /// Empty leaves the extension alone.
    pub new_extension: String,
}

impl Default for Rule {
    fn default() -> Self {
        Self {
            mode: Mode::Find,
            find: String::new(),
            replace: String::new(),
            uses_regex: false,
            letters: Case::Keep,
            pattern: "{name}".into(),
            start: 1,
            digits: 2,
            text: String::new(),
            position: 0,
            count: 1,
            from_end: false,
            new_extension: String::new(),
        }
    }
}

impl Rule {
    /// The rule at work on a name with no file behind it.
    pub fn example(&self, base: &str, ext: &str) -> String {
        let name = self.name(base, u64::from(self.start), SystemTime::now()).unwrap_or_else(|| base.into());
        joined(&name, &self.ext(ext))
    }

    /// Only one mode touches it, and never for a folder.
    fn ext(&self, original: &str) -> String {
        let new = self.new_extension.trim_matches(['.', ' ']);
        if self.mode == Mode::Ext && !new.is_empty() { new.into() } else { original.into() }
    }

    /// None when the regular expression can't be read.
    fn name(&self, original: &str, number: u64, date: SystemTime) -> Option<String> {
        // What people call a letter can be several characters, as an accent added to an e.
        let letters: Vec<&str> = original.graphemes(true).collect();
        let position = self.position.min(letters.len());
        let at = if self.from_end { letters.len() - position } else { position };
        Some(match self.mode {
            Mode::Find => self.replaced(original)?,
            Mode::Sequence => format!("{}{}", self.text, self.padded(number)),
            Mode::Compose => self.composed(original, number, date),
            Mode::Prefix => format!("{}{original}", self.text),
            Mode::Suffix => format!("{original}{}", self.text),
            Mode::Insert => format!("{}{}{}", letters[..at].concat(), self.text, letters[at..].concat()),
            Mode::Remove => {
                let (from, to) = if self.from_end {
                    (at.saturating_sub(self.count), at)
                } else {
                    (at, at.saturating_add(self.count).min(letters.len()))
                };
                format!("{}{}", letters[..from].concat(), letters[to..].concat())
            }
            Mode::Letters => self.cased(original),
            Mode::Ext => original.into(),
            Mode::Advanced => self.composed(&self.cased(&self.replaced(original)?), number, date),
        })
    }

    fn replaced(&self, name: &str) -> Option<String> {
        if self.find.is_empty() {
            return Some(name.into());
        }
        if !self.uses_regex {
            return Some(name.replace(&self.find, &self.replace));
        }
        let regex = Regex::new(&self.find).ok()?;
        Some(regex.replace_all(name, template(&self.replace, regex.captures_len() - 1)).into_owned())
    }

    fn cased(&self, name: &str) -> String {
        match self.letters {
            Case::Keep => name.into(),
            Case::Lower => name.to_lowercase(),
            Case::Upper => name.to_uppercase(),
            Case::Title => {
                let mut inside = false;
                let mut out = String::new();
                for c in name.chars() {
                    if inside {
                        out.extend(c.to_lowercase())
                    } else {
                        out.extend(c.to_uppercase())
                    }
                    inside = c.is_alphabetic() || (inside && matches!(c, '\'' | '’'));
                }
                out
            }
            Case::Web => text::hyphenated(name),
        }
    }

    fn padded(&self, number: u64) -> String {
        format!("{number:0width$}", width = usize::from(self.digits))
    }

    fn composed(&self, name: &str, number: u64, date: SystemTime) -> String {
        let date = DateTime::<Local>::from(date).format("%Y-%m-%d").to_string();
        // {name} last: a file called "{n}" must keep its name, not become a number.
        self.pattern.replace("{n}", &self.padded(number)).replace("{date}", &date).replace("{name}", name)
    }
}

/// `$1` as people write it. Left alone, `$1a` would be read as a group called “1a”.
fn template(text: &str, groups: usize) -> String {
    let mut out = String::new();
    let mut rest = text;
    while let Some(at) = rest.find('$') {
        out += &rest[..at];
        rest = &rest[at + 1..];
        let digits = rest.bytes().take_while(u8::is_ascii_digit).count();
        // `$12` with only one group is that group followed by a 2.
        let group = (1..=digits).rev().find(|n| rest[..*n].parse().is_ok_and(|g: usize| g <= groups));
        match group {
            Some(length) => {
                out += &format!("${{{}}}", &rest[..length]);
                rest = &rest[length..];
            }
            None => out += "$$",
        }
    }
    out + rest
}

fn joined(name: &str, ext: &str) -> String {
    if ext.is_empty() { name.into() } else { format!("{name}.{ext}") }
}

#[derive(Clone, Debug, PartialEq, Serialize)]
pub struct Item {
    pub from: PathBuf,
    pub to: PathBuf,
    /// Why it can't be done. One problem stops the whole batch.
    pub problem: Option<&'static str>,
}

impl Item {
    pub fn changes(&self) -> bool {
        self.from.file_name() != self.to.file_name()
    }
}

pub fn plan(files: &[PathBuf], rule: &Rule) -> Vec<Item> {
    let sources: HashSet<_> = files.iter().map(|f| key(f)).collect();
    let mut items: Vec<Item> =
        files.iter().zip(u64::from(rule.start)..).map(|(file, number)| item(file, number, rule)).collect();
    let mut targets: HashMap<String, Vec<usize>> = HashMap::new();
    for (i, item) in items.iter().enumerate().filter(|(_, item)| item.problem.is_none()) {
        targets.entry(key(&item.to)).or_default().push(i);
    }
    for (target, found) in targets {
        if found.len() > 1 {
            found.iter().for_each(|i| items[*i].problem = Some("Two files would have this name"));
        } else if !sources.contains(&target) && items[found[0]].to.symlink_metadata().is_ok() {
            items[found[0]].problem = Some("A file with this name already exists");
        }
    }
    items
}

fn item(file: &Path, number: u64, rule: &Rule) -> Item {
    let fail = |problem| Item { from: file.into(), to: file.into(), problem: Some(problem) };
    // A name that isn't text would come back changed.
    let Some(whole) = file.file_name().and_then(|n| n.to_str()) else {
        return fail("This name can’t be read");
    };
    let about = file.metadata().ok();
    // A folder called "v1.2" has no extension.
    let is_folder = about.as_ref().is_some_and(|m| m.is_dir());
    let (base, ext) = match whole.rsplit_once('.') {
        Some((base, ext)) if !is_folder && !base.is_empty() && !ext.is_empty() => (base, ext),
        _ => (whole, ""),
    };
    let date = about.and_then(|m| m.modified().ok()).unwrap_or_else(SystemTime::now);
    let Some(name) = rule.name(base, number, date) else {
        return fail("The regular expression isn’t valid");
    };
    if name.trim().is_empty() {
        return fail("The name would be empty");
    }
    let full = joined(&name, &if is_folder { String::new() } else { rule.ext(ext) });
    if full != whole && !is_allowed(&full) {
        return fail("This name isn’t allowed");
    }
    Item { from: file.into(), to: file.with_file_name(full), problem: None }
}

/// By Windows's rules on Linux too, so that a name works on a shared disk.
fn is_allowed(name: &str) -> bool {
    let bad = |c: char| c.is_control() || r#"/\:*?"<>|"#.contains(c);
    name.len() <= 255 && !name.contains(bad) && !name.ends_with(['.', ' ']) && !is_device(name)
}

/// Names Windows keeps for devices, with any extension.
fn is_device(name: &str) -> bool {
    let stem = name.split('.').next().unwrap_or("").trim_end().to_ascii_uppercase();
    let numbered =
        |prefix| stem.strip_prefix(prefix).is_some_and(|n: &str| n.len() == 1 && "123456789".contains(n));
    ["CON", "PRN", "AUX", "NUL"].contains(&stem.as_str()) || numbered("COM") || numbered("LPT")
}

/// Windows ignores case, and so do shared disks: names that differ only in it are the same file.
fn key(path: &Path) -> String {
    path.to_string_lossy().nfc().collect::<String>().to_lowercase()
}

pub type Pair = (PathBuf, PathBuf);

/// Renames all or nothing, and returns the pairs that undo it. Never overwrites.
/// Files pass through a temporary name, so a→b with b→a, and a→A, both work.
pub fn run(pairs: &[Pair]) -> Result<Vec<Pair>, String> {
    let aside = |(from, to): &Pair| {
        (from.clone(), from.with_file_name(format!(".taboret-{}", crate::new_id())), to.clone())
    };
    let steps: Vec<_> = pairs.iter().map(aside).collect();
    let first = steps.iter().map(|(from, temporary, _)| (from, temporary));
    let second = steps.iter().map(|(_, temporary, to)| (temporary, to));
    let mut done: Vec<(&PathBuf, &PathBuf)> = Vec::new();
    for (from, to) in first.chain(second) {
        if let Err(error) = move_to_free(from, to) {
            let back = done.iter().rev().filter(|(from, to)| move_to_free(to, from).is_err());
            let stuck: Vec<_> = back.map(|(_, to)| to.display().to_string()).collect();
            let name = to.file_name().unwrap_or_default().to_string_lossy();
            let why = match error.kind() {
                io::ErrorKind::AlreadyExists => format!("“{name}” already exists."),
                io::ErrorKind::PermissionDenied => {
                    "A file is open in another app, or can’t be changed.".into()
                }
                _ => error.to_string(),
            };
            return Err(if stuck.is_empty() {
                format!("{why} Nothing was renamed.")
            } else {
                format!("{why} These couldn’t be put back: {}", stuck.join(", "))
            });
        }
        done.push((from, to));
    }
    Ok(pairs.iter().map(|(from, to)| (to.clone(), from.clone())).collect())
}

/// Refuses a name that is taken, in one step: `std::fs::rename` would overwrite it.
#[cfg(windows)]
fn move_to_free(from: &Path, to: &Path) -> io::Result<()> {
    use std::os::windows::ffi::OsStrExt;
    use windows_sys::Win32::Storage::FileSystem::MoveFileExW;
    let wide = |p: &Path| p.as_os_str().encode_wide().chain([0]).collect::<Vec<u16>>();
    let (from, to) = (wide(from), wide(to));
    // SAFETY: both are null-terminated and outlive the call. No flags means no overwriting.
    if unsafe { MoveFileExW(from.as_ptr(), to.as_ptr(), 0) } == 0 {
        Err(io::Error::last_os_error())
    } else {
        Ok(())
    }
}

#[cfg(target_os = "linux")]
fn move_to_free(from: &Path, to: &Path) -> io::Result<()> {
    use std::ffi::CString;
    use std::os::unix::ffi::OsStrExt;
    let text = |p: &Path| CString::new(p.as_os_str().as_bytes()).map_err(io::Error::from);
    let (old, new) = (text(from)?, text(to)?);
    // SAFETY: both are null-terminated and outlive the call.
    let done = unsafe {
        libc::renameat2(libc::AT_FDCWD, old.as_ptr(), libc::AT_FDCWD, new.as_ptr(), libc::RENAME_NOREPLACE)
    };
    if done == 0 {
        return Ok(());
    }
    let error = io::Error::last_os_error();
    // Some network disks don't know how to refuse: there it is looked for first.
    if matches!(error.raw_os_error(), Some(libc::EINVAL | libc::ENOSYS)) {
        if to.symlink_metadata().is_ok() {
            return Err(io::ErrorKind::AlreadyExists.into());
        }
        return std::fs::rename(from, to);
    }
    Err(error)
}
