//! The event format, defined in contracts/event.schema.json.

use serde::Serialize;
use serde_json::Value;

/// One recorded observation, as written to events.jsonl.
#[derive(Clone, Debug, Serialize)]
pub struct Event {
    pub id: String,
    pub start: String,
    #[serde(skip_serializing_if = "Option::is_none")]
    pub end: Option<String>,
    pub tz: String,
    pub utc_offset_min: i32,
    pub device_id: String,
    pub device_name: String,
    pub platform: String,
    pub app_version: String,
    pub source: String,
    pub signal: String,
    pub value: Value,
    #[serde(skip_serializing_if = "Option::is_none")]
    pub unit: Option<String>,
    #[serde(skip_serializing_if = "Option::is_none")]
    pub confidence: Option<f64>,
    #[serde(skip_serializing_if = "Option::is_none")]
    pub file: Option<String>,
    #[serde(skip_serializing_if = "Option::is_none")]
    pub data: Option<Value>,
}

/// What a caller gives to record an event. The store adds the rest.
#[derive(Clone, Debug, Default)]
pub struct EventInput {
    pub source: String,
    pub signal: String,
    pub value: Option<Value>,
    pub unit: Option<String>,
    /// Epoch milliseconds. The current time when empty.
    pub start_ms: Option<i64>,
    pub end_ms: Option<i64>,
    pub confidence: Option<f64>,
    /// Path of an attached file, relative to the data root.
    pub file: Option<String>,
    pub data: Option<Value>,
    /// Local time zone name, for example "CET".
    pub tz: String,
    pub utc_offset_min: i32,
}
