class_name DriveHUD
extends Control
## Driving HUD: tachometer with live rev limit, speed, gear, warnings, and the top bar.
## Portrait puts the gauge at the top (thumbs cover the bottom); landscape puts it bottom-centre.

signal bench_pressed
signal reset_pressed
signal camera_pressed
signal gearbox_toggled(auto: bool)
signal assists_toggled(on: bool)

var car: CarController
var _bar: HBoxContainer
var _gearbox_btn: Button
var _assist_btn: Button


func _ready() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_bar = HBoxContainer.new()
	_bar.add_theme_constant_override("separation", 8)
	add_child(_bar)
	_bar.add_child(_button("Bench", func() -> void: bench_pressed.emit()))
	_bar.add_child(_button("Reset", func() -> void: reset_pressed.emit()))
	_bar.add_child(_button("View", func() -> void: camera_pressed.emit()))
	_gearbox_btn = _button("Auto", _on_gearbox)
	_bar.add_child(_gearbox_btn)
	_assist_btn = _button("Assists: ON", _on_assists)
	_bar.add_child(_assist_btn)
	UIManager.layout_changed.connect(func(_p: bool) -> void: _layout())
	resized.connect(_layout)
	_layout()


func sync_buttons(auto: bool, assists: bool) -> void:
	_gearbox_btn.text = "Auto" if auto else "Manual"
	_assist_btn.text = "Assists: ON" if assists else "Assists: OFF"


func _button(text: String, cb: Callable) -> Button:
	var b := Button.new()
	b.text = text
	b.custom_minimum_size = Vector2(0, 52)
	b.focus_mode = Control.FOCUS_NONE
	b.pressed.connect(cb)
	return b


func _on_gearbox() -> void:
	var auto := _gearbox_btn.text != "Auto"
	gearbox_toggled.emit(auto)


func _on_assists() -> void:
	var on := _assist_btn.text != "Assists: ON"
	assists_toggled.emit(on)


func _layout() -> void:
	var m := UIManager.safe_margins()
	_bar.position = Vector2(float(m["left"]) + 12.0, float(m["top"]) + 10.0)
	_bar.size = Vector2(size.x - float(m["left"]) - float(m["right"]) - 24.0, 52)
	# Portrait: hide less important buttons to keep targets thumb-sized.
	_assist_btn.visible = not UIManager.is_portrait
	_gearbox_btn.visible = not UIManager.is_portrait
	queue_redraw()


func _process(_delta: float) -> void:
	queue_redraw()


func _draw() -> void:
	if car == null or not is_instance_valid(car) or car.spec == null:
		return
	var font := ThemeDB.fallback_font
	var m := UIManager.safe_margins()
	var r := 92.0
	var centre: Vector2
	if UIManager.is_portrait:
		centre = Vector2(size.x * 0.5, float(m["top"]) + 80.0 + r)
	else:
		centre = Vector2(size.x * 0.5, size.y - float(m["bottom"]) - r - 18.0)
	var limit := car.spec.engine.rev_limit
	var max_rpm := ceilf((limit + 500.0) / 1000.0) * 1000.0
	var a0 := deg_to_rad(140.0)
	var a1 := deg_to_rad(400.0)
	draw_circle(centre, r + 8.0, Color(0, 0, 0, 0.55))
	draw_arc(centre, r, a0, a1, 48, Color(1, 1, 1, 0.25), 6.0)
	var red_a := lerpf(a0, a1, limit / max_rpm)
	draw_arc(centre, r, red_a, a1, 16, Color(1, 0.15, 0.1, 0.8), 6.0)
	var rpm_a := lerpf(a0, a1, clampf(car.engine_rpm / max_rpm, 0.0, 1.0))
	var needle_col := Color(1, 0.2, 0.15) if car.limiter_active else Color(1, 0.6, 0.15)
	draw_arc(centre, r - 8.0, a0, rpm_a, 48, needle_col, 8.0)
	for k in range(0, int(max_rpm / 1000.0) + 1):
		var a := lerpf(a0, a1, k * 1000.0 / max_rpm)
		var p := centre + Vector2(cos(a), sin(a)) * (r - 26.0)
		draw_string(font, p - Vector2(5, -6), str(k), HORIZONTAL_ALIGNMENT_LEFT, -1, 15, Color(1, 1, 1, 0.6))
	var kmh := int(absf(car.speed_ms) * 3.6)
	var sp := str(kmh)
	var sw := font.get_string_size(sp, HORIZONTAL_ALIGNMENT_LEFT, -1, 40).x
	draw_string(font, centre + Vector2(-sw / 2.0, 6), sp, HORIZONTAL_ALIGNMENT_LEFT, -1, 40, Color.WHITE)
	draw_string(font, centre + Vector2(-16, 28), "km/h", HORIZONTAL_ALIGNMENT_LEFT, -1, 14, Color(1, 1, 1, 0.6))
	var g := car.gear_label()
	draw_string(font, centre + Vector2(-10, 66), g, HORIZONTAL_ALIGNMENT_LEFT, -1, 32, Color(1, 0.75, 0.3))

	# Coolant temperature and boost
	var info_y := centre.y + r + 56.0 if UIManager.is_portrait else centre.y - r - 56.0
	var tc := car.coolant_c
	var tcol := Color(0.5, 0.8, 1.0) if tc < 80.0 else (Color(0.6, 1.0, 0.6) if tc < 105.0 else (Color(1.0, 0.75, 0.2) if tc < CarController.OVERHEAT_C else Color(1, 0.25, 0.2)))
	var info := "TEMP %d°C" % int(tc)
	if car.spec.engine.induction != EngineModel.Induction.NA:
		info += "    BOOST %+.2f bar" % (car.boost_bar if car.throttle > 0.05 else -0.5 * (1.0 - car.throttle))
	var iw := font.get_string_size(info, HORIZONTAL_ALIGNMENT_LEFT, -1, 18).x
	draw_string(font, Vector2(size.x * 0.5 - iw / 2.0, info_y), info, HORIZONTAL_ALIGNMENT_LEFT, -1, 18, tcol)

	var warn: PackedStringArray = []
	if car.overheating:
		warn.append("OVERHEAT — power reduced")
	if not car.spec.drivable:
		warn.append("NOT DRIVABLE — open the Bench")
	if car.clutch_slipping and absf(car.speed_ms) > 4.0:
		warn.append("CLUTCH SLIP")
	if car.limiter_active:
		warn.append("LIMITER")
	if car.wheelspin and car.traction_control:
		warn.append("TC")
	var wy := centre.y + r + 30.0 if UIManager.is_portrait else centre.y - r - 26.0
	var wtxt := "  ".join(warn)
	var ww := font.get_string_size(wtxt, HORIZONTAL_ALIGNMENT_LEFT, -1, 20).x
	draw_string(font, Vector2(size.x * 0.5 - ww / 2.0, wy), wtxt, HORIZONTAL_ALIGNMENT_LEFT, -1, 20, Color(1, 0.4, 0.3))
