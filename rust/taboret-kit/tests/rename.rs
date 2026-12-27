use std::fs;
use std::path::{Path, PathBuf};

use taboret_kit::rename::{Case, Mode, Rule, plan, run};

fn files(names: &[&str]) -> Vec<PathBuf> {
    let folder = std::env::temp_dir().join(format!("taboret-test-{}", taboret_kit::new_id()));
    fs::create_dir_all(&folder).unwrap();
    let make = |name: &&str| {
        let path = folder.join(name);
        fs::write(&path, name).unwrap();
        path
    };
    names.iter().map(make).collect()
}

fn names(folder: &Path) -> Vec<String> {
    let entries = fs::read_dir(folder).unwrap();
    let mut names: Vec<_> = entries.map(|e| e.unwrap().file_name().into_string().unwrap()).collect();
    names.sort();
    names
}

fn planned(files: &[PathBuf], rule: &Rule) -> Vec<Result<String, &'static str>> {
    let name = |to: &Path| to.file_name().unwrap().to_str().unwrap().to_string();
    plan(files, rule).iter().map(|i| i.problem.map_or_else(|| Ok(name(&i.to)), Err)).collect()
}

fn advanced() -> Rule {
    Rule { mode: Mode::Advanced, ..Rule::default() }
}

#[test]
fn pattern_numbers_and_case() {
    let rule = Rule { pattern: "{name}-{n}".into(), letters: Case::Web, start: 9, ..advanced() };
    let plan = planned(&files(&["Azul Céu.PNG", "Logo (final).svg"]), &rule);
    assert_eq!(plan, [Ok("azul-ceu-09.PNG".into()), Ok("logo-final-10.svg".into())]);
}

#[test]
fn find_plain_and_regex() {
    let files = files(&["a.b.txt"]);
    let rename = |find: &str, replace: &str, uses_regex| {
        let rule = Rule { find: find.into(), replace: replace.into(), uses_regex, ..advanced() };
        planned(&files, &rule).remove(0).ok()
    };
    assert_eq!(rename(".", "_", false).as_deref(), Some("a_b.txt"));
    assert_eq!(rename("(a).(b)", "$2$1", true).as_deref(), Some("ba.txt"));
    // A group followed by letters or by a digit, and a dollar that is only a dollar.
    assert_eq!(rename("(a).(b)", "$2x$13$", true).as_deref(), Some("bxa3$.txt"));
    assert_eq!(rename("(", "", true), None);
}

#[test]
fn refuses_clashes_and_bad_names() {
    let files = files(&["a.txt", "b.txt", "taken.txt"]);
    let with = |pattern: &str| Rule { pattern: pattern.into(), ..advanced() };
    assert!(planned(&files[..2], &with("same")).iter().all(Result::is_err));
    if cfg!(windows) {
        assert!(planned(&files[..1], &with("TAKEN"))[0].is_err());
    }
    assert!(planned(&files[..1], &with("taken"))[0].is_err());
    let long = "x".repeat(300);
    for bad in ["", " ", "x/y", "x\\y", "a:b", "a?", "a\0b", "CON", "lpt1", &long] {
        assert!(planned(&files[..1], &with(bad))[0].is_err(), "{bad}");
    }
}

#[test]
fn each_mode_does_one_thing() {
    // Set for other modes, and must not leak into this one.
    let base = |mode| Rule { mode, pattern: "{name}!".into(), ..Rule::default() };
    let name = |rule: Rule| rule.example("Praia azul", "JPG");
    let text = |mode, text: &str| name(Rule { text: text.into(), ..base(mode) });
    let sul = Rule { find: "azul".into(), replace: "sul".into(), ..base(Mode::Find) };
    assert_eq!(name(sul), "Praia sul.JPG");
    let numbered = Rule { text: "beach-".into(), start: 7, digits: 3, ..base(Mode::Sequence) };
    assert_eq!(name(numbered), "beach-007.JPG");
    assert_eq!(name(Rule { pattern: "{n} {name}".into(), ..base(Mode::Compose) }), "01 Praia azul.JPG");
    assert_eq!(text(Mode::Prefix, "a-"), "a-Praia azul.JPG");
    assert_eq!(text(Mode::Suffix, "-z"), "Praia azul-z.JPG");
    assert_eq!(name(Rule { letters: Case::Title, ..base(Mode::Letters) }), "Praia Azul.JPG");
    assert_eq!(name(Rule { new_extension: ".png".into(), ..base(Mode::Ext) }), "Praia azul.png");
    assert_eq!(name(base(Mode::Ext)), "Praia azul.JPG");
    assert_eq!(name(Rule { letters: Case::Web, ..base(Mode::Advanced) }), "praia-azul!.JPG");
}

#[test]
fn inserts_and_removes_from_either_end() {
    let name = |mode, position, count, from_end| {
        Rule { mode, text: "--".into(), position, count, from_end, ..Rule::default() }.example("abcd", "")
    };
    assert_eq!(name(Mode::Insert, 1, 2, false), "a--bcd");
    assert_eq!(name(Mode::Insert, 1, 2, true), "abc--d");
    assert_eq!(name(Mode::Insert, 99, 2, false), "abcd--");
    assert_eq!(name(Mode::Remove, 1, 2, false), "ad");
    assert_eq!(name(Mode::Remove, 0, 2, true), "ab");
    assert_eq!(name(Mode::Remove, 1, 2, true), "ad");
    assert_eq!(name(Mode::Remove, 3, 9, false), "abc");
    assert_eq!(name(Mode::Remove, 9, 2, false), "abcd");
    assert_eq!(name(Mode::Remove, 9, 2, true), "abcd");
}

#[test]
fn new_extensions_spare_folders_and_refuse_slashes() {
    let mut files = files(&["a.txt"]);
    files.push(files[0].with_file_name("v1.2"));
    fs::create_dir(&files[1]).unwrap();
    let rule = |ext: &str| Rule { mode: Mode::Ext, new_extension: ext.into(), ..Rule::default() };
    assert_eq!(planned(&files, &rule("md")), [Ok("a.md".into()), Ok("v1.2".into())]);
    assert!(planned(&files[..1], &rule("a/b"))[0].is_err());
}

#[test]
fn a_file_named_like_a_placeholder_keeps_its_name() {
    let rule = Rule { mode: Mode::Compose, ..Rule::default() };
    assert_eq!(planned(&files(&["{n}.txt"]), &rule), [Ok("{n}.txt".into())]);
}

#[test]
fn swaps_changes_case_and_undoes() {
    let files = files(&["a.txt", "b.txt", "c.txt"]);
    let folder = files[0].parent().unwrap();
    let pairs = [(0, "b.txt"), (1, "a.txt"), (2, "C.txt")].map(|(i, to)| (files[i].clone(), folder.join(to)));
    let undo = run(&pairs).unwrap();
    assert_eq!(fs::read_to_string(&files[0]).unwrap(), "b.txt");
    assert_eq!(names(folder), ["C.txt", "a.txt", "b.txt"]);
    run(&undo).unwrap();
    assert_eq!(fs::read_to_string(&files[0]).unwrap(), "a.txt");
    assert_eq!(names(folder), ["a.txt", "b.txt", "c.txt"]);
}

/// A file that appears after the plan was made must survive, and the batch must go back.
#[test]
fn never_overwrites_and_rolls_back() {
    let files = files(&["a.txt", "b.txt", "taken.txt"]);
    let folder = files[0].parent().unwrap();
    let error = run(&[(files[0].clone(), folder.join("x.txt")), (files[1].clone(), files[2].clone())]);
    assert_eq!(error.unwrap_err(), "“taken.txt” already exists. Nothing was renamed.");
    assert_eq!(names(folder), ["a.txt", "b.txt", "taken.txt"]);
    assert_eq!(fs::read_to_string(&files[2]).unwrap(), "taken.txt");
}
