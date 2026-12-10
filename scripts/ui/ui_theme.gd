class_name UITheme
extends RefCounted
## Dark garage UI with sodium-orange accents. Big touch targets.

const ACCENT := Color(1.0, 0.62, 0.22)
const MINT := Color(0.55, 1.0, 0.85)
const BG := Color(0.05, 0.05, 0.06, 0.94)
const PANEL := Color(0.09, 0.09, 0.1, 0.96)

static var _theme: Theme


static func get_theme() -> Theme:
	if _theme != null:
		return _theme
	var t := Theme.new()
	t.default_font_size = 20
	t.set_stylebox("normal", "Button", _box(Color(0.14, 0.14, 0.15), Color(1, 1, 1, 0.08)))
	t.set_stylebox("hover", "Button", _box(Color(0.2, 0.18, 0.15), ACCENT.darkened(0.3)))
	t.set_stylebox("pressed", "Button", _box(Color(0.35, 0.22, 0.1), ACCENT))
	t.set_stylebox("disabled", "Button", _box(Color(0.1, 0.1, 0.1), Color(1, 1, 1, 0.04)))
	t.set_stylebox("focus", "Button", StyleBoxEmpty.new())
	t.set_color("font_color", "Button", Color(0.95, 0.93, 0.9))
	t.set_color("font_disabled_color", "Button", Color(1, 1, 1, 0.3))
	t.set_stylebox("panel", "PanelContainer", _box(PANEL, Color(1, 1, 1, 0.06), 10))
	t.set_stylebox("panel", "Panel", _box(PANEL, Color(1, 1, 1, 0.06), 10))
	t.set_color("font_color", "Label", Color(0.92, 0.9, 0.86))
	t.set_stylebox("tab_selected", "TabBar", _box(Color(0.25, 0.16, 0.08), ACCENT, 6))
	t.set_stylebox("tab_unselected", "TabBar", _box(Color(0.12, 0.12, 0.13), Color(1, 1, 1, 0.05), 6))
	t.set_stylebox("tab_hovered", "TabBar", _box(Color(0.18, 0.15, 0.12), ACCENT.darkened(0.4), 6))
	t.set_constant("h_separation", "TabBar", 6)
	_theme = t
	return t


static func _box(bg: Color, border: Color, radius: int = 8) -> StyleBoxFlat:
	var s := StyleBoxFlat.new()
	s.bg_color = bg
	s.border_color = border
	s.set_border_width_all(2)
	s.set_corner_radius_all(radius)
	s.content_margin_left = 14
	s.content_margin_right = 14
	s.content_margin_top = 8
	s.content_margin_bottom = 8
	return s


static func label(text: String, size: int = 20, color: Color = Color(0.92, 0.9, 0.86)) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", color)
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	return l


static func button(text: String, cb: Callable, min_h: int = 56) -> Button:
	var b := Button.new()
	b.text = text
	b.custom_minimum_size = Vector2(0, min_h)
	b.focus_mode = Control.FOCUS_NONE
	b.pressed.connect(cb)
	return b


static func money(v: int) -> String:
	var s := str(absi(v))
	var out := ""
	while s.length() > 3:
		out = "," + s.substr(s.length() - 3) + out
		s = s.substr(0, s.length() - 3)
	return ("-$" if v < 0 else "$") + s + out
