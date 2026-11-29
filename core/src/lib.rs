//! The data layer of the lifelog: the event format, the local store, and the
//! upload to Google Drive. The apps and the pipeline use the same code.

pub mod auth;
pub mod drive;
pub mod event;
pub mod identity;
pub mod store;
pub mod sync;
mod time;

use std::path::PathBuf;
use std::sync::Mutex;

use anyhow::{anyhow, Result};

pub use event::{Event, EventInput};
pub use identity::Device;
pub use store::Store;
pub use sync::{RemoteStore, Sync};

/// Settings that the app passes at the start.
#[derive(Clone, Debug)]
pub struct Config {
    pub app_dir: PathBuf,
    pub platform: String,
    pub app_version: String,
    pub google_client_id: String,
    pub google_client_secret: String,
    pub drive_root_folder_id: String,
}

/// Everything the app needs, behind one object.
pub struct Lifelog {
    config: Config,
    store: Store,
    auth: auth::Auth,
    sign_in: Mutex<Option<auth::SignIn>>,
    sync_lock: Mutex<()>,
}

impl Lifelog {
    pub fn open(config: Config) -> Result<Self> {
        std::fs::create_dir_all(&config.app_dir)?;
        let device = Device::load_or_create(&config.app_dir, &config.platform)?;
        let store = Store::new(
            config.app_dir.join("data"),
            device,
            config.platform.clone(),
            config.app_version.clone(),
        );
        let auth = auth::Auth::new(
            config.app_dir.join("google_credentials.json"),
            config.google_client_id.clone(),
            config.google_client_secret.clone(),
        );
        Ok(Self { config, store, auth, sign_in: Mutex::new(None), sync_lock: Mutex::new(()) })
    }

    pub fn store(&self) -> &Store {
        &self.store
    }

    pub fn device(&self) -> Device {
        self.store.device()
    }

    pub fn set_device_name(&self, name: &str) -> Result<()> {
        self.store.set_device_name(name, &self.config.app_dir)
    }

    pub fn has_google_client(&self) -> bool {
        !self.config.google_client_id.is_empty()
    }

    pub fn signed_in(&self) -> bool {
        self.auth.signed_in()
    }

    /// Starts a sign-in and returns the URL to open in the browser.
    pub fn sign_in_start(&self) -> Result<String> {
        let sign_in = self.auth.start_sign_in()?;
        let url = sign_in.url.clone();
        *self.sign_in.lock().unwrap() = Some(sign_in);
        Ok(url)
    }

    /// Waits for the browser to return, and stores the credentials.
    pub fn sign_in_finish(&self) -> Result<()> {
        let sign_in = self
            .sign_in
            .lock()
            .unwrap()
            .take()
            .ok_or_else(|| anyhow!("no sign-in was started"))?;
        self.auth.finish_sign_in(sign_in)
    }

    pub fn sign_out(&self) -> Result<()> {
        self.auth.sign_out()
    }

    fn sync(&self) -> Sync<drive::DriveRemote<'_>> {
        Sync::new(
            self.store.data_root().to_path_buf(),
            self.config.app_dir.join("sync_state.json"),
            drive::DriveRemote::new(&self.auth),
            self.config.drive_root_folder_id.clone(),
        )
    }

    pub fn pending_count(&self) -> Result<usize> {
        Ok(self.sync().pending()?.len())
    }

    /// Uploads new and changed files. Returns how many were uploaded.
    pub fn sync_now(&self) -> Result<usize> {
        if !self.signed_in() {
            return Ok(0);
        }
        let _guard = self.sync_lock.lock().unwrap();
        self.sync().run()
    }
}
