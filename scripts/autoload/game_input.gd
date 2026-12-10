extends Node
## GameInput (autoload)
## One place that turns keyboard, Xbox-style gamepads and racing wheels (Logitech G27 and similar)
## into driving inputs.
## - Keyboard: InputMap actions.
## - Gamepads that SDL recognises (Xbox, PlayStation, ...): read directly; buttons are re-emitted as
##   actions so menus and "just pressed" checks work the same everywhere. Rumble supported.
## - Wheels: raw axes/buttons through a calibration profile (Settings → Wheel setup). Absolute
##   steering angle, three pedals, paddles and an optional H-shifter. (Godot has no force-feedback
##   API for wheels, so there's no FFB.)

signal device_changed(kind: String)

const KEYS := {
	"accelerate": [KEY_W, KEY_UP],
	"brake": [KEY_S, KEY_DOWN],
	"steer_left": [KEY_A, KEY_LEFT],
	"steer_right": [KEY_D, KEY_RIGHT],
	"handbrake": [KEY_SPACE],
	"shift_up": [KEY_E],
	"shift_down": [KEY_Q],
	"reset_car": [KEY_R],
	"toggle_camera": [KEY_C],
	"interact": [KEY_F, KEY_ENTER],
	"pause": [KEY_ESCAPE, KEY_P],
	"tab_prev": [KEY_BRACKETLEFT],
	"tab_next": [KEY_BRACKETRIGHT],
}
## Xbox layout (SDL button indices) -> action.
const PAD_BUTTONS := {
	JOY_BUTTON_RIGHT_SHOULDER: "shift_up", JOY_BUTTON_LEFT_SHOULDER: "shift_down", JOY_BUTTON_A: "handbrake",
	JOY_BUTTON_X: "interact", JOY_BUTTON_Y: "toggle_camera", JOY_BUTTON_BACK: "reset_car", JOY_BUTTON_START: "pause",
}
const WHEEL_WORDS := ["wheel", "g27", "g29", "g920", "g923", "g25", "driving force", "momo", "thrustmaster", "fanatec", "racing"]
## Sensible starting point for a Logitech G27 on Windows (DirectInput axis order). Calibrate to be sure.
const G27_DEFAULT := {"steer_axis": 0, "steer_invert": false, "range_deg": 900.0,
	"throttle_axis": 1, "throttle_rest": 1.0, "throttle_full": -1.0,
	"brake_axis": 5, "brake_rest": 1.0, "brake_full": -1.0,
	"clutch_axis": 6, "clutch_rest": 1.0, "clutch_full": -1.0,
	"btn_up": 4, "btn_down": 5, "h_gears": {}, "use_clutch": true}

var kind := "keyboard"      # last used: keyboard / gamepad / wheel / touch
var pad := -1
var wheel := -1
var wheel_cfg: Dictionary = {}
var pad_deadzone := 0.12
var pad_curve := 1.6


func _ready() -> void:
	for action: String in KEYS.keys():
		if not InputMap.has_action(action):
			InputMap.add_action(action, 0.2)
		for k in KEYS[action]:
			var ev := InputEventKey.new()
			ev.physical_keycode = k
			InputMap.action_add_event(action, ev)
	Input.joy_connection_changed.connect(func(_d: int, _c: bool) -> void: refresh_devices())
	refresh_devices()


func refresh_devices() -> void:
	pad = -1
	wheel = -1
	var saved: Variant = SaveManager.setting("wheel", {})
	wheel_cfg = saved if saved is Dictionary else {}
	for d in Input.get_connected_joypads():
		if is_wheel(d):
			if wheel < 0:
				wheel = d
		elif pad < 0:
			pad = d
	if wheel >= 0 and wheel_cfg.is_empty():
		wheel_cfg = G27_DEFAULT.duplicate(true)
	device_changed.emit(kind)


func is_wheel(device: int) -> bool:
	var n := Input.get_joy_name(device).to_lower()
	for w: String in WHEEL_WORDS:
		if n.contains(w):
			return true
	return false


func has_wheel() -> bool:
	return wheel >= 0


func _input(event: InputEvent) -> void:
	if event is InputEventKey:
		_set_kind("keyboard")
	elif event is InputEventScreenTouch:
		_set_kind("touch")
	elif event is InputEventJoypadMotion:
		var jm := event as InputEventJoypadMotion
		if absf(jm.axis_value) > 0.35:
			_set_kind("wheel" if jm.device == wheel else "gamepad")
	elif event is InputEventJoypadButton:
		var jb := event as InputEventJoypadButton
		_set_kind("wheel" if jb.device == wheel else "gamepad")
		var action := ""
		if jb.device == wheel:
			if jb.button_index == int(wheel_cfg.get("btn_up", -1)):
				action = "shift_up"
			elif jb.button_index == int(wheel_cfg.get("btn_down", -1)):
				action = "shift_down"
		elif PAD_BUTTONS.has(jb.button_index):
			action = PAD_BUTTONS[jb.button_index]
		if action != "":
			var a := InputEventAction.new()
			a.action = action
			a.pressed = jb.pressed
			a.strength = 1.0 if jb.pressed else 0.0
			Input.parse_input_event(a)


func _set_kind(k: String) -> void:
	if k != kind:
		kind = k
		device_changed.emit(kind)


# --- Driving inputs -------------------------------------------------------------------------

func _pedal(axis_key: String) -> float:
	if wheel < 0 or not wheel_cfg.has(axis_key + "_axis"):
		return 0.0
	var v := Input.get_joy_axis(wheel, int(wheel_cfg[axis_key + "_axis"]))
	var rest := float(wheel_cfg.get(axis_key + "_rest", 1.0))
	var full := float(wheel_cfg.get(axis_key + "_full", -1.0))
	if is_equal_approx(rest, full):
		return 0.0
	return clampf((v - rest) / (full - rest), 0.0, 1.0)


func _pad_axis(axis: JoyAxis) -> float:
	if pad < 0:
		return 0.0
	return Input.get_joy_axis(pad, axis)


func throttle() -> float:
	var v := Input.get_action_strength("accelerate")
	v = maxf(v, _pad_axis(JOY_AXIS_TRIGGER_RIGHT))
	v = maxf(v, _pedal("throttle"))
	return clampf(v, 0.0, 1.0)


func brake() -> float:
	var v := Input.get_action_strength("brake")
	v = maxf(v, _pad_axis(JOY_AXIS_TRIGGER_LEFT))
	v = maxf(v, _pedal("brake"))
	return clampf(v, 0.0, 1.0)


## Clutch pedal travel 0..1, or -1 when there's no pedal in use (automatic clutch).
func clutch() -> float:
	if wheel < 0 or not bool(wheel_cfg.get("use_clutch", false)) or not wheel_cfg.has("clutch_axis"):
		return -1.0
	return _pedal("clutch")


func handbrake() -> bool:
	return Input.is_action_pressed("handbrake")


## Steering for keyboard/gamepad: -1..1, positive = left. Gamepad stick gets a response curve.
func steer_digital() -> float:
	var v := Input.get_action_strength("steer_left") - Input.get_action_strength("steer_right")
	var x := -_pad_axis(JOY_AXIS_LEFT_X)
	if absf(x) > pad_deadzone:
		var n := (absf(x) - pad_deadzone) / (1.0 - pad_deadzone)
		v = signf(x) * pow(n, pad_curve) if absf(v) < 0.01 else v
	return clampf(v, -1.0, 1.0)


## True when steering should come from the wheel's absolute angle.
func wheel_steering() -> bool:
	return wheel >= 0 and kind == "wheel"


## Steering wheel angle in degrees, positive = left.
func wheel_angle_deg() -> float:
	if wheel < 0:
		return 0.0
	var v := Input.get_joy_axis(wheel, int(wheel_cfg.get("steer_axis", 0)))
	if bool(wheel_cfg.get("steer_invert", false)):
		v = -v
	return -v * float(wheel_cfg.get("range_deg", 900.0)) * 0.5


## H-shifter: gear selected by a held shifter button (-1 reverse, 1..6), 0 when in neutral,
## or -99 when there's no H-shifter configured.
func h_gear() -> int:
	if wheel < 0:
		return -99
	var map: Dictionary = wheel_cfg.get("h_gears", {})
	if map.is_empty():
		return -99
	for g in map.keys():
		if Input.is_joy_button_pressed(wheel, int(map[g])):
			return int(String(g)) if g is String else int(g)
	return 0


func rumble(weak: float, strong: float, seconds: float) -> void:
	if pad >= 0 and kind == "gamepad" and bool(SaveManager.setting("rumble", true)):
		Input.start_joy_vibration(pad, clampf(weak, 0.0, 1.0), clampf(strong, 0.0, 1.0), seconds)


## Releases every driving action (used when pausing or switching screens).
func release_all() -> void:
	for action: String in KEYS.keys():
		Input.action_release(action)


func save_wheel(cfg: Dictionary) -> void:
	wheel_cfg = cfg
	SaveManager.set_setting("wheel", cfg)
