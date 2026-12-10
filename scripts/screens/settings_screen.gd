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
	c.toggled.connect(func(on: bool) -> void: SaveManager.set_setting(key, on))
	content.add_child(c)


func _career(d: String) -> void:
	if confirm_diff != d:
		confirm_diff = d
		rebuild()
		return
	confirm_diff = ""
	GameState.new_career(d)
	goto("menu")
