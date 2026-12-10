extends Node
## GameInput (autoload)
## Registers input actions at startup so keyboard/gamepad and on-screen touch controls drive
## the same actions. Touch controls call Input.action_press/action_release on these names.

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
}


func _ready() -> void:
	for action: String in KEYS.keys():
		if not InputMap.has_action(action):
			InputMap.add_action(action, 0.2)
		for k in KEYS[action]:
			var ev := InputEventKey.new()
			ev.physical_keycode = k
			InputMap.action_add_event(action, ev)
	_add_joy("accelerate", JOY_AXIS_TRIGGER_RIGHT, 1.0)
	_add_joy("brake", JOY_AXIS_TRIGGER_LEFT, 1.0)
	_add_joy("steer_left", JOY_AXIS_LEFT_X, -1.0)
	_add_joy("steer_right", JOY_AXIS_LEFT_X, 1.0)
	var hb := InputEventJoypadButton.new()
	hb.button_index = JOY_BUTTON_A
	InputMap.action_add_event("handbrake", hb)


func _add_joy(action: String, axis: JoyAxis, dir: float) -> void:
	var ev := InputEventJoypadMotion.new()
	ev.axis = axis
	ev.axis_value = dir
	InputMap.action_add_event(action, ev)


## Releases every driving action (used when pausing or switching screens).
func release_all() -> void:
	for action: String in KEYS.keys():
		Input.action_release(action)
