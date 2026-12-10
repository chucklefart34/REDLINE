class_name GarageBench
extends PanelContainer
## Parts bench: swap individual components, see the dyno curve, spec sheet and the mechanic's
## inspection update live. Separate portrait (stacked) and landscape (side-by-side) layouts.
## Milestone 4 replaces this with the 3D garage, reusing the same VehicleBuild/VehicleSpec calls.

signal build_changed
signal closed

var build: VehicleBuild
var spec: VehicleSpec

var _dyno: DynoGraph
var _specs: RichTextLabel
var _parts_list: VBoxContainer
var _content: Container
var _title: Label


func _ready() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.07, 0.07, 0.085, 0.97)
	add_theme_stylebox_override("panel", sb)
	UIManager.layout_changed.connect(func(_p: bool) -> void: _rebuild_layout())


func open(b: VehicleBuild, s: VehicleSpec) -> void:
	build = b
	spec = s
	show()
	_rebuild_layout()


func _rebuild_layout() -> void:
	if build == null:
		return
	for c in get_children():
		c.queue_free()
	var m := UIManager.safe_margins()
	var margin := MarginContainer.new()
	margin.add_theme_constant_override("margin_left", int(m["left"]) + 14)
	margin.add_theme_constant_override("margin_right", int(m["right"]) + 14)
	margin.add_theme_constant_override("margin_top", int(m["top"]) + 10)
	margin.add_theme_constant_override("margin_bottom", int(m["bottom"]) + 10)
	add_child(margin)
	var outer := VBoxContainer.new()
	outer.add_theme_constant_override("separation", 10)
	margin.add_child(outer)

	var header := HBoxContainer.new()
	_title = Label.new()
	_title.text = "PARTS BENCH — %s (%d)" % [String(build.def.get("name", "")), int(build.def.get("year", 0))]
	_title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_title.add_theme_font_size_override("font_size", 22)
	_title.clip_text = true
	header.add_child(_title)
	var reset := Button.new()
	reset.text = "Stock parts"
	reset.pressed.connect(_on_reset_stock)
	header.add_child(reset)
	var close := Button.new()
	close.text = "Drive ▶"
	close.custom_minimum_size = Vector2(120, 52)
	close.pressed.connect(_on_close)
	header.add_child(close)
	outer.add_child(header)

	_dyno = DynoGraph.new()
	_specs = RichTextLabel.new()
	_specs.bbcode_enabled = true
	_specs.fit_content = false
	_specs.scroll_active = true
	_specs.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_specs.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_specs.add_theme_font_size_override("normal_font_size", 17)
	_specs.add_theme_font_size_override("bold_font_size", 17)
	var parts_scroll := ScrollContainer.new()
	parts_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	parts_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	parts_scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_parts_list = VBoxContainer.new()
	_parts_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	parts_scroll.add_child(_parts_list)

	if UIManager.is_portrait:
		# Portrait: dyno on top, then tabs-like stacking of parts list and specs.
		_content = VBoxContainer.new()
		_content.size_flags_vertical = Control.SIZE_EXPAND_FILL
		_dyno.custom_minimum_size = Vector2(0, 230)
		_content.add_child(_dyno)
		var split := VSplitContainer.new()
		split.size_flags_vertical = Control.SIZE_EXPAND_FILL
		split.add_child(parts_scroll)
		split.add_child(_specs)
		_content.add_child(split)
	else:
		_content = HBoxContainer.new()
		_content.size_flags_vertical = Control.SIZE_EXPAND_FILL
		parts_scroll.size_flags_stretch_ratio = 1.0
		_content.add_child(parts_scroll)
		var right := VBoxContainer.new()
		right.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		right.size_flags_stretch_ratio = 1.2
		_dyno.custom_minimum_size = Vector2(0, 260)
		right.add_child(_dyno)
		right.add_child(_specs)
		_content.add_child(right)
	outer.add_child(_content)
	_fill_parts()
	_refresh(false)


func _on_close() -> void:
	hide()
	closed.emit()


func _fill_parts() -> void:
	for slot: String in build.slots():
		var row := HBoxContainer.new()
		var name_lbl := Label.new()
		name_lbl.text = PartsDatabase.slot_name(slot)
		name_lbl.custom_minimum_size = Vector2(170, 0)
		row.add_child(name_lbl)
		var opt := OptionButton.new()
		opt.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		opt.clip_text = true
		opt.custom_minimum_size = Vector2(0, 48)
		var current := build.part_id(slot)
		var idx := 0
		for p: Dictionary in PartsDatabase.compatible_parts(slot, build.def):
			var pid := String(p["id"])
			opt.add_item("%s %s  $%d" % [PartsDatabase.brand_name(String(p.get("brand", ""))), String(p.get("name", pid)), int(p.get("price", 0))])
			opt.set_item_metadata(idx, pid)
			if pid == current:
				opt.select(idx)
			idx += 1
		opt.add_item("— removed —")
		opt.set_item_metadata(idx, "")
		if current == "":
			opt.select(idx)
		opt.item_selected.connect(_on_part_selected.bind(slot, opt))
		row.add_child(opt)
		var cond := Label.new()
		cond.custom_minimum_size = Vector2(56, 0)
		cond.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		if build.has_part(slot):
			var c := build.condition(slot)
			cond.text = "%d%%" % int(c * 100.0)
			cond.add_theme_color_override("font_color", Color(1, 0.35, 0.3) if c < 0.5 else (Color(1, 0.8, 0.3) if c < 0.75 else Color(0.5, 1, 0.6)))
		row.add_child(cond)
		_parts_list.add_child(row)


func _on_part_selected(index: int, slot: String, opt: OptionButton) -> void:
	var pid := String(opt.get_item_metadata(index))
	if pid == "":
		build.remove(slot)
	elif pid != build.part_id(slot):
		# New parts arrive in new condition. (Used parts with hidden wear come with the market in M7.)
		build.install(slot, pid, 1.0)
	spec = VehicleSpec.from_build(build)
	_refresh(true)
	# Refresh condition labels without rebuilding the whole list (keeps scroll position).
	var row := opt.get_parent()
	var cond := row.get_child(2) as Label
	if build.has_part(slot):
		cond.text = "%d%%" % int(build.condition(slot) * 100.0)
		cond.add_theme_color_override("font_color", Color(0.5, 1, 0.6))
	else:
		cond.text = "—"
	build_changed.emit()


func _on_reset_stock() -> void:
	var stock := VehicleBuild.create_stock(build.vehicle_id)
	build.installed = stock.installed
	spec = VehicleSpec.from_build(build)
	build_changed.emit()
	_rebuild_layout()


func _refresh(keep_ghost: bool) -> void:
	_dyno.set_engine(spec.engine, keep_ghost)
	var e := spec.engine
	var dt := spec.drivetrain
	var t := ""
	if not spec.drivable:
		t += "[color=#ff5544][b]NOT DRIVABLE[/b][/color]\n"
	t += "[b]Weight[/b] %d kg (incl. driver)   [b]Power/weight[/b] %d hp/t\n" % [int(spec.mass_kg), int(spec.power_to_weight())]
	if e.complete:
		t += "[b]Engine[/b] %.1f L I%d, %.1f:1, limit %d rpm\n" % [e.displacement_l, e.cylinders, e.compression, int(e.rev_limit)]
	if dt.complete and e.complete:
		var speeds: PackedStringArray = []
		for g in range(1, dt.gear_count() + 1):
			speeds.append("%d:%d" % [g, int(dt.speed_at(g, e.rev_limit, spec.tire_radius) * 3.6)])
		t += "[b]Top speed per gear[/b] (km/h) " + "  ".join(speeds) + "\n"
		t += "[b]Final drive[/b] %.2f   [b]Clutch[/b] %d Nm   [b]Diff[/b] %s\n" % [dt.final_drive, int(dt.clutch_capacity_nm), "LSD" if dt.lsd_lock > 0.0 else "open"]
	t += "[b]Tyres[/b] %d mm, %d mm radius, grip %.2f   [b]Wheels[/b] %d\"x%.1f ET%d\n" % [int(spec.tire_width_mm), int(spec.tire_radius * 1000.0), spec.grip_mu, int(spec.wheel_diameter_in), spec.wheel_width_in, int(spec.wheel_offset_mm)]
	t += "[b]Springs[/b] %d/%d N/mm  [b]Drop[/b] %d mm  [b]Travel[/b] %d mm\n" % [int(spec.spring_front_nmm), int(spec.spring_rear_nmm), int(spec.drop_m * 1000.0), int(spec.travel_m * 1000.0)]
	t += "\n[b]MECHANIC'S INSPECTION[/b]\n"
	for n: Dictionary in spec.notes:
		var sev := int(n["severity"])
		var col := "#ff5544" if sev == 2 else ("#ffc040" if sev == 1 else "#9ab8d0")
		var tag := "CRITICAL" if sev == 2 else ("WARNING" if sev == 1 else "NOTE")
		t += "[color=%s]● %s[/color] %s\n" % [col, tag, String(n["text"])]
	_specs.text = t
