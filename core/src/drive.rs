//! Google Drive implementation of [`RemoteStore`], with the Drive REST API v3.

use std::path::Path;

use anyhow::{anyhow, Result};
use serde_json::{json, Value};

use crate::auth::Auth;
use crate::sync::RemoteStore;

const FILES: &str = "https://www.googleapis.com/drive/v3/files";
const UPLOAD: &str = "https://www.googleapis.com/upload/drive/v3/files";
const FOLDER: &str = "application/vnd.google-apps.folder";

pub struct DriveRemote<'a> {
    auth: &'a Auth,
}

impl<'a> DriveRemote<'a> {
    pub fn new(auth: &'a Auth) -> Self {
        Self { auth }
    }

    fn bearer(&self) -> Result<String> {
        Ok(format!("Bearer {}", self.auth.access_token()?))
    }
}

fn id_of(value: Value) -> Result<String> {
    value["id"].as_str().map(str::to_string).ok_or_else(|| anyhow!("Drive returned no file ID"))
}

impl RemoteStore for DriveRemote<'_> {
    fn ensure_folder(&self, parent_id: &str, name: &str) -> Result<String> {
        let q = format!(
            "'{parent_id}' in parents and name = '{}' and mimeType = '{FOLDER}' and trashed = false",
            name.replace('\'', "\\'")
        );
        let found: Value = ureq::get(FILES)
            .set("Authorization", &self.bearer()?)
            .query("q", &q)
            .query("fields", "files(id)")
            .query("spaces", "drive")
            .call()?
            .into_json()?;
        if let Some(id) = found["files"].get(0).and_then(|f| f["id"].as_str()) {
            return Ok(id.to_string());
        }
        let created: Value = ureq::post(FILES)
            .set("Authorization", &self.bearer()?)
            .query("fields", "id")
            .send_json(json!({"name": name, "mimeType": FOLDER, "parents": [parent_id]}))?
            .into_json()?;
        id_of(created)
    }

    fn create_file(&self, parent_id: &str, name: &str, path: &Path) -> Result<String> {
        let boundary = format!("lifelog-{}", uuid::Uuid::new_v4().simple());
        let metadata = json!({"name": name, "parents": [parent_id]}).to_string();
        let mut body = format!(
            "--{boundary}\r\nContent-Type: application/json; charset=UTF-8\r\n\r\n{metadata}\r\n\
             --{boundary}\r\nContent-Type: application/octet-stream\r\n\r\n"
        )
        .into_bytes();
        body.extend(std::fs::read(path)?);
        body.extend(format!("\r\n--{boundary}--\r\n").into_bytes());
        let created: Value = ureq::post(UPLOAD)
            .set("Authorization", &self.bearer()?)
            .set("Content-Type", &format!("multipart/related; boundary={boundary}"))
            .query("uploadType", "multipart")
            .query("fields", "id")
            .send_bytes(&body)?
            .into_json()?;
        id_of(created)
    }

    fn update_file(&self, file_id: &str, path: &Path) -> Result<()> {
        ureq::patch(&format!("{UPLOAD}/{file_id}"))
            .set("Authorization", &self.bearer()?)
            .set("Content-Type", "application/octet-stream")
            .query("uploadType", "media")
            .send_bytes(&std::fs::read(path)?)?;
        Ok(())
    }
}
