//! The identity of one installation. The ID is created at the first start
//! and never changes, so the data of each device stays separate.

use std::path::Path;

use anyhow::Result;
use serde::{Deserialize, Serialize};

#[derive(Clone, Debug, Serialize, Deserialize)]
pub struct Device {
    pub id: String,
    pub name: String,
}

impl Device {
    pub fn load_or_create(app_dir: &Path, platform: &str) -> Result<Self> {
        let file = app_dir.join("device.json");
        if file.exists() {
            return Ok(serde_json::from_str(&std::fs::read_to_string(file)?)?);
        }
        let device = Device { id: uuid::Uuid::new_v4().to_string(), name: platform.to_string() };
        device.save(app_dir)?;
        Ok(device)
    }

    pub fn save(&self, app_dir: &Path) -> Result<()> {
        std::fs::write(app_dir.join("device.json"), serde_json::to_string(self)?)?;
        Ok(())
    }
}
