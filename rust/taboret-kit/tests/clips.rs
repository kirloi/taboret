use std::path::PathBuf;

use taboret_kit::clip::{Clip, History, Kind, kind_of};
use taboret_kit::shortcuts::ShortcutBook;

fn clip(text: &str) -> Clip {
    Clip::from_text(text.into(), None, None).unwrap()
}

fn texts(history: &History) -> Vec<&str> {
    history.clips.iter().map(|c| c.text.as_str()).collect()
}

#[test]
fn limit_drops_the_oldest_but_never_a_pinned() {
    let mut history = History::default();
    history.set_limit(10);
    history.add(clip("keep"));
    history.clips[0].pinned = true;
    (0..25).for_each(|i| drop(history.add(clip(&i.to_string()))));
    assert_eq!(history.clips.len(), 11);
    assert_eq!(history.clear().len(), 10);
    assert_eq!(texts(&history), ["keep"]);
}

#[test]
fn same_thing_moves_up_and_stays_pinned() {
    let mut history = History::default();
    history.add(clip("a"));
    history.clips[0].pinned = true;
    let id = history.clips[0].id.clone();
    history.add(clip("b"));
    history.add(clip("a"));
    assert_eq!(texts(&history), ["a", "b"]);
    assert!(history.clips[0].pinned && history.clips[0].id == id);
    assert_eq!(history.remove(&id).len(), 1);
}

#[test]
fn lowering_the_limit_trims_and_only_steps_of_ten_exist() {
    let mut history = History::default();
    history.set_limit(100);
    (0..50).for_each(|i| drop(history.add(clip(&i.to_string()))));
    assert_eq!(history.set_limit(20).len(), 30);
    history.set_limit(25);
    assert_eq!(history.limit(), 30);
}

#[test]
fn pinned_come_first_and_search_ignores_case_and_accents() {
    let mut history = History::default();
    history.add(clip("Candidatura até já"));
    history.add(clip("other"));
    history.clips[1].pinned = true;
    assert_eq!(history.matching("", None)[0].text, "Candidatura até já");
    assert_eq!(history.matching("ATE", None).len(), 1);
    assert!(history.matching("", Some(Kind::Image)).is_empty());
}

#[test]
fn reads_the_kind() {
    let kinds = [
        "#609438",
        "https://example.com/a",
        "HTTPS://example.com",
        "see https://example.com",
        "609438",
        "https://",
        "ftp://example.com",
    ];
    let expected = [Kind::Colour, Kind::Link, Kind::Link, Kind::Text, Kind::Text, Kind::Text, Kind::Text];
    assert_eq!(kinds.map(kind_of), expected);
}

#[test]
fn keeps_only_what_is_worth_it() {
    assert!(Clip::from_text(" \n".into(), None, None).is_none());
    assert!(Clip::from_text("x".repeat(1_000_001), None, None).is_none());
    assert!(Clip::from_text("x".into(), Some("y".repeat(200_001)), None).unwrap().html.is_none());
    assert!(Clip::from_files(&[], None).is_none());
    let files = Clip::from_files(&["/tmp/a.svg", "/tmp/b.png"].map(PathBuf::from), None).unwrap();
    assert_eq!((files.kind, files.text.as_str()), (Kind::Files, "/tmp/a.svg\n/tmp/b.png"));
}

#[test]
fn an_image_is_named_by_its_content() {
    let image = image::RgbaImage::from_pixel(4, 4, image::Rgba([255, 0, 0, 255])).into();
    let (clip, png) = Clip::from_image(&image, None).unwrap();
    assert_eq!((clip.kind, clip.text.as_str()), (Kind::Image, "Image 4 × 4"));
    assert!(png.starts_with(b"\x89PNG"));
    assert_eq!(clip.image_file, Clip::from_image(&image, None).unwrap().0.image_file);
}

#[cfg(unix)]
#[test]
fn the_history_is_only_for_its_owner() {
    use std::os::unix::fs::PermissionsExt;
    let path = std::env::temp_dir().join(taboret_kit::new_id()).join("clips.json");
    History::default().save(&path).unwrap();
    let mode = |p: &std::path::Path| p.metadata().unwrap().permissions().mode() & 0o777;
    assert_eq!((mode(&path), mode(path.parent().unwrap())), (0o600, 0o700));
}

#[test]
fn changed_and_emptied_shortcuts_are_kept() {
    let mut book = ShortcutBook::default();
    assert_eq!(book.get("pick", Some("P")).as_deref(), Some("P"));
    assert_eq!(book.get("board", None), None);
    book.set("board", Some("B".into()));
    book.set("pick", None);
    let read: ShortcutBook = serde_json::from_str(&serde_json::to_string(&book).unwrap()).unwrap();
    assert_eq!(read, book);
    assert_eq!(read.get("pick", Some("P")), None);
    assert_eq!(read.get("board", None).as_deref(), Some("B"));
    assert_eq!(read.get("history", Some("V")).as_deref(), Some("V"));
}
