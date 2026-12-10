extends Node
## UIManager (autoload)
## Tracks orientation and device safe areas (notch, Dynamic Island, home indicator).
## UI screens listen to `layout_changed` and switch between their portrait and landscape layouts.

signal layout_changed(is_portrait: bool)

var is_portrait := false
var _last_size := Vector2.ZERO


func _ready() -> void:
	get_viewport().size_changed.connect(_check)
	_check.call_deferred()


func _check() -> void:
	var size := get_viewport().get_visible_rect().size
	if size == _last_size:
		return
	_last_size = size
	is_portrait = size.y > size.x
	layout_changed.emit(is_portrait)


func viewport_size() -> Vector2:
	return get_viewport().get_visible_rect().size


## Safe-area margins in viewport (UI) coordinates: {left, top, right, bottom}.
func safe_margins() -> Dictionary:
	var m := {"left": 0.0, "top": 0.0, "right": 0.0, "bottom": 0.0}
	if not OS.has_feature("mobile"):
		return m
	var safe: Rect2i = DisplayServer.get_display_safe_area()
	var win: Vector2i = DisplayServer.window_get_size()
	if win.x <= 0 or win.y <= 0 or safe.size.x <= 0:
		return m
	var vp := viewport_size()
	var sx := vp.x / float(win.x)
	var sy := vp.y / float(win.y)
	m["left"] = maxf(0.0, safe.position.x * sx)
	m["top"] = maxf(0.0, safe.position.y * sy)
	m["right"] = maxf(0.0, (win.x - safe.end.x) * sx)
	m["bottom"] = maxf(0.0, (win.y - safe.end.y) * sy)
	return m
