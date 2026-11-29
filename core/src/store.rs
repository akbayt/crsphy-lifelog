//! Appends events to local files. The layout is the same as in Google Drive:
//! `raw/<device ID>/<source>/<UTC date>/events.jsonl`.

use std::fs::OpenOptions;
use std::io::Write;
use std::path::{Path, PathBuf};
use std::sync::Mutex;

use anyhow::Result;
use serde_json::Value;

use crate::event::{Event, EventInput};
use crate::identity::Device;
use crate::time;

pub struct Store {
    data_root: PathBuf,
    device: Mutex<Device>,
    platform: String,
    app_version: String,
    write_lock: Mutex<()>,
}

impl Store {
    pub fn new(data_root: PathBuf, device: Device, platform: String, app_version: String) -> Self {
        Self { data_root, device: Mutex::new(device), platform, app_version, write_lock: Mutex::new(()) }
    }

    pub fn data_root(&self) -> &Path {
        &self.data_root
    }

    pub fn device(&self) -> Device {
        self.device.lock().unwrap().clone()
    }

    pub fn set_device_name(&self, name: &str, app_dir: &Path) -> Result<()> {
        let mut device = self.device.lock().unwrap();
        device.name = name.to_string();
        device.save(app_dir)
    }

    fn dir(&self, device_id: &str, source: &str, ms: i64) -> String {
        format!("raw/{device_id}/{source}/{}", time::utc_date(ms))
    }

    /// Records one event and returns it.
    pub fn record(&self, input: EventInput) -> Result<Event> {
        let device = self.device();
        let start_ms = input.start_ms.unwrap_or_else(time::now_ms);
        let event = Event {
            id: uuid::Uuid::new_v4().to_string(),
            start: time::iso_utc(start_ms),
            end: input.end_ms.map(time::iso_utc),
            tz: input.tz,
            utc_offset_min: input.utc_offset_min,
            device_id: device.id.clone(),
            device_name: device.name,
            platform: self.platform.clone(),
            app_version: self.app_version.clone(),
            source: input.source.clone(),
            signal: input.signal,
            value: input.value.unwrap_or(Value::Null),
            unit: input.unit,
            confidence: input.confidence,
            file: input.file,
            data: input.data,
        };
        let path = self
            .data_root
            .join(self.dir(&device.id, &input.source, start_ms))
            .join("events.jsonl");
        let line = serde_json::to_string(&event)? + "\n";
        let _guard = self.write_lock.lock().unwrap();
        std::fs::create_dir_all(path.parent().unwrap())?;
        OpenOptions::new().create(true).append(true).open(path)?.write_all(line.as_bytes())?;
        Ok(event)
    }

    /// A new path for an attached file, relative to the data root.
    pub fn attachment_path(&self, source: &str, ms: i64, extension: &str) -> String {
        let stamp = time::iso_utc(ms).replace(':', "-");
        format!("{}/{stamp}.{extension}", self.dir(&self.device().id, source, ms))
    }

    pub fn resolve(&self, relative: &str) -> PathBuf {
        self.data_root.join(relative)
    }
}
