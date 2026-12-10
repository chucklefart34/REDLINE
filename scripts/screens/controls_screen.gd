class_name ControlsScreen
extends Screen
## Controller info and the racing-wheel calibration wizard (Logitech G27 and similar).
## The wizard watches every axis and button on the wheel, so it works whatever order the driver
## exposes them in: move a control and it's detected automatically.

const STEPS := [
	["rest", "Centre the wheel and take your feet off all pedals, then press Next."],
	["steer", "Turn the wheel fully to the LEFT."],
	["throttle", "Press the THROTTLE pedal all the way down."],
	["brake", "Press the BRAKE pedal all the way down."],
	["clutch", "Press the CLUTCH pedal all the way down (or Skip if you have none)."],
	["btn_up", "Pull the UPSHIFT paddle."],
	["btn_down", "Pull the DOWNSHIFT paddle."],
	["h1", "H-shifter: put it in 1st gear (or Skip to use paddles only)."],
	["h2", "H-shifter: 2nd gear."], ["h3", "H-shifter: 3rd gear."], ["h4", "H-shifter: 4th gear."],
	["h5", "H-shifter: 5th gear."], ["h6", "H-shifter: 6th gear (Skip if none)."], ["hR", "H-shifter: reverse."],
	["done", "Calibration complete."],
]

static var step := -1
static var cfg: Dictionary = {}
var _rest: Array[float] = []
var _status: Label


func build_content() -> void:
	header("CONTROLS", "settings")
	var pads := Input.get_connected_joypads()
	content.add_child(UITheme.label("Connected: " + (", ".join(PackedStringArray(pads.map(func(d: int) -> String: return "%s%s" % [Input.get_joy_name(d), " (wheel)" if GameInput.is_wheel(d) else ""]))) if not pads.is_empty() else "keyboard only"), 17, UITheme.MINT))
	if step < 0:
		_overview(pads)
	else:
		_wizard()


func _overview(pads: Array) -> void:
	content.add_child(UITheme.label("XBOX CONTROLLER", 22, UITheme.ACCENT))
	content.add_child(UITheme.label("RT throttle · LT brake · left stick steer · RB / LB shift up / down · A handbrake · X enter/interact · Y camera · View reset · Menu pause · B back. Rumble on wheelspin, limiter and crashes.", 16))
	var rumble := CheckButton.new()
	rumble.text = "Rumble"
	rumble.button_pressed = bool(SaveManager.setting("rumble", true))
	rumble.toggled.connect(func(on: bool) -> void: SaveManager.set_setting("rumble", on))
	content.add_child(rumble)
	sep()
	content.add_child(UITheme.label("RACING WHEEL (Logitech G27 and others)", 22, UITheme.ACCENT))
	content.add_child(UITheme.label("Install Logitech's driver, set the wheel to 900° in its software, then calibrate here once. Steering is absolute (15:1 rack); with the clutch pedal enabled the clutch is fully manual — you can stall and grind gears. Godot has no force-feedback API for wheels, so FFB isn't available.", 16))
	if GameInput.has_wheel():
		content.add_child(UITheme.label("Wheel: %s (%s)" % [Input.get_joy_name(GameInput.wheel), "calibrated" if not (SaveManager.setting("wheel", {}) as Dictionary).is_empty() else "default G27 profile"], 17, UITheme.MINT))
		content.add_child(UITheme.button("Calibrate wheel", _start_wizard, 56))
		var clutch := CheckButton.new()
		clutch.text = "Use clutch pedal (manual clutch)"
		clutch.button_pressed = bool(GameInput.wheel_cfg.get("use_clutch", true))
		clutch.toggled.connect(_set_cfg.bind("use_clutch"))
		content.add_child(clutch)
		var row := HBoxContainer.new()
		row.add_child(UITheme.label("Rotation", 18))
		var sl := HSlider.new()
		sl.min_value = 180
		sl.max_value = 1080
		sl.step = 10
		sl.value = float(GameInput.wheel_cfg.get("range_deg", 900.0))
		sl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		sl.custom_minimum_size = Vector2(0, 44)
		var val := UITheme.label("%d°" % int(sl.value), 18, UITheme.MINT)
		sl.value_changed.connect(func(v: float) -> void: val.text = "%d°" % int(v))
		sl.drag_ended.connect(func(_c: bool) -> void: _set_cfg(sl.value, "range_deg"))
		row.add_child(sl)
		row.add_child(val)
		content.add_child(row)
	else:
		content.add_child(UITheme.label("No wheel detected. If your wheel is connected but not listed as a wheel, pick it:", 16, Color(1, 1, 1, 0.65)))
		for d in pads:
			content.add_child(UITheme.button("Use \"%s\" as my wheel" % Input.get_joy_name(d), _force_wheel.bind(d), 50))


func _set_cfg(value: Variant, key: String) -> void:
	var c := GameInput.wheel_cfg.duplicate(true)
	c[key] = value
	GameInput.save_wheel(c)


func _force_wheel(d: int) -> void:
	GameInput.wheel = d
	if GameInput.pad == d:
		GameInput.pad = -1
	if GameInput.wheel_cfg.is_empty():
		GameInput.wheel_cfg = GameInput.G27_DEFAULT.duplicate(true)
	rebuild()


func _start_wizard() -> void:
	step = 0
	cfg = GameInput.wheel_cfg.duplicate(true)
	cfg["h_gears"] = {}
	rebuild()


func _wizard() -> void:
	var s: Array = STEPS[step]
	content.add_child(UITheme.label("WHEEL SETUP  %d / %d" % [step + 1, STEPS.size()], 22, UITheme.ACCENT))
	content.add_child(UITheme.label(String(s[1]), 24))
	_status = UITheme.label("", 18, UITheme.MINT)
	content.add_child(_status)
	var row := HBoxContainer.new()
	if String(s[0]) == "done":
		row.add_child(UITheme.button("Save", _finish, 56))
	else:
		if String(s[0]) == "rest":
			row.add_child(UITheme.button("Next", _capture_rest, 56))
		else:
			row.add_child(UITheme.button("Skip", _next, 56))
		row.add_child(UITheme.button("Cancel", _cancel, 56))
	content.add_child(row)


func _cancel() -> void:
	step = -1
	rebuild()


func _capture_rest() -> void:
	_rest.clear()
	for a in 10:
		_rest.append(Input.get_joy_axis(GameInput.wheel, a))
	cfg["_rest"] = _rest
	_next()


func _next() -> void:
	step += 1
	rebuild()


func _finish() -> void:
	cfg.erase("_rest")
	GameInput.save_wheel(cfg)
	step = -1
	rebuild()


func _process(_delta: float) -> void:
	if step < 0 or GameInput.wheel < 0 or not cfg.has("_rest"):
		return
	var key := String(STEPS[step][0])
	if not key in ["steer", "throttle", "brake", "clutch"]:
		return
	var rest: Array = cfg["_rest"]
	var best := -1
	var best_d := 0.0
	for a in 10:
		if key != "steer" and a == int(cfg.get("steer_axis", -1)):
			continue
		if a in [int(cfg.get("throttle_axis", -1)), int(cfg.get("brake_axis", -1))] and key != "throttle" and key != "brake":
			continue
		var d := Input.get_joy_axis(GameInput.wheel, a) - float(rest[a])
		if absf(d) > absf(best_d):
			best_d = d
			best = a
	if _status != null:
		_status.text = "Detecting… axis %d moved %.2f" % [best, best_d] if best >= 0 else "Waiting for movement…"
	if best >= 0 and absf(best_d) > 0.8:
		if key == "steer":
			cfg["steer_axis"] = best
			cfg["steer_invert"] = best_d > 0.0
		else:
			cfg[key + "_axis"] = best
			cfg[key + "_rest"] = float(rest[best])
			cfg[key + "_full"] = float(rest[best]) + best_d
			if key == "clutch":
				cfg["use_clutch"] = true
		_next()


func _input(event: InputEvent) -> void:
	if step < 0 or not event is InputEventJoypadButton:
		return
	var jb := event as InputEventJoypadButton
	if jb.device != GameInput.wheel or not jb.pressed:
		return
	var key := String(STEPS[step][0])
	if key == "btn_up" or key == "btn_down":
		cfg[key] = jb.button_index
		_next()
	elif key.begins_with("h") and key.length() == 2:
		var g := -1 if key == "hR" else int(key.substr(1))
		var hg: Dictionary = cfg.get("h_gears", {})
		hg[str(g)] = jb.button_index
		cfg["h_gears"] = hg
		_next()
