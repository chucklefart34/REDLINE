class_name UITheme
extends RefCounted
## REDLINE visual identity.
## - Type: Barlow Condensed (SIL Open Font License, assets/fonts/OFL.txt). Black Italic for headings,
##   SemiBold Italic for buttons, Medium for body text.
## - Shapes: slanted buttons with an orange livery stripe on the left; dark panels with an orange top
##   edge; triple red/orange/yellow stripes before headings (80s touring-car livery).
## - Motion: panels slide/fade in; buttons click.
## - Controllers: every button can take focus; a bright outline shows which one.

const ACCENT := Color(1.0, 0.58, 0.18)
const MINT := Color(0.55, 1.0, 0.85)
const RED := Color(0.9, 0.16, 0.1)
const YELLOW := Color(1.0, 0.82, 0.2)
const TEXT := Color(0.94, 0.92, 0.88)
const PANEL := Color(0.06, 0.06, 0.07, 0.93)
const SKEW := Vector2(0.18, 0.0)

static var _theme: Theme
static var _fonts := {}
static var _click: AudioStreamPlayer


static func _font(file: String) -> Font:
	if _fonts.has(file):
		return _fonts[file]
	var f: Font = load("res://assets/fonts/" + file)
	if f == null:
		f = ThemeDB.fallback_font
	_fonts[file] = f
	return f


static func font_body() -> Font:
	return _font("BarlowCondensed-Medium.ttf")


static func font_button() -> Font:
	return _font("BarlowCondensed-SemiBoldItalic.ttf")


static func font_heading() -> Font:
	return _font("BarlowCondensed-BlackItalic.ttf")


static func get_theme() -> Theme:
	if _theme != null:
		return _theme
	var t := Theme.new()
	t.default_font = font_body()
	t.default_font_size = 21
	for cls in ["Button", "CheckButton", "OptionButton"]:
		t.set_font("font", cls, font_button())
		t.set_font_size("font_size", cls, 22)
		t.set_color("font_color", cls, TEXT)
		t.set_color("font_hover_color", cls, Color.WHITE)
		t.set_color("font_pressed_color", cls, Color(0.08, 0.05, 0.02))
		t.set_color("font_focus_color", cls, Color.WHITE)
		t.set_color("font_disabled_color", cls, Color(1, 1, 1, 0.3))
	t.set_stylebox("normal", "Button", _btn(Color(0.13, 0.13, 0.14), ACCENT.darkened(0.35)))
	t.set_stylebox("hover", "Button", _btn(Color(0.2, 0.17, 0.13), ACCENT))
	t.set_stylebox("pressed", "Button", _btn(ACCENT, YELLOW))
	t.set_stylebox("disabled", "Button", _btn(Color(0.09, 0.09, 0.1), Color(1, 1, 1, 0.08)))
	var focus := StyleBoxFlat.new()
	focus.draw_center = false
	focus.border_color = YELLOW
	focus.set_border_width_all(3)
	focus.set_corner_radius_all(3)
	focus.skew = SKEW
	focus.expand_margin_left = 3
	focus.expand_margin_right = 3
	focus.expand_margin_top = 3
	focus.expand_margin_bottom = 3
	t.set_stylebox("focus", "Button", focus)
	for cls in ["OptionButton", "CheckButton"]:
		t.set_stylebox("normal", cls, _btn(Color(0.13, 0.13, 0.14), ACCENT.darkened(0.35)))
		t.set_stylebox("hover", cls, _btn(Color(0.2, 0.17, 0.13), ACCENT))
		t.set_stylebox("pressed", cls, _btn(Color(0.25, 0.17, 0.08), ACCENT))
		t.set_stylebox("focus", cls, focus)
		# Toggles stay "pressed" while on, on a dark amber plate: keep their text light.
		t.set_color("font_pressed_color", cls, Color(1.0, 0.92, 0.8))
		t.set_color("font_hover_pressed_color", cls, Color.WHITE)
	var panel := StyleBoxFlat.new()
	panel.bg_color = PANEL
	panel.border_color = ACCENT
	panel.border_width_top = 3
	panel.set_corner_radius_all(4)
	panel.shadow_color = Color(0, 0, 0, 0.45)
	panel.shadow_size = 12
	panel.content_margin_left = 18
	panel.content_margin_right = 18
	panel.content_margin_top = 14
	panel.content_margin_bottom = 14
	t.set_stylebox("panel", "PanelContainer", panel)
	t.set_stylebox("panel", "Panel", panel)
	t.set_color("font_color", "Label", TEXT)
	t.set_font("font", "TabBar", font_button())
	t.set_font_size("font_size", "TabBar", 21)
	t.set_stylebox("tab_selected", "TabBar", _btn(ACCENT, YELLOW))
	t.set_stylebox("tab_unselected", "TabBar", _btn(Color(0.12, 0.12, 0.13), Color(1, 1, 1, 0.06)))
	t.set_stylebox("tab_hovered", "TabBar", _btn(Color(0.2, 0.16, 0.1), ACCENT))
	t.set_stylebox("tab_focus", "TabBar", focus)
	t.set_color("font_selected_color", "TabBar", Color(0.08, 0.05, 0.02))
	t.set_color("font_unselected_color", "TabBar", TEXT)
	t.set_constant("h_separation", "TabBar", 8)
	var sep := StyleBoxLine.new()
	sep.color = Color(1, 1, 1, 0.08)
	sep.thickness = 2
	t.set_stylebox("separator", "HSeparator", sep)
	var grabber := StyleBoxFlat.new()
	grabber.bg_color = ACCENT
	grabber.set_corner_radius_all(3)
	t.set_stylebox("grabber_area", "HSlider", grabber)
	t.set_stylebox("grabber_area_highlight", "HSlider", grabber)
	var track := StyleBoxFlat.new()
	track.bg_color = Color(1, 1, 1, 0.12)
	track.content_margin_top = 3
	track.content_margin_bottom = 3
	t.set_stylebox("slider", "HSlider", track)
	_theme = t
	return t


static func _btn(bg: Color, stripe: Color) -> StyleBoxFlat:
	var s := StyleBoxFlat.new()
	s.bg_color = bg
	s.border_color = stripe
	s.border_width_left = 6
	s.border_width_bottom = 1
	s.set_corner_radius_all(3)
	s.skew = SKEW
	s.content_margin_left = 22
	s.content_margin_right = 18
	s.content_margin_top = 8
	s.content_margin_bottom = 8
	return s


static func card_style(selected: bool) -> StyleBoxFlat:
	var s := StyleBoxFlat.new()
	s.bg_color = Color(0.1, 0.1, 0.11, 0.9) if not selected else Color(0.16, 0.12, 0.08, 0.95)
	s.border_color = ACCENT if selected else Color(1, 1, 1, 0.06)
	s.border_width_left = 4
	s.set_corner_radius_all(3)
	s.content_margin_left = 14
	s.content_margin_right = 12
	s.content_margin_top = 10
	s.content_margin_bottom = 10
	return s


static func label(text: String, size: int = 20, color: Color = TEXT) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", color)
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	return l


## Section heading: livery stripes + heavy italic title.
static func header(title: String, size: int = 32) -> HBoxContainer:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 10)
	var stripes := StripeMark.new()
	stripes.custom_minimum_size = Vector2(46, size * 0.9)
	row.add_child(stripes)
	var l := Label.new()
	l.text = title
	l.add_theme_font_override("font", font_heading())
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", TEXT)
	l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	l.clip_text = true
	row.add_child(l)
	return row


static func button(text: String, cb: Callable, min_h: int = 56) -> Button:
	var b := Button.new()
	b.text = text
	b.custom_minimum_size = Vector2(0, min_h)
	b.focus_mode = Control.FOCUS_ALL
	b.pressed.connect(cb)
	b.pressed.connect(click)
	b.mouse_entered.connect(func() -> void: b.pivot_offset = b.size * 0.5)
	return b


static func money(v: int) -> String:
	var s := str(absi(v))
	var out := ""
	while s.length() > 3:
		out = "," + s.substr(s.length() - 3) + out
		s = s.substr(0, s.length() - 3)
	return ("-$" if v < 0 else "$") + s + out


## Fade + slide a control into place.
static func animate_in(c: Control) -> void:
	if not c.is_inside_tree():
		return
	c.modulate.a = 0.0
	var tw := c.create_tween()
	tw.tween_property(c, "modulate:a", 1.0, 0.22).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)


## With a controller, put focus on the first button so the D-pad/stick can navigate.
static func focus_first(root: Node) -> void:
	if GameInput.kind != "gamepad" and GameInput.kind != "wheel" and Input.get_connected_joypads().is_empty():
		return
	var found := root.find_children("*", "Button", true, false)
	for b in found:
		var btn := b as Button
		if btn != null and not btn.disabled and btn.focus_mode != Control.FOCUS_NONE:
			btn.call_deferred("grab_focus")
			return


## Short synthesized click for buttons.
static func click() -> void:
	var tree := Engine.get_main_loop() as SceneTree
	if tree == null or tree.root == null:
		return
	if _click == null or not is_instance_valid(_click):
		var wav := AudioStreamWAV.new()
		wav.format = AudioStreamWAV.FORMAT_8_BITS
		wav.mix_rate = 22050
		var data := PackedByteArray()
		for i in 700:
			var t := float(i) / 22050.0
			var v := sin(t * TAU * 1800.0) * exp(-t * 160.0) * 0.6 + (randf() * 2.0 - 1.0) * exp(-t * 400.0) * 0.3
			data.append(int(clampf(v, -1.0, 1.0) * 127.0) & 0xFF)
		wav.data = data
		_click = AudioStreamPlayer.new()
		_click.stream = wav
		_click.volume_db = -12.0
		_click.process_mode = Node.PROCESS_MODE_ALWAYS
		tree.root.add_child.call_deferred(_click)
		return
	if _click.is_inside_tree():
		_click.play()
