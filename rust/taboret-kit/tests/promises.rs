//! What the README promises, checked against the source, and the update check behind it.

use std::path::Path;

use taboret_kit::update_check::{is_newer, version};

#[test]
fn only_the_update_check_goes_online() {
    let online =
        ["ureq", "reqwest", "TcpStream", "UdpSocket", "fetch(", "XMLHttpRequest", "WebSocket", "http://"];
    let rust = Path::new(env!("CARGO_MANIFEST_DIR")).parent().unwrap();
    let mut folders = vec![rust.join("taboret-kit/src"), rust.join("app/src"), rust.join("app/ui")];
    let mut read = 0;
    while let Some(folder) = folders.pop() {
        let Ok(entries) = std::fs::read_dir(&folder) else { continue };
        for path in entries.map(|e| e.unwrap().path()) {
            if path.is_dir() {
                folders.push(path);
            } else if path.extension().is_some_and(|e| e == "rs" || e == "js") {
                read += 1;
                // The name every SVG has to give; nothing is fetched from it.
                let text = std::fs::read_to_string(&path).unwrap().replace("http://www.w3.org/2000/svg", "");
                // One asks GitHub; the other only looks at how a link starts.
                let is_known = path.ends_with("update_check.rs") || path.ends_with("src/clip.rs");
                for word in online.iter().filter(|_| !is_known) {
                    assert!(!text.contains(word), "{} uses {word}", path.display());
                }
            }
        }
    }
    assert!(read > 10);
}

#[test]
fn versions_are_compared_by_number_and_nothing_else_gets_in() {
    assert!(is_newer("0.10.0", "0.9.2") && !is_newer("0.1.0", "0.1.0") && !is_newer("0.0.9", "0.1.0"));
    let read = |tag: &str| version(format!(r#"{{"tag_name":"{tag}"}}"#).as_bytes());
    assert_eq!((read("v1.2.3"), read("1.2")), (Some("1.2.3".into()), Some("1.2".into())));
    assert_eq!((read("v1.2 Click here"), read("beta"), version(b"no")), (None, None, None));
}
