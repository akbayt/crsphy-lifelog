use lifelog_core::{Device, EventInput, Store};
use serde_json::{json, Value};

fn store(root: &std::path::Path) -> Store {
    Store::new(
        root.to_path_buf(),
        Device { id: "device-1".into(), name: "test".into() },
        "macos".into(),
        "0.1.0".into(),
    )
}

fn input(source: &str, signal: &str, value: Value, start_ms: i64) -> EventInput {
    EventInput {
        source: source.into(),
        signal: signal.into(),
        value: Some(value),
        start_ms: Some(start_ms),
        tz: "CET".into(),
        utc_offset_min: 60,
        ..Default::default()
    }
}

// 2026-11-29T23:30:00Z
const T: i64 = 1_795_995_000_000;

#[test]
fn appends_events_to_the_daily_file_of_their_source() {
    let dir = tempfile::tempdir().unwrap();
    let s = store(dir.path());
    s.record(EventInput { unit: Some("%".into()), ..input("device", "battery_level", json!(80), T) }).unwrap();
    s.record(input("device", "network", json!("wifi"), T)).unwrap();

    let file = dir.path().join("raw/device-1/device/2026-11-29/events.jsonl");
    let lines: Vec<Value> = std::fs::read_to_string(file)
        .unwrap()
        .lines()
        .map(|l| serde_json::from_str(l).unwrap())
        .collect();
    assert_eq!(lines.len(), 2);
    assert_eq!(lines[0]["signal"], "battery_level");
    assert_eq!(lines[0]["value"], 80);
    assert_eq!(lines[0]["unit"], "%");
    assert_eq!(lines[0]["start"], "2026-11-29T23:30:00.000Z");
    assert_eq!(lines[0]["device_id"], "device-1");
}

#[test]
fn an_event_has_only_the_fields_of_the_contract_and_all_required_ones() {
    let dir = tempfile::tempdir().unwrap();
    let s = store(dir.path());
    let event = serde_json::to_value(s.record(input("note", "text", json!("drank water"), T)).unwrap()).unwrap();

    let schema: Value = serde_json::from_str(
        &std::fs::read_to_string(concat!(env!("CARGO_MANIFEST_DIR"), "/../contracts/event.schema.json")).unwrap(),
    )
    .unwrap();
    let keys: Vec<&String> = event.as_object().unwrap().keys().collect();
    for required in schema["required"].as_array().unwrap() {
        assert!(event.get(required.as_str().unwrap()).is_some(), "missing {required}");
    }
    for key in keys {
        assert!(schema["properties"].get(key).is_some(), "not in the contract: {key}");
    }
}

#[test]
fn attachment_paths_sit_next_to_the_events_of_their_day() {
    let dir = tempfile::tempdir().unwrap();
    // 2026-11-29T08:05:03Z
    let rel = store(dir.path()).attachment_path("narration", 1_795_939_503_000, "m4a");
    assert_eq!(rel, "raw/device-1/narration/2026-11-29/2026-11-29T08-05-03.000Z.m4a");
}
