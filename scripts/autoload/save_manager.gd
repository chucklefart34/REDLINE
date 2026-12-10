extends Node
## SaveManager (autoload)
## Persistent JSON save with SHA-256 integrity check, atomic write and a backup copy.
## Saves automatically when iOS/Android pauses the app or the window closes.

const SAVE_PATH := "user://redline_save.json"
const BACKUP_PATH := "user://redline_save.bak"
const TMP_PATH := "user://redline_save.tmp"
const VERSION := 1

var data: Dictionary = {}


func _ready() -> void:
	data = _defaults()
	load_game()


func _defaults() -> Dictionary:
	return {
		"version": VERSION,
		"current_build": {},
		"settings": {"auto_transmission": true, "traction_control": true, "abs": true},
	}


func setting(key: String, default_value: Variant) -> Variant:
	var s: Dictionary = data.get("settings", {})
	return s.get(key, default_value)


func set_setting(key: String, value: Variant) -> void:
	var s: Dictionary = data.get("settings", {})
	s[key] = value
	data["settings"] = s
	save_game()


func save_game() -> bool:
	# Normalise through JSON once so the checksum is computed on exactly what will be read back.
	var payload: Variant = JSON.parse_string(JSON.stringify(data))
	var body := JSON.stringify(payload, "", true)
	var wrapper := {"payload": payload, "sha256": body.sha256_text()}
	var f := FileAccess.open(TMP_PATH, FileAccess.WRITE)
	if f == null:
		push_error("[SaveManager] cannot write save (%d)" % FileAccess.get_open_error())
		return false
	f.store_string(JSON.stringify(wrapper))
	f.close()
	var abs_save := ProjectSettings.globalize_path(SAVE_PATH)
	if FileAccess.file_exists(SAVE_PATH):
		DirAccess.copy_absolute(abs_save, ProjectSettings.globalize_path(BACKUP_PATH))
		DirAccess.remove_absolute(abs_save)
	var err := DirAccess.rename_absolute(ProjectSettings.globalize_path(TMP_PATH), abs_save)
	return err == OK


func load_game() -> bool:
	for path in [SAVE_PATH, BACKUP_PATH]:
		var loaded := _read_verified(path)
		if not loaded.is_empty():
			data = _defaults()
			data.merge(loaded, true)
			return true
	return false


func _read_verified(path: String) -> Dictionary:
	if not FileAccess.file_exists(path):
		return {}
	var f := FileAccess.open(path, FileAccess.READ)
	if f == null:
		return {}
	var parsed: Variant = JSON.parse_string(f.get_as_text())
	if not parsed is Dictionary or not parsed.has("payload"):
		push_warning("[SaveManager] %s is corrupt" % path)
		return {}
	var body := JSON.stringify(parsed["payload"], "", true)
	if body.sha256_text() != String(parsed.get("sha256", "")):
		push_warning("[SaveManager] %s failed its integrity check" % path)
		return {}
	var payload: Variant = parsed["payload"]
	return payload if payload is Dictionary else {}


func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_PAUSED or what == NOTIFICATION_WM_CLOSE_REQUEST:
		save_game()
