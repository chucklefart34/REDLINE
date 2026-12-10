class_name SettingsScreen
extends Screen
## Driving options, career difficulty and the history of past runs.

static var confirm_diff := ""


func build_content() -> void:
	header("SETTINGS", "menu")
	content.add_child(UITheme.button("Controls · Xbox controller · Racing wheel setup", func() -> void: goto("controls"), 56))
	_toggle("Automatic gearbox (portrait is always automatic)", "auto_transmission", true)
	_toggle("Assists: traction control + ABS", "traction_control", true)
	_toggle("Speed blur", "motion_blur", not OS.has_feature("mobile"))
	_toggle("Show touch controls on non-touch screens", "touch_controls", false)
	sep()
	content.add_child(UITheme.label("GRAPHICS & PHONE", 20, UITheme.ACCENT))
	_choice("Graphics quality", "quality", Quality.level(), Quality.LEVELS, Quality.LABELS)
	_toggle("Battery saver (30 fps)", "battery_saver", false)
	_toggle("Haptic feedback (impacts, shifts)", "haptics", true)
	content.add_child(UITheme.label("TOUCH CONTROLS", 20, UITheme.ACCENT))
	_choice("Steering", "touch_steer", String(SaveManager.setting("touch_steer", "auto")), ["auto", "buttons", "slider", "tilt"],
		{"auto": "Auto (buttons portrait, slider landscape)", "buttons": "Buttons", "slider": "Drag slider", "tilt": "Tilt the phone"})
	_toggle("Invert tilt", "tilt_invert", false)
	_toggle("Left-handed layout (pedals on the left)", "touch_left_handed", false)
	_slider_setting("Control size", "touch_size", 0.7, 1.4, 1.0)
	_slider_setting("Control opacity", "touch_opacity", 0.25, 1.0, 1.0)
	sep()
	content.add_child(UITheme.label("NEW CAREER", 20, UITheme.ACCENT))
	content.add_child(UITheme.label("Current: %s. Starting a new career resets money, car and storage. Reputation and history stay." % GameState.difficulty.capitalize(), 15, Color(1, 1, 1, 0.65)))
	var info := {"standard": "Standard — insurance pays 30% when you lose a car; destroyed engines can be rebuilt.",
		"hardcore": "Hardcore — no insurance, lose 15% of your cash with the car; a destroyed engine ends the run.",
		"iron": "Iron Builder — harsher wear, lose 30% of your cash, and used cars' condition is hidden."}
	for d: String in ["standard", "hardcore", "iron"]:
		content.add_child(UITheme.label(String(info[d]), 15))
		var b := UITheme.button(("Tap again to confirm: new %s career" if confirm_diff == d else "Start new %s career") % d.capitalize(), _career.bind(d), 52)
		content.add_child(b)
	sep()
	content.add_child(UITheme.label("PAST RUNS", 20, UITheme.ACCENT))
	if GameState.history.is_empty():
		content.add_child(UITheme.label("None yet.", 15))
	for h: Dictionary in GameState.history:
		content.add_child(UITheme.label("#%d %s — %d races, %d wins, %s earned. %s" % [int(h.get("number", 0)), String(h.get("car", "")), int(h.get("races", 0)), int(h.get("wins", 0)), UITheme.money(int(h.get("earned", 0))), String(h.get("outcome", ""))], 15))


func _toggle(label: String, key: String, default_value: bool) -> void:
	var c := CheckButton.new()
	c.text = label
	c.button_pressed = bool(SaveManager.setting(key, default_value))
	c.custom_minimum_size = Vector2(0, 52)
	c.toggled.connect(_on_toggle.bind(key))
	content.add_child(c)


func _career(d: String) -> void:
	if confirm_diff != d:
		confirm_diff = d
		rebuild()
		return
	confirm_diff = ""
	GameState.new_career(d)
	goto("menu")


func _on_toggle(on: bool, key: String) -> void:
	SaveManager.set_setting(key, on)
	if key == "battery_saver":
		Quality.apply(get_viewport())


func _choice(label: String, key: String, current: String, options: Array, labels: Dictionary) -> void:
	var row := HBoxContainer.new()
	var l := UITheme.label(label, 16)
	l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(l)
	var ob := OptionButton.new()
	ob.custom_minimum_size = Vector2(260, 46)
	for i in options.size():
		ob.add_item(String(labels.get(options[i], options[i])))
		if String(options[i]) == current:
			ob.select(i)
	ob.item_selected.connect(_on_choice.bind(key, options))
	row.add_child(ob)
	content.add_child(row)


func _on_choice(i: int, key: String, options: Array) -> void:
	SaveManager.set_setting(key, String(options[i]))
	if key == "quality":
		Quality.apply(get_viewport())


func _slider_setting(label: String, key: String, lo: float, hi: float, default_value: float) -> void:
	var row := HBoxContainer.new()
	var l := UITheme.label(label, 16)
	l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(l)
	var sl := HSlider.new()
	sl.min_value = lo
	sl.max_value = hi
	sl.step = 0.05
	sl.value = float(SaveManager.setting(key, default_value))
	sl.custom_minimum_size = Vector2(260, 40)
	sl.value_changed.connect(func(v: float) -> void: SaveManager.set_setting(key, v))
	row.add_child(sl)
	content.add_child(row)
