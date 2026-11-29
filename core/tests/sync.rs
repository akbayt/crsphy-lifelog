use std::cell::RefCell;
use std::collections::BTreeMap;
use std::io::Write;
use std::path::{Path, PathBuf};

use anyhow::Result;
use lifelog_core::{RemoteStore, Sync};

#[derive(Default)]
struct FakeRemote {
    folders: RefCell<BTreeMap<String, String>>,
    created: RefCell<BTreeMap<String, String>>,
    updated: RefCell<Vec<String>>,
    next: RefCell<u32>,
}

impl FakeRemote {
    fn id(&self, prefix: &str) -> String {
        let mut n = self.next.borrow_mut();
        *n += 1;
        format!("{prefix}{n}")
    }
}

impl RemoteStore for &FakeRemote {
    fn ensure_folder(&self, parent_id: &str, name: &str) -> Result<String> {
        let key = format!("{parent_id}/{name}");
        if let Some(id) = self.folders.borrow().get(&key) {
            return Ok(id.clone());
        }
        let id = self.id("folder");
        self.folders.borrow_mut().insert(key, id.clone());
        Ok(id)
    }

    fn create_file(&self, parent_id: &str, name: &str, _path: &Path) -> Result<String> {
        let id = self.id("file");
        self.created.borrow_mut().insert(format!("{parent_id}/{name}"), id.clone());
        Ok(id)
    }

    fn update_file(&self, file_id: &str, _path: &Path) -> Result<()> {
        self.updated.borrow_mut().push(file_id.to_string());
        Ok(())
    }
}

fn write(root: &Path, rel: &str, content: &str) -> PathBuf {
    let path = root.join("data").join(rel);
    std::fs::create_dir_all(path.parent().unwrap()).unwrap();
    std::fs::write(&path, content).unwrap();
    path
}

fn sync<'a>(root: &Path, remote: &'a FakeRemote) -> Sync<&'a FakeRemote> {
    Sync::new(root.join("data"), root.join("sync_state.json"), remote, "root".into())
}

#[test]
fn creates_the_folder_chain_and_uploads_new_files_one_time() {
    let dir = tempfile::tempdir().unwrap();
    let remote = FakeRemote::default();
    write(dir.path(), "raw/d1/device/2026-11-29/events.jsonl", "a\n");
    write(dir.path(), "raw/d1/note/2026-11-29/events.jsonl", "b\n");

    assert_eq!(sync(dir.path(), &remote).run().unwrap(), 2);
    assert_eq!(remote.created.borrow().len(), 2);
    assert!(remote.folders.borrow().contains_key("root/raw"));
    assert_eq!(sync(dir.path(), &remote).run().unwrap(), 0);
}

#[test]
fn uploads_a_changed_file_again_as_an_update() {
    let dir = tempfile::tempdir().unwrap();
    let remote = FakeRemote::default();
    let path = write(dir.path(), "raw/d1/device/2026-11-29/events.jsonl", "a\n");
    sync(dir.path(), &remote).run().unwrap();
    std::fs::OpenOptions::new().append(true).open(&path).unwrap().write_all(b"bb\n").unwrap();

    assert_eq!(sync(dir.path(), &remote).pending().unwrap().len(), 1);
    assert_eq!(sync(dir.path(), &remote).run().unwrap(), 1);
    assert_eq!(remote.updated.borrow().len(), 1);
    assert_eq!(remote.created.borrow().len(), 1);
}
