class_name Screen
extends Control
## Base for menu screens shown over the garage. Builds a content panel that docks to the side in
## landscape (car visible beside it) and to the bottom in portrait (car visible above it).
## Screens rebuild themselves when the orientation changes.

var router: Node
var content: VBoxContainer
var dock_left := false        # main menu docks left, others right


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	theme = UITheme.get_theme()
	UIManager.layout_changed.connect(func(_p: bool) -> void: rebuild())
	rebuild()


func rebuild() -> void:
	for c in get_children():
		c.queue_free()
	var m := UIManager.safe_margins()
	var portrait := UIManager.is_portrait
	var vp := get_viewport_rect().size
	var panel := PanelContainer.new()
	add_child(panel)
	if portrait:
		var h := vp.y * panel_height_portrait()
		panel.position = Vector2(float(m["left"]) + 8.0, vp.y - h - float(m["bottom"]) - 8.0)
		panel.size = Vector2(vp.x - float(m["left"]) - float(m["right"]) - 16.0, h)
	else:
		var w := clampf(vp.x * panel_width_landscape(), 420.0, 760.0)
		var x := float(m["left"]) + 12.0 if dock_left else vp.x - w - float(m["right"]) - 12.0
		panel.position = Vector2(x, float(m["top"]) + 12.0)
		panel.size = Vector2(w, vp.y - float(m["top"]) - float(m["bottom"]) - 24.0)
	var scroll := ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	panel.add_child(scroll)
	content = VBoxContainer.new()
	content.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	content.add_theme_constant_override("separation", 10)
	scroll.add_child(content)
	_frame_car(portrait)
	build_content()
	UITheme.animate_in(panel)
	UITheme.focus_first(content)


func panel_width_landscape() -> float:
	return 0.46


func panel_height_portrait() -> float:
	return 0.58


## Shift the orbit target so the car sits in the free part of the screen.
func _frame_car(portrait: bool) -> void:
	var world: GarageWorld = router.get("world") if router != null else null
	if world == null:
		return
	world.set_view_offset(Vector3.ZERO)
	if portrait:
		world.cam.h_offset = 0.0
		world.cam.v_offset = -1.3
	else:
		world.cam.v_offset = 0.0
		world.cam.h_offset = -1.7 if dock_left else 1.7


## Override in each screen.
func build_content() -> void:
	pass


var back_target := ""


func header(title: String, back_to: String = "menu") -> void:
	back_target = back_to
	var row := UITheme.header(title)
	var money := UITheme.label(UITheme.money(GameState.money), 22, UITheme.MINT)
	money.autowrap_mode = TextServer.AUTOWRAP_OFF
	row.add_child(money)
	if back_to != "":
		var b := UITheme.button("◀ Back", func() -> void: router.goto(back_to), 52)
		b.custom_minimum_size.x = 110
		row.add_child(b)
	content.add_child(row)


func _unhandled_input(event: InputEvent) -> void:
	if back_target != "" and event.is_action_pressed("ui_cancel"):
		get_viewport().set_input_as_handled()
		router.goto(back_target)


func sep() -> void:
	var s := HSeparator.new()
	s.add_theme_constant_override("separation", 8)
	content.add_child(s)


func goto(screen: String, arg: Variant = null) -> void:
	router.goto(screen, arg)
