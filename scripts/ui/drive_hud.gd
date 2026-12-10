class_name DriveHUD
extends Control
## HUD for driving (races and free roam). Gauges bottom-right in landscape (as in the reference
## shots), top-centre in portrait where thumbs cover the bottom. Race info top-left.

signal menu_pressed
signal reset_pressed
signal camera_pressed

var car: CarController
var gauges: AnalogGauges
var race_info := ""          # set by RaceManager each frame
var big_text := ""           # countdown / finish
var message := ""
var _message_t := 0.0
var _bar: HBoxContainer
## True when on-screen touch controls are shown (gauges move out of their way).
var touch_mode := false


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	gauges = AnalogGauges.new()
	add_child(gauges)
	_bar = HBoxContainer.new()
	_bar.add_theme_constant_override("separation", 8)
	add_child(_bar)
	_bar.add_child(_button("☰", func() -> void: menu_pressed.emit()))
	_bar.add_child(_button("Reset", func() -> void: reset_pressed.emit()))
	_bar.add_child(_button("View", func() -> void: camera_pressed.emit()))
	UIManager.layout_changed.connect(func(_p: bool) -> void: _layout())
	resized.connect(_layout)
	_layout()


func set_car(c: CarController) -> void:
	car = c
	gauges.car = c


func show_message(text: String, seconds: float = 4.0) -> void:
	message = text
	_message_t = seconds


func _button(text: String, cb: Callable) -> Button:
	var b := Button.new()
	b.text = text
	b.custom_minimum_size = Vector2(64, 52)
	b.focus_mode = Control.FOCUS_NONE
	b.pressed.connect(cb)
	return b


func relayout() -> void:
	_layout()


func _layout() -> void:
	var m := UIManager.safe_margins()
	var portrait := UIManager.is_portrait
	gauges.radius = clampf((size.x if portrait else size.y) * (0.11 if portrait else 0.115), 60.0, 120.0)
	var gs := gauges.gauge_size()
	gauges.size = gs
	if portrait:
		gauges.position = Vector2(size.x * 0.5 - gs.x * 0.5, float(m["top"]) + 72.0)
	elif touch_mode:
		# Between the steering pad (left 30%) and the pedals (right ~37%).
		gauges.radius = clampf(size.x * 0.32 / 4.3, 50.0, size.y * 0.13)
		gs = gauges.gauge_size()
		gauges.size = gs
		gauges.position = Vector2(size.x * 0.465 - gs.x * 0.5, size.y - float(m["bottom"]) - gs.y - 6.0)
	else:
		gauges.position = Vector2(size.x - float(m["right"]) - gs.x - 18.0, size.y - float(m["bottom"]) - gs.y - 10.0)
	_bar.position = Vector2(size.x - float(m["right"]) - 220.0, float(m["top"]) + 10.0)
	_bar.size = Vector2(210, 52)
	queue_redraw()


func _process(delta: float) -> void:
	_message_t = maxf(0.0, _message_t - delta)
	queue_redraw()


func _draw() -> void:
	var font := UITheme.font_heading()
	var m := UIManager.safe_margins()
	if race_info != "":
		var y := float(m["top"]) + 34.0
		for line in race_info.split("\n"):
			draw_string(font, Vector2(float(m["left"]) + 20.0, y + 2.0), line, HORIZONTAL_ALIGNMENT_LEFT, -1, 26, Color(0, 0, 0, 0.6))
			draw_string(font, Vector2(float(m["left"]) + 18.0, y), line, HORIZONTAL_ALIGNMENT_LEFT, -1, 26, Color(1, 0.92, 0.75))
			y += 32.0
	if big_text != "":
		var fs := 96
		var w := font.get_string_size(big_text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
		draw_string(font, Vector2(size.x * 0.5 - w * 0.5 + 3.0, size.y * 0.42 + 3.0), big_text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, Color(0, 0, 0, 0.6))
		draw_string(font, Vector2(size.x * 0.5 - w * 0.5, size.y * 0.42), big_text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, Color(1, 0.75, 0.3))
	var warn: PackedStringArray = []
	if _message_t > 0.0:
		warn.append(message)
	if car != null and is_instance_valid(car):
		if car.engine_dead:
			warn.append("ENGINE DEAD")
		elif car.overheating:
			warn.append("OVERHEATING — power reduced")
		if not car.spec.drivable:
			warn.append("NOT DRIVABLE — fix it in the garage")
	var wy := size.y * 0.25
	for t in warn:
		var fs2 := 24
		var tw := font.get_string_size(t, HORIZONTAL_ALIGNMENT_LEFT, -1, fs2).x
		draw_rect(Rect2(size.x * 0.5 - tw * 0.5 - 14.0, wy - 26.0, tw + 28.0, 36.0), Color(0, 0, 0, 0.55))
		draw_string(font, Vector2(size.x * 0.5 - tw * 0.5, wy), t, HORIZONTAL_ALIGNMENT_LEFT, -1, fs2, Color(1, 0.45, 0.35))
		wy += 42.0
