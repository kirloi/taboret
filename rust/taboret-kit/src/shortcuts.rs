use std::collections::BTreeMap;

use serde::{Deserialize, Serialize};

/// The shortcuts someone chose, by action. One with nothing here has the keys it came with;
/// one that was emptied is kept as empty, so its first keys don't come back.
#[derive(Clone, Debug, Default, PartialEq, Serialize, Deserialize)]
pub struct ShortcutBook(BTreeMap<String, Option<String>>);

impl ShortcutBook {
    pub fn get(&self, action: &str, standard: Option<&str>) -> Option<String> {
        self.0.get(action).cloned().unwrap_or_else(|| standard.map(Into::into))
    }

    pub fn set(&mut self, action: &str, keys: Option<String>) {
        self.0.insert(action.into(), keys);
    }

    /// For an action that is gone. One of the same name starts with its first keys.
    pub fn forget(&mut self, action: &str) {
        self.0.remove(action);
    }
}
