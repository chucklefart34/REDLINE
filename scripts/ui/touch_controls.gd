class_name TouchControls
extends Control
## Multi-touch driving controls with separate portrait and landscape layouts.
## Portrait: simplified one-thumb-per-side buttons, automatic gearbox.
## Landscape: analogue steering pad, pressure-style pedals, shifter and handbrake.
## Touches are tracked by finger index so steering and pedals work simultaneously.

var manual_shifting := false
var zones: Dictionary = {}          # name -> Rect2
var analog_steer := false
var _touch_zone: Dictionary = {}    # finger index -> zone name
var _steer_origin: Dictionary = {}  # finger index -> start x
var _pressed: Dictionary = {}       # zone name -> true

const ACTIONS := {
	"left": "steer_left", "right": "steer_right", "gas": "accelerate", "brake": "brake",
	"handbrake": "handbrake", "up": "shift_up", "down": "shift_down",
}
const LABELS := {"left": "◀", "right": "▶", "gas": "GAS", "brake": "BRAKE", "handbrake": "E-BRAKE", "up": "▲", "down": "▼", "steer": "STEER"}


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	UIManager.layout_changed.connect(func(_p: bool) -> void: relayout())
	resized.connect(relayout)
	relayout()


## Steering: "auto" (buttons in portrait, drag slider in landscape), "buttons", "slider", "tilt".
func steer_mode() -> String:
	var m := String(SaveManager.setting("touch_steer", "auto"))
	if m == "auto":
		return "buttons" if UIManager.is_portrait else "slider"
	return m


func relayout() -> void:
	_release_all()
	zones.clear()
	var s := size
	if s.x <= 0.0:
		return
	var m := UIManager.safe_margins()
	var l := float(m["left"]) + 16.0
	var r := s.x - float(m["right"]) - 16.0
	var bottom := s.y - float(m["bottom"]) - 16.0
	var k := clampf(float(SaveManager.setting("touch_size", 1.0)), 0.7, 1.4)
	var mode := steer_mode()
	if UIManager.is_portrait:
		analog_steer = false
		var h := s.y * 0.17 * k
		var w := (r - l) * 0.24 * minf(k, 1.15)
		if mode != "tilt":
			zones["left"] = Rect2(l, bottom - h, w, h)
			zones["right"] = Rect2(l + w + 10.0, bottom - h, w, h)
		zones["brake"] = Rect2(r - w * 2.0 - 10.0, bottom - h * 0.75, w, h * 0.75)
		zones["gas"] = Rect2(r - w, bottom - h * 1.15, w, h * 1.15)
	else:
		analog_steer = mode == "slider"
		var h := s.y * 0.42 * k
		if mode == "slider":
			zones["steer"] = Rect2(l, bottom - h, s.x * 0.3, h)
		elif mode == "buttons":
			var bw := s.x * 0.12 * k
			zones["left"] = Rect2(l, bottom - h * 0.5, bw, h * 0.5)
			zones["right"] = Rect2(l + bw + 12.0, bottom - h * 0.5, bw, h * 0.5)
		var pw := s.x * 0.11 * k
		zones["gas"] = Rect2(r - pw, bottom - h, pw, h)
		zones["brake"] = Rect2(r - pw * 2.0 - 12.0, bottom - h * 0.7, pw, h * 0.7)
		zones["handbrake"] = Rect2(r - pw * 3.0 - 24.0, bottom - h * 0.35, pw, h * 0.35)
		if manual_shifting:
			zones["up"] = Rect2(r - pw * 2.0 - 12.0, bottom - h - 4.0, pw, h * 0.26)
			zones["down"] = Rect2(r - pw * 3.0 - 24.0, bottom - h * 0.35 - h * 0.3 - 8.0, pw, h * 0.26)
	# Left-handed: mirror everything.
	if bool(SaveManager.setting("touch_left_handed", false)):
		for z: String in zones.keys():
			var rc: Rect2 = zones[z]
			zones[z] = Rect2(s.x - rc.position.x - rc.size.x, rc.position.y, rc.size.x, rc.size.y)
	queue_redraw()


## Tilt steering: phone held in landscape, tilt like a wheel. Uses gravity from the
## accelerometer; 25 degrees of tilt = full lock, with a small dead zone.
func _process(_delta: float) -> void:
	if not is_visible_in_tree() or steer_mode() != "tilt":
		return
	var g := Input.get_accelerometer()
	if g.length() < 1.0:
		return
	var tilt := atan2(g.y, -g.x) if not UIManager.is_portrait else atan2(g.x, -g.y)
	var amount := clampf(rad_to_deg(tilt) / 25.0, -1.0, 1.0)
	if absf(amount) < 0.06:
		amount = 0.0
	if bool(SaveManager.setting("tilt_invert", false)):
		amount = -amount
	Input.action_release("steer_left")
	Input.action_release("steer_right")
	if amount < 0.0:
		Input.action_press("steer_left", -amount)
	elif amount > 0.0:
		Input.action_press("steer_right", amount)


func _input(event: InputEvent) -> void:
	if not is_visible_in_tree():
		return
	if event is InputEventScreenTouch:
		var st := event as InputEventScreenTouch
		if st.pressed:
			var z := _zone_at(st.position)
			if z != "":
				_touch_zone[st.index] = z
				if z == "steer":
					_steer_origin[st.index] = st.position.x
				else:
					_press(z, 1.0)
				get_viewport().set_input_as_handled()
		elif _touch_zone.has(st.index):
			var z2: String = _touch_zone[st.index]
			_touch_zone.erase(st.index)
			if z2 == "steer":
				_steer_origin.erase(st.index)
				Input.action_release("steer_left")
				Input.action_release("steer_right")
				_pressed.erase("steer")
			else:
				_release(z2)
			get_viewport().set_input_as_handled()
	elif event is InputEventScreenDrag:
		var sd := event as InputEventScreenDrag
		if _touch_zone.get(sd.index, "") == "steer":
			var dx := sd.position.x - float(_steer_origin[sd.index])
			var amount := clampf(dx / (zones["steer"].size.x * 0.4), -1.0, 1.0)
			Input.action_release("steer_left")
			Input.action_release("steer_right")
			if amount < -0.02:
				Input.action_press("steer_left", -amount)
			elif amount > 0.02:
				Input.action_press("steer_right", amount)
			_pressed["steer"] = amount
			queue_redraw()
			get_viewport().set_input_as_handled()


func _zone_at(p: Vector2) -> String:
	for z: String in zones.keys():
		var rect: Rect2 = zones[z]
		if rect.grow(8.0).has_point(p):
			return z
	return ""


func _press(z: String, strength: float) -> void:
	if ACTIONS.has(z):
		Input.action_press(ACTIONS[z], strength)
	_pressed[z] = true
	queue_redraw()


func _release(z: String) -> void:
	if ACTIONS.has(z):
		Input.action_release(ACTIONS[z])
	_pressed.erase(z)
	queue_redraw()


func _release_all() -> void:
	for z: String in _pressed.keys():
		if ACTIONS.has(z):
			Input.action_release(ACTIONS[z])
	Input.action_release("steer_left")
	Input.action_release("steer_right")
	_pressed.clear()
	_touch_zone.clear()
	_steer_origin.clear()


func _draw() -> void:
	var font := UITheme.font_button()
	var alpha := clampf(float(SaveManager.setting("touch_opacity", 1.0)), 0.25, 1.0)
	modulate.a = alpha
	for z: String in zones.keys():
		var rect: Rect2 = zones[z]
		var active := _pressed.has(z)
		var col := Color(1, 1, 1, 0.2 if active else 0.08)
		if z == "gas":
			col = Color(0.2, 0.9, 0.4, 0.35 if active else 0.16)
		elif z == "brake":
			col = Color(1.0, 0.25, 0.2, 0.35 if active else 0.16)
		draw_rect(rect, col, true)
		draw_rect(rect, Color(1, 1, 1, 0.35), false, 2.0)
		var label: String = LABELS.get(z, z)
		var fs := 26 if label.length() <= 2 else 20
		var tw := font.get_string_size(label, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
		draw_string(font, rect.get_center() + Vector2(-tw / 2.0, fs * 0.35), label, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, Color(1, 1, 1, 0.8))
		if z == "steer":
			var amt := float(_pressed.get("steer", 0.0))
			var c := rect.get_center()
			draw_line(Vector2(rect.position.x + 20, c.y + 40), Vector2(rect.end.x - 20, c.y + 40), Color(1, 1, 1, 0.3), 3.0)
			draw_circle(Vector2(c.x + amt * (rect.size.x / 2.0 - 30.0), c.y + 40), 16.0, Color(1, 0.6, 0.1, 0.8))
