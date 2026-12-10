class_name GarageScreen
extends Screen
## The garage: everything about the car lives here, separate from racing.
## PARTS (condition + repairs) · SHOP (buy & fit, with before/after numbers) · STORAGE (spare parts)
## · TUNE (only what your parts allow) · INSPECT (dyno, specs, mechanic's report, sell car).

const TABS := ["Parts", "Shop", "Storage", "Tune", "Inspect"]

static var tab := 0
static var shop_slot := "camshaft"


func build_content() -> void:
	header("GARAGE", "menu")
	if GameState.build == null:
		content.add_child(UITheme.label("No car in the garage.", 20))
		return
	var bar := TabBar.new()
	for t in TABS:
		bar.add_tab(t)
	bar.current_tab = tab
	bar.clip_tabs = false
	bar.tab_changed.connect(_on_tab)
	content.add_child(bar)
	var views := HBoxContainer.new()
	views.add_theme_constant_override("separation", 6)
	var views2 := HBoxContainer.new()
	views2.add_theme_constant_override("separation", 6)
	var w := _world()
	var lift_txt := "Lower lift" if w != null and w.lifted else "Raise lift"
	var wheel_txt := "Wheel on" if w != null and w.wheel_off else "Wheel off"
	var all_views: Array = [["Overview", _view_overview], ["Engine bay", _view_bay], ["Hood", _toggle_hood], ["Wear check", _toggle_wear],
		[lift_txt, _toggle_lift], [wheel_txt, _toggle_wheel], ["Alignment", _view_alignment]]
	for i in all_views.size():
		var v: Array = all_views[i]
		var vb := UITheme.button(String(v[0]), v[1], 44)
		vb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		(views if i < 4 else views2).add_child(vb)
	content.add_child(views)
	content.add_child(views2)
	match tab:
		0:
			_parts_tab()
		1:
			_shop_tab()
		2:
			_storage_tab()
		3:
			_tune_tab()
		4:
			_inspect_tab()


func _cond_color(c: float) -> Color:
	return Color(1, 0.35, 0.3) if c < 0.4 else (Color(1, 0.78, 0.3) if c < 0.7 else Color(0.5, 1, 0.6))


# --- PARTS ---------------------------------------------------------------------------------

func _parts_tab() -> void:
	var b := GameState.build
	var all_cost := Economy.repair_all_cost(b)
	var top := HBoxContainer.new()
	var ra := UITheme.button("Repair everything (%s)" % UITheme.money(all_cost), _repair_all, 52)
	ra.disabled = all_cost <= 0 or not GameState.can_afford(all_cost)
	ra.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top.add_child(ra)
	content.add_child(top)
	_row("Body / chassis", "%s %s" % [b.display_name(), "(straight)" if Economy.panel_cost(b) <= 0 else "(dented)"], b.body_condition,
		Economy.panel_cost(b), _repair_body)
	if b.total_bent() > 0.2:
		_row("Suspension geometry", "Bent %.1f° in total: pulls and scrubs tyres" % b.total_bent(), clampf(1.0 - b.total_bent() / 6.0, 0.0, 1.0),
			Economy.straighten_cost(b), _repair_suspension)
	for slot: String in b.slots():
		if not b.has_part(slot):
			if not b.is_optional_slot(slot):
				var miss := UITheme.label("%s: MISSING — buy one in the Shop" % PartsDatabase.slot_name(slot), 17, Color(1, 0.4, 0.3))
				content.add_child(miss)
			continue
		var p := b.part(slot)
		_row(PartsDatabase.slot_name(slot), "%s %s" % [PartsDatabase.brand_name(String(p.get("brand", ""))), String(p.get("name", ""))],
			b.condition(slot), Economy.repair_cost(b.part_id(slot), b.condition(slot)), _repair.bind(slot), slot)


func _row(slot_label: String, part_label: String, cond: float, cost: int, on_repair: Callable, slot: String = "") -> void:
	var row := HBoxContainer.new()
	if slot != "":
		var eye := UITheme.button("◉", _show_part.bind(slot), 46)
		eye.tooltip_text = "Show in the engine bay"
		eye.custom_minimum_size.x = 50
		row.add_child(eye)
	var info := VBoxContainer.new()
	info.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	info.add_child(UITheme.label(slot_label, 15, Color(1, 1, 1, 0.55)))
	var l := UITheme.label(part_label, 17)
	info.add_child(l)
	row.add_child(info)
	var c := UITheme.label("%d%%" % int(cond * 100.0), 18, _cond_color(cond))
	c.custom_minimum_size = Vector2(56, 0)
	c.autowrap_mode = TextServer.AUTOWRAP_OFF
	row.add_child(c)
	var btn: Button
	if cond <= Economy.DESTROYED:
		btn = UITheme.button("Destroyed", func() -> void: pass, 46)
		btn.disabled = true
	elif cost > 0:
		btn = UITheme.button("Fix %s" % UITheme.money(cost), on_repair, 46)
		btn.disabled = not GameState.can_afford(cost)
	else:
		btn = UITheme.button("OK", func() -> void: pass, 46)
		btn.disabled = true
	btn.custom_minimum_size.x = 120
	row.add_child(btn)
	content.add_child(row)


func _repair(slot: String) -> void:
	GameState.repair_part(slot)
	rebuild()


func _repair_suspension() -> void:
	GameState.repair_suspension()
	rebuild()


func _repair_all() -> void:
	GameState.repair_body()
	GameState.repair_suspension()
	for slot: String in GameState.build.installed.keys():
		GameState.repair_part(slot)
	rebuild()


# --- SHOP ----------------------------------------------------------------------------------

func _swap_cards(b: VehicleBuild) -> void:
	var av := EngineSwaps.available(b)
	if av.is_empty():
		content.add_child(UITheme.label("No swaps for this chassis. (Transverse front-drive layouts can't take the rear-drive engines here.)", 16, Color(1, 1, 1, 0.7)))
		return
	content.add_child(UITheme.label("A used engine from the breaker's yard, fitted with mounts and wiring. Your current engine is scrapped for %s. The gearbox, clutch, brakes and cooling stay as they are, so check them." % UITheme.money(EngineSwaps.scrap_value(b)), 15, Color(1, 1, 1, 0.7)))
	var before := VehicleSpec.from_build(b)
	for fam: String in av:
		var sw: Dictionary = EngineSwaps.SWAPS[fam]
		var trial := VehicleBuild.from_dict(b.to_dict())
		var rng := RandomNumberGenerator.new()
		EngineSwaps.apply(trial, fam, rng)
		var after := VehicleSpec.from_build(trial)
		var card := PanelContainer.new()
		card.add_theme_stylebox_override("panel", UITheme.card_style(false))
		var box := VBoxContainer.new()
		card.add_child(box)
		box.add_child(UITheme.label(String(sw["name"]).to_upper(), 20, UITheme.ACCENT))
		box.add_child(UITheme.label(String(sw["blurb"]), 15))
		box.add_child(UITheme.label("%d → %d hp · %d → %d Nm · %d → %d kg" % [int(before.engine.peak_hp()), int(after.engine.peak_hp()), int(before.engine.peak_torque_nm), int(after.engine.peak_torque_nm), int(before.mass_kg), int(after.mass_kg)], 16, UITheme.MINT))
		var gearbox_tq := b.stat("transmission", "torque_limit", 9999.0)
		if after.engine.peak_torque_nm > gearbox_tq:
			box.add_child(UITheme.label("Your gearbox is rated %d Nm: it won't last behind this engine." % int(gearbox_tq), 15, Color(1, 0.6, 0.3)))
		var cost := EngineSwaps.price(fam)
		var btn := UITheme.button("Swap it in (%s)" % UITheme.money(cost), _do_swap.bind(fam), 50)
		btn.disabled = not GameState.can_afford(cost)
		box.add_child(btn)
		content.add_child(card)


func _do_swap(fam: String) -> void:
	if GameState.install_swap(fam):
		UIToast.pop(self, "%s is in. Fire it up and check the gauges." % String(EngineSwaps.SWAPS[fam]["name"]), 4.0)
	rebuild()


func _shop_tab() -> void:
	var b := GameState.build
	var pick := OptionButton.new()
	pick.custom_minimum_size = Vector2(0, 52)
	var slots := b.slots()
	slots.append("__swap")
	for i in slots.size():
		pick.add_item("ENGINE SWAP" if slots[i] == "__swap" else PartsDatabase.slot_name(slots[i]))
		if slots[i] == shop_slot:
			pick.select(i)
	pick.item_selected.connect(_on_shop_slot.bind(slots))
	content.add_child(pick)
	if shop_slot == "__swap":
		_swap_cards(b)
		return
	var current := b.part(shop_slot)
	if not current.is_empty():
		content.add_child(UITheme.label("Fitted: %s (%d%%). %s" % [String(current.get("name", "")), int(b.condition(shop_slot) * 100.0), String(current.get("info", ""))], 15, Color(1, 1, 1, 0.65)))
	var before := VehicleSpec.from_build(b)
	var max_quality := GameState.tier() + 3
	for p: Dictionary in PartsDatabase.compatible_parts(shop_slot, b.def):
		var pid := String(p["id"])
		if pid == b.part_id(shop_slot):
			continue
		var card := PanelContainer.new()
		var box := VBoxContainer.new()
		card.add_child(box)
		var price := int(p.get("price", 0))
		box.add_child(UITheme.label("%s %s — %s" % [PartsDatabase.brand_name(String(p.get("brand", ""))), String(p.get("name", pid)), UITheme.money(price)], 18, UITheme.ACCENT))
		box.add_child(UITheme.label(String(p.get("info", "")), 15, Color(1, 1, 1, 0.7)))
		# Before/after preview: fit it to a copy of the car and compare.
		var test := VehicleBuild.from_dict(b.to_dict())
		test.install(shop_slot, pid, 1.0)
		var after := VehicleSpec.from_build(test)
		box.add_child(UITheme.label(_delta_text(before, after), 15, UITheme.MINT))
		var locked := int(p.get("quality", 1)) > max_quality
		var buy := UITheme.button("Locked — reach %d rep" % ((int(p.get("quality", 1)) - 3) * GameState.REP_PER_TIER) if locked else "Buy & fit (%s)" % UITheme.money(price), _buy.bind(pid), 50)
		buy.disabled = locked or not GameState.can_afford(price)
		box.add_child(buy)
		content.add_child(card)


func _delta_text(a: VehicleSpec, b: VehicleSpec) -> String:
	var parts: PackedStringArray = []
	var dhp := b.engine.peak_hp() - a.engine.peak_hp()
	var dnm := b.engine.peak_torque_nm - a.engine.peak_torque_nm
	var dkg := b.mass_kg - a.mass_kg
	if absf(dhp) >= 0.5:
		parts.append("%+d hp" % int(round(dhp)))
	if absf(dnm) >= 0.5:
		parts.append("%+d Nm" % int(round(dnm)))
	if absf(dkg) >= 0.5:
		parts.append("%+.1f kg" % dkg)
	if absf(b.grip_mu - a.grip_mu) > 0.005:
		parts.append("grip %+.2f" % (b.grip_mu - a.grip_mu))
	if absf(b.engine.rev_limit - a.engine.rev_limit) > 1.0:
		parts.append("limit %+d rpm" % int(b.engine.rev_limit - a.engine.rev_limit))
	if not b.drivable and a.drivable:
		parts.append("⚠ " + String(b.blockers[0]))
	var crit_a := 0
	var crit_b := 0
	for n: Dictionary in a.notes:
		crit_a += 1 if int(n["severity"]) == 2 else 0
	for n: Dictionary in b.notes:
		crit_b += 1 if int(n["severity"]) == 2 else 0
	if crit_b > crit_a:
		parts.append("⚠ adds a critical warning (see Inspect)")
	return "Effect: " + (", ".join(parts) if not parts.is_empty() else "no measurable change on its own")


func _buy(pid: String) -> void:
	GameState.buy_and_install(shop_slot, pid)
	rebuild()


# --- STORAGE -------------------------------------------------------------------------------

func _storage_tab() -> void:
	var b := GameState.build
	if GameState.inventory.is_empty():
		content.add_child(UITheme.label("Storage is empty. Parts you replace end up here — refit them or sell them.", 17, Color(1, 1, 1, 0.65)))
	for i in GameState.inventory.size():
		var e: Dictionary = GameState.inventory[i]
		var p := PartsDatabase.get_part(String(e["id"]))
		var row := HBoxContainer.new()
		var l := UITheme.label("%s — %s (%d%%)" % [PartsDatabase.slot_name(String(p.get("slot", ""))), String(p.get("name", "")), int(float(e["condition"]) * 100.0)], 16)
		l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(l)
		var fit := UITheme.button("Fit", _fit.bind(i), 46)
		row.add_child(fit)
		var sell := UITheme.button("Sell %s" % UITheme.money(Economy.sell_value(String(e["id"]), float(e["condition"]))), _sell.bind(i), 46)
		row.add_child(sell)
		content.add_child(row)
	sep()
	content.add_child(UITheme.label("Remove optional parts:", 16, Color(1, 1, 1, 0.6)))
	for slot: String in b.slots():
		if b.is_optional_slot(slot) and b.has_part(slot):
			content.add_child(UITheme.button("Remove %s to storage" % PartsDatabase.slot_name(slot).to_lower(), _remove.bind(slot), 46))


# --- TUNE ----------------------------------------------------------------------------------

func _tune_tab() -> void:
	var b := GameState.build
	var spec := VehicleSpec.from_build(b)
	var e := spec.engine
	var dt := spec.drivetrain
	var any := false
	if e.complete and e.ecu_tunable:
		any = true
		var ecu_max := b.stat("ecu", "rev_limit", 8000.0)
		_slider("Rev limit (rpm)", 5000.0, ecu_max, 100.0, e.rev_limit if e.rev_limit_source == "ecu" else ecu_max, "%d", "rev_limit",
			"The ECU limit can't exceed the weakest mechanical part (%d rpm)." % int(e.mech_rev_limit))
		if e.induction != EngineModel.Induction.NA:
			_slider("Boost (bar)", 0.2, e.boost_max, 0.05, b.tune_value("boost_bar", b.stat("forced_induction", "default_boost", 0.5)), "%.2f", "boost_bar",
				"More boost = more air = more power, heat, knock and stress on the internals.")
	if dt.complete and dt.fd_adjustable:
		any = true
		_slider("Final drive", DrivetrainModel.FD_MIN, DrivetrainModel.FD_MAX, 0.05, dt.final_drive, "%.2f", "final_drive",
			"Higher number = shorter gearing: harder acceleration, lower top speed in every gear.")
	if dt.complete and dt.ratios_adjustable:
		any = true
		var base := b.stat_array("transmission", "ratios")
		for i in dt.ratios.size():
			_slider("Gear %d" % (i + 1), float(base[i]) * 0.8, float(base[i]) * 1.2, 0.01, dt.ratios[i], "%.2f", "gear:%d" % i,
				"" if i > 0 else "Close gaps keep the engine in its powerband.")
	_alignment_section(b)
	if not any:
		content.add_child(UITheme.label("No engine or gearing tuning yet. A tunable ECU unlocks rev limit (and boost), an adjustable diff unlocks final drive, and a close-ratio gearbox unlocks gear ratios.", 17, Color(1, 1, 1, 0.65)))
	else:
		var dyno := DynoGraph.new()
		dyno.custom_minimum_size = Vector2(0, 220)
		content.add_child(dyno)
		dyno.set_engine(spec.engine, false)
		if dt.complete and e.complete:
			var speeds: PackedStringArray = []
			for g in range(1, dt.gear_count() + 1):
				speeds.append("%d: %d" % [g, int(dt.speed_at(g, e.rev_limit, spec.tire_radius) * 3.6)])
			content.add_child(UITheme.label("Top speed per gear (km/h)   " + "   ".join(speeds), 16, UITheme.MINT))


func _alignment_section(b: VehicleBuild) -> void:
	content.add_child(UITheme.label("WHEEL ALIGNMENT", 20, UITheme.MINT))
	var hints := {"camber_f": "Negative = tyre tops lean in. ~-2.5 deg is the cornering sweet spot; more costs braking and wears the inside edge.",
		"camber_r": "", "toe_f": "+ toe-in (stable) / - toe-out (quick turn-in, darty).",
		"toe_r": "A little rear toe-in keeps the tail planted. Any toe scrubs and wears tyres.",
		"caster": "More caster: stronger self-centring and more grip mid-corner."}
	for key: String in Alignment.KEYS:
		var r := Alignment.range_of(b, key)
		if r.y > r.x:
			_slider(String(Alignment.LABELS[key]), r.x, r.y, 0.1, Alignment.value(b, key), "%.1f", key, String(hints[key]))
		else:
			content.add_child(UITheme.label("%s: %.1f (fixed; camber plates make it adjustable)" % [Alignment.LABELS[key], Alignment.value(b, key)], 16, Color(1, 1, 1, 0.6)))
	if not Alignment.has_plates(b):
		content.add_child(UITheme.label("Stock eccentric bolts only allow ±0.5 deg of camber. Coilovers with camber plates unlock the full range.", 14, Color(1, 1, 1, 0.5)))
	for n in Alignment.notes(b):
		content.add_child(UITheme.label("• " + n, 15, UITheme.YELLOW))
	content.add_child(UITheme.button("Reset alignment to stock", _reset_alignment, 40))


func _reset_alignment() -> void:
	for key: String in Alignment.KEYS:
		GameState.build.tune.erase(key)
	GameState.save()
	rebuild()


func _slider(label: String, lo: float, hi: float, step: float, value: float, fmt: String, key: String, hint: String) -> void:
	var row := HBoxContainer.new()
	var l := UITheme.label(label, 17)
	l.custom_minimum_size = Vector2(160, 0)
	l.autowrap_mode = TextServer.AUTOWRAP_OFF
	row.add_child(l)
	var sl := HSlider.new()
	sl.min_value = lo
	sl.max_value = hi
	sl.step = step
	sl.value = clampf(value, lo, hi)
	sl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	sl.custom_minimum_size = Vector2(0, 44)
	row.add_child(sl)
	var val := UITheme.label(fmt % sl.value, 17, UITheme.MINT)
	val.custom_minimum_size = Vector2(70, 0)
	val.autowrap_mode = TextServer.AUTOWRAP_OFF
	row.add_child(val)
	sl.value_changed.connect(func(v: float) -> void: val.text = fmt % v)
	sl.drag_ended.connect(_on_slider_released.bind(sl, key))
	content.add_child(row)
	if hint != "":
		content.add_child(UITheme.label(hint, 14, Color(1, 1, 1, 0.5)))


func _on_slider_released(changed: bool, sl: HSlider, key: String) -> void:
	if changed:
		apply_tune(key, sl.value)
		rebuild()


func apply_tune(key: String, v: float) -> void:
	var b := GameState.build
	if key.begins_with("gear:"):
		var gi := int(key.substr(5))
		var dt := VehicleSpec.from_build(b).drivetrain
		var r: Array = []
		for k in dt.ratios.size():
			r.append(dt.ratios[k])
		r[gi] = v
		b.set_tune("ratios", r)
	else:
		b.set_tune(key, v)
	GameState.save()


# --- INSPECT -------------------------------------------------------------------------------

func _inspect_tab() -> void:
	var b := GameState.build
	var spec := VehicleSpec.from_build(b)
	var dyno := DynoGraph.new()
	dyno.custom_minimum_size = Vector2(0, 230)
	content.add_child(dyno)
	dyno.set_engine(spec.engine, false)
	var e := spec.engine
	var t := "%d kg · %d hp/t · %s" % [int(spec.mass_kg), int(spec.power_to_weight()), "drivable" if spec.drivable else "NOT DRIVABLE"]
	if e.complete:
		t += "\n%.1f L I%d, %.1f:1, limit %d rpm%s" % [e.displacement_l, e.cylinders, e.compression, int(e.rev_limit), (", %.2f bar boost" % e.boost_target) if e.induction != EngineModel.Induction.NA else ""]
	t += "\nTyres %d mm, grip %.2f · wheels %d\"x%.1f ET%d · drop %d mm" % [int(spec.tire_width_mm), spec.grip_mu, int(spec.wheel_diameter_in), spec.wheel_width_in, int(spec.wheel_offset_mm), int(spec.drop_m * 1000.0)]
	content.add_child(UITheme.label(t, 16, UITheme.MINT))
	sep()
	content.add_child(UITheme.label("MECHANIC'S INSPECTION", 20, UITheme.ACCENT))
	for n: Dictionary in spec.notes:
		var sev := int(n["severity"])
		var col := Color(1, 0.4, 0.33) if sev == 2 else (Color(1, 0.78, 0.3) if sev == 1 else Color(0.62, 0.75, 0.85))
		var tag := "CRITICAL" if sev == 2 else ("WARNING" if sev == 1 else "NOTE")
		content.add_child(UITheme.label("● %s  %s" % [tag, String(n["text"])], 15, col))
	for line in Alignment.notes(b):
		content.add_child(UITheme.label("● WARNING  " + line, 15, Color(1, 0.78, 0.3)))
	if b.dents.get("front", 0.0) > 0.55:
		content.add_child(UITheme.label("● WARNING  The hood catch is bent: the hood sits open and buffets at speed. Panel work fixes it.", 15, Color(1, 0.78, 0.3)))
	sep()
	var value := Economy.car_value(b)
	content.add_child(UITheme.button("Sell this car (%s) — ends the run" % UITheme.money(value), _sell_car, 52))


# --- Callbacks -----------------------------------------------------------------------------

func _on_tab(i: int) -> void:
	tab = i
	rebuild()


func _repair_body() -> void:
	GameState.repair_body()
	rebuild()


func _on_shop_slot(i: int, slots: Array) -> void:
	shop_slot = String(slots[i])
	rebuild()


func _fit(i: int) -> void:
	GameState.install_from_inventory(i)
	rebuild()


func _sell(i: int) -> void:
	GameState.sell_inventory(i)
	rebuild()


func _remove(slot: String) -> void:
	GameState.remove_to_inventory(slot)
	rebuild()


func _sell_car() -> void:
	GameState.sell_car()
	goto("menu")


# --- 3D view controls ------------------------------------------------------------------------

static var wear_on := false


func _world() -> GarageWorld:
	return router.get("world") if router != null else null


func _view_overview() -> void:
	if _world():
		_world().focus_overview()


func _view_bay() -> void:
	if _world():
		_world().focus_part("")


func _toggle_hood() -> void:
	if _world():
		_world().set_hood(not _world().hood_open)


func _toggle_wear() -> void:
	wear_on = not wear_on
	if _world():
		if wear_on:
			_world().focus_part("")
		_world().show_wear(wear_on)


func _toggle_lift() -> void:
	var w := _world()
	if w:
		w.set_lift(not w.lifted)
		rebuild()


func _toggle_wheel() -> void:
	var w := _world()
	if w:
		w.set_wheel_off(not w.wheel_off)
		if not w.wheel_off:
			w.focus_overview()
		rebuild()


## Front view, low, to see camber; jumps to the tune tab's alignment section.
func _view_alignment() -> void:
	var w := _world()
	if w:
		w.focus_overview()
		w.cam.auto_orbit = false
		w.cam.orbit_yaw = 0.0
		w.cam.orbit_pitch = 0.04
		w.cam.orbit_dist = 5.0
	if tab != 3:
		tab = 3
		rebuild()


func _show_part(slot: String) -> void:
	var w := _world()
	if w == null:
		return
	var where := EngineBay.location_hint(slot)
	if where != "":
		w.focus_overview()
		UIToast.pop(self, "%s is %s." % [PartsDatabase.slot_name(slot), where])
	else:
		w.focus_part(slot)
