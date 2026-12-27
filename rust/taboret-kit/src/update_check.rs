//! Asks GitHub for the latest version. The only place where Taboret goes online.

use std::time::Duration;

pub const PAGE: &str = "https://github.com/kirloi/taboret/releases/latest";

/// None when it can't be known now, or when nothing has been published yet.
pub fn latest() -> Option<String> {
    // No cookies, nothing on disk. GitHub answers this itself: a redirect would only take the
    // question somewhere else.
    let agent = ureq::Agent::config_builder()
        .https_only(true)
        .max_redirects(0)
        .max_redirects_will_error(false)
        .http_status_as_error(false)
        // GitHub wants a name. This one says nothing about the system.
        .user_agent("Taboret")
        .timeout_global(Some(Duration::from_secs(20)))
        .build()
        .new_agent();
    let mut response =
        agent.get("https://api.github.com/repos/kirloi/taboret/releases/latest").call().ok()?;
    if response.status() != 200 {
        return None;
    }
    version(&response.body_mut().read_to_vec().ok()?)
}

/// Only digits and dots get through, because the text ends up on screen.
pub fn version(answer: &[u8]) -> Option<String> {
    let answer: serde_json::Value = serde_json::from_slice(answer).ok()?;
    let tag = answer.get("tag_name")?.as_str()?;
    let version = tag.strip_prefix('v').unwrap_or(tag);
    let parts: Vec<_> = version.split('.').collect();
    let digits = |p: &&str| !p.is_empty() && p.bytes().all(|b| b.is_ascii_digit());
    ((2..=4).contains(&parts.len()) && parts.iter().all(digits)).then(|| version.to_string())
}

pub fn is_newer(version: &str, current: &str) -> bool {
    let numbers = |v: &str| -> Vec<u64> {
        let mut n: Vec<u64> = v.split('.').map(|p| p.parse().unwrap_or(0)).collect();
        n.resize(4, 0);
        n
    };
    numbers(version) > numbers(current)
}
