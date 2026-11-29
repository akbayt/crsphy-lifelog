//! Uploads new and changed files under raw/ to the remote storage.
//!
//! A file is uploaded when it is new, or when its size or modification time
//! changed. Only the file of the current day changes, because events are
//! appended to it.

use std::collections::BTreeMap;
use std::path::{Path, PathBuf};
use std::time::UNIX_EPOCH;

use anyhow::Result;
use serde::{Deserialize, Serialize};

/// The operations that sync needs from the remote storage.
pub trait RemoteStore {
    /// Returns the ID of the child folder, and creates it when it is missing.
    fn ensure_folder(&self, parent_id: &str, name: &str) -> Result<String>;
    fn create_file(&self, parent_id: &str, name: &str, path: &Path) -> Result<String>;
    fn update_file(&self, file_id: &str, path: &Path) -> Result<()>;
}

#[derive(Default, Serialize, Deserialize)]
struct State {
    folders: BTreeMap<String, String>,
    files: BTreeMap<String, FileState>,
}

#[derive(Serialize, Deserialize)]
struct FileState {
    id: String,
    size: u64,
    modified: i64,
}

pub struct Sync<R: RemoteStore> {
    data_root: PathBuf,
    state_file: PathBuf,
    remote: R,
    root_folder_id: String,
}

fn stat(path: &Path) -> Result<(u64, i64)> {
    let meta = std::fs::metadata(path)?;
    let modified = meta.modified()?.duration_since(UNIX_EPOCH)?.as_millis() as i64;
    Ok((meta.len(), modified))
}

fn walk(dir: &Path, out: &mut Vec<PathBuf>) -> Result<()> {
    for entry in std::fs::read_dir(dir)? {
        let path = entry?.path();
        if path.is_dir() {
            walk(&path, out)?;
        } else {
            out.push(path);
        }
    }
    Ok(())
}

impl<R: RemoteStore> Sync<R> {
    pub fn new(data_root: PathBuf, state_file: PathBuf, remote: R, root_folder_id: String) -> Self {
        Self { data_root, state_file, remote, root_folder_id }
    }

    fn load(&self) -> Result<State> {
        if !self.state_file.exists() {
            return Ok(State::default());
        }
        Ok(serde_json::from_str(&std::fs::read_to_string(&self.state_file)?)?)
    }

    fn save(&self, state: &State) -> Result<()> {
        std::fs::write(&self.state_file, serde_json::to_string(state)?)?;
        Ok(())
    }

    fn relative(&self, path: &Path) -> String {
        let rel = path.strip_prefix(&self.data_root).unwrap_or(path);
        rel.components().map(|c| c.as_os_str().to_string_lossy()).collect::<Vec<_>>().join("/")
    }

    /// The files that are new or changed since the last upload.
    pub fn pending(&self) -> Result<Vec<PathBuf>> {
        let state = self.load()?;
        let raw = self.data_root.join("raw");
        if !raw.exists() {
            return Ok(vec![]);
        }
        let mut files = vec![];
        walk(&raw, &mut files)?;
        files.sort();
        let mut out = vec![];
        for path in files {
            let (size, modified) = stat(&path)?;
            match state.files.get(&self.relative(&path)) {
                Some(known) if known.size == size && known.modified == modified => {}
                _ => out.push(path),
            }
        }
        Ok(out)
    }

    /// Uploads all pending files and returns how many were uploaded.
    pub fn run(&self) -> Result<usize> {
        let mut state = self.load()?;
        let mut count = 0;
        for path in self.pending()? {
            let rel = self.relative(&path);
            let (size, modified) = stat(&path)?;
            let id = match state.files.get(&rel) {
                Some(known) => {
                    self.remote.update_file(&known.id, &path)?;
                    known.id.clone()
                }
                None => {
                    let (dir, name) = rel.rsplit_once('/').unwrap_or(("", rel.as_str()));
                    let parent = self.folder_for(dir, &mut state.folders)?;
                    self.remote.create_file(&parent, name, &path)?
                }
            };
            state.files.insert(rel, FileState { id, size, modified });
            self.save(&state)?;
            count += 1;
        }
        Ok(count)
    }

    fn folder_for(&self, rel_dir: &str, folders: &mut BTreeMap<String, String>) -> Result<String> {
        if rel_dir.is_empty() {
            return Ok(self.root_folder_id.clone());
        }
        if let Some(id) = folders.get(rel_dir) {
            return Ok(id.clone());
        }
        let (parent_dir, name) = rel_dir.rsplit_once('/').unwrap_or(("", rel_dir));
        let parent = self.folder_for(parent_dir, folders)?;
        let id = self.remote.ensure_folder(&parent, name)?;
        folders.insert(rel_dir.to_string(), id.clone());
        Ok(id)
    }
}
