//! This distribution's update identity. Pulling from the official FilmCraft can silently restore
//! its update repository or MSI upgrade code; either would let one product replace the other.

use filmcraft_ui_egui::UPDATE_APP;

/// The official FilmCraft MSI's upgrade code, which this distribution must never reuse.
const OFFICIAL_UPGRADE_CODE: &str = "31E6FB14-9DBC-41DD-B24B-26B71FB31B62";

#[test]
fn updates_do_not_come_from_the_official_repository() {
    let owner = UPDATE_APP.repo.split('/').next().unwrap_or_default();
    assert!(!owner.eq_ignore_ascii_case("storytold"), "update repository is official: {}", UPDATE_APP.repo);
    assert!(!owner.eq_ignore_ascii_case(craft_update::suite::FILMCRAFT.repo.split('/').next().unwrap_or_default()));
}

#[test]
fn msi_upgrade_code_differs_from_the_official_one() {
    let path = std::path::Path::new(env!("CARGO_MANIFEST_DIR")).join("../../packaging/windows/install-policy.json");
    let policy: serde_json::Value = serde_json::from_str(&std::fs::read_to_string(&path).unwrap()).unwrap();
    let code = policy["upgradeCode"].as_str().unwrap().trim_matches(['{', '}']);
    assert!(!code.eq_ignore_ascii_case(OFFICIAL_UPGRADE_CODE), "install-policy.json reuses the official upgrade code");
    let wxs = std::fs::read_to_string(path.with_file_name("filmcraft.wxs")).unwrap();
    assert!(!wxs.to_ascii_uppercase().contains(OFFICIAL_UPGRADE_CODE), "filmcraft.wxs reuses the official upgrade code");
}
