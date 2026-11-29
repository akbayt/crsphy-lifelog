//! The functions that the Flutter app calls. Each one forwards to
//! lifelog-core. The app calls `init` one time at the start.

use std::path::PathBuf;
use std::sync::OnceLock;

use anyhow::{anyhow, Result};
use lifelog_core::{Config, EventInput, Lifelog};

static APP: OnceLock<Lifelog> = OnceLock::new();

fn app() -> Result<&'static Lifelog> {
    APP.get().ok_or_else(|| anyhow!("init was not called"))
}

pub struct DeviceInfo {
    pub id: String,
    pub name: String,
}

pub struct Attachment {
    /// Relative to the data root, as stored in the event.
    pub relative: String,
    /// Where the app writes the file.
    pub absolute: String,
}

#[flutter_rust_bridge::frb(init)]
pub fn init_app() {
    flutter_rust_bridge::setup_default_user_utils();
}

pub fn init(
    app_dir: String,
    platform: String,
    app_version: String,
    google_client_id: String,
    google_client_secret: String,
    drive_root_folder_id: String,
) -> Result<DeviceInfo> {
    if APP.get().is_none() {
        let lifelog = Lifelog::open(Config {
            app_dir: PathBuf::from(app_dir),
            platform,
            app_version,
            google_client_id,
            google_client_secret,
            drive_root_folder_id,
        })?;
        let _ = APP.set(lifelog);
    }
    device()
}

pub fn device() -> Result<DeviceInfo> {
    let d = app()?.device();
    Ok(DeviceInfo { id: d.id, name: d.name })
}

pub fn set_device_name(name: String) -> Result<()> {
    app()?.set_device_name(&name)
}

/// Records one event. `value_json` is a JSON value: a number, a string, a
/// boolean, or null. Times are epoch milliseconds.
#[allow(clippy::too_many_arguments)]
pub fn record(
    source: String,
    signal: String,
    value_json: Option<String>,
    unit: Option<String>,
    start_ms: Option<i64>,
    end_ms: Option<i64>,
    file: Option<String>,
    tz: String,
    utc_offset_min: i32,
) -> Result<()> {
    let value = value_json.map(|v| serde_json::from_str(&v)).transpose()?;
    app()?.store().record(EventInput {
        source,
        signal,
        value,
        unit,
        start_ms,
        end_ms,
        file,
        tz,
        utc_offset_min,
        ..Default::default()
    })?;
    Ok(())
}

pub fn attachment(source: String, at_ms: i64, file_extension: String) -> Result<Attachment> {
    let store = app()?.store();
    let relative = store.attachment_path(&source, at_ms, &file_extension);
    let absolute = store.resolve(&relative);
    std::fs::create_dir_all(absolute.parent().unwrap())?;
    Ok(Attachment { relative, absolute: absolute.to_string_lossy().into_owned() })
}

pub fn has_google_client() -> Result<bool> {
    Ok(app()?.has_google_client())
}

pub fn signed_in() -> Result<bool> {
    Ok(app()?.signed_in())
}

/// Returns the URL to open in the browser.
pub fn sign_in_start() -> Result<String> {
    app()?.sign_in_start()
}

/// Waits for the browser to return. Call it after `sign_in_start`.
pub fn sign_in_finish() -> Result<()> {
    app()?.sign_in_finish()
}

pub fn sign_out() -> Result<()> {
    app()?.sign_out()
}

pub fn pending_count() -> Result<u32> {
    Ok(app()?.pending_count()? as u32)
}

/// Uploads new and changed files. Returns how many were uploaded.
pub fn sync_now() -> Result<u32> {
    Ok(app()?.sync_now()? as u32)
}
