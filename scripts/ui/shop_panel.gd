class_name ShopPanel
extends PanelContainer
## Dealership / used-lot sales panel shown in free roam when you drive in. Docks right in
## landscape, bottom in portrait. Selecting a car swings the camera to it on the lot.

var session: FreeRoamSession
var location := "lot"
var _box: VBoxContainer
var _selected := 0
var _msg: Label


func _ready() -> void:
	theme = UITheme.get_theme()
	UIManager.layout_changed.connect(func(_p: bool) -> void: _layout())
	_build()
	_layout()
	UITheme.animate_in(self)


func _offers() -> Array:
	return GameState.dealer_stock() if location == "dealer" else GameState.lot_offers


func _layout() -> void:
	var vp := get_viewport_rect().size
	var m := UIManager.safe_margins()
	if UIManager.is_portrait:
		position = Vector2(float(m["left"]) + 8.0, vp.y * 0.42)
		size = Vector2(vp.x - float(m["left"]) - float(m["right"]) - 16.0, vp.y * 0.58 - float(m["bottom"]) - 8.0)
	else:
		var w := clampf(vp.x * 0.42, 420.0, 640.0)
		position = Vector2(vp.x - w - float(m["right"]) - 12.0, float(m["top"]) + 12.0)
		size = Vector2(w, vp.y - float(m["top"]) - float(m["bottom"]) - 24.0)


func _build() -> void:
	for c in get_children():
		c.queue_free()
	var scroll := ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	add_child(scroll)
	_box = VBoxContainer.new()
	_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_box.add_theme_constant_override("separation", 10)
	scroll.add_child(_box)
	var title := "BAYSIDE MOTORS" if location == "dealer" else "HONEST KENJI'S USED CARS"
	_box.add_child(UITheme.header(title))
	var sub := "Clean cars, warranty-fresh. Trade-ins welcome." if location == "dealer" else "Sold as seen. Cheap cars hide expensive problems."
	_box.add_child(UITheme.label(sub, 17, Color(1, 1, 1, 0.65)))
	var credit := Economy.car_value(GameState.build) if GameState.build != null else 0
	_box.add_child(UITheme.label("Cash %s%s" % [UITheme.money(GameState.money), ("   ·   trade-in for your %s: %s" % [GameState.build.display_name(), UITheme.money(credit)]) if credit > 0 else ""], 18, UITheme.MINT))
	_msg = UITheme.label("", 17, Color(1, 0.5, 0.4))
	_box.add_child(_msg)
	var hidden := location == "lot" and GameState.difficulty == "iron"
	var offers := _offers()
	for i in offers.size():
		var e: Dictionary = offers[i]
		var b := VehicleBuild.from_dict(e["build"])
		var s := VehicleSpec.from_build(b)
		var card := PanelContainer.new()
		card.add_theme_stylebox_override("panel", UITheme.card_style(i == _selected))
		var v := VBoxContainer.new()
		card.add_child(v)
		var price := int(e["price"])
		v.add_child(UITheme.label("%s — %s" % [b.display_name(), UITheme.money(price)], 21, UITheme.ACCENT))
		var blurb := String(e.get("blurb", String(b.def.get("description", ""))))
		v.add_child(UITheme.label(blurb, 15, Color(1, 1, 1, 0.75)))
		var layout := String(b.def.get("layout", "FR"))
		var info := "%d hp · %d kg · %s · %s" % [int(s.engine.peak_hp()), int(s.mass_kg), layout, "turbo" if s.engine.induction != EngineModel.Induction.NA else "NA"]
		if location == "lot":
			var avg := 0.0
			for slot: String in b.installed.keys():
				avg += b.condition(slot)
			avg /= maxf(1.0, float(b.installed.size()))
			info += " · %d km · condition %s · belt %s" % [int(b.mileage_km), "?" if hidden else "%d%%" % int(avg * 100.0), "?" if hidden else "%d%%" % int(b.condition("timing") * 100.0)]
		v.add_child(UITheme.label(info, 15, UITheme.MINT))
		var row := HBoxContainer.new()
		var look := UITheme.button("Look", _look.bind(i), 48)
		look.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(look)
		var unlocked := bool(e.get("unlocked", true))
		var net := price - credit
		var label := ("Buy — %s after trade-in" % UITheme.money(maxi(net, 0))) if credit > 0 else "Buy %s" % UITheme.money(price)
		if not unlocked:
			label = "Locked — %d reputation" % int(e.get("rep_needed", 0))
		var buy := UITheme.button(label, _buy.bind(i), 48)
		buy.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		buy.disabled = not unlocked or GameState.money + credit < price
		row.add_child(buy)
		v.add_child(row)
		_box.add_child(card)
	var leave := UITheme.button("Leave" if GameState.build != null else "Back to menu", _leave, 52)
	_box.add_child(leave)
	UITheme.focus_first(_box)


func _look(i: int) -> void:
	_selected = i
	session.view_offer(i)
	_build()


func _buy(i: int) -> void:
	var err := session.buy(location, _offers()[i])
	if err != "":
		_msg.text = err
		return
	queue_free()


func _leave() -> void:
	session.close_shop()


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_cancel"):
		get_viewport().set_input_as_handled()
		_leave()
