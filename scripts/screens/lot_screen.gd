class_name LotScreen
extends Screen
## The used car lot: where every run begins. Condition is visible except in Iron Builder,
## where you only get the seller's word.


func build_content() -> void:
	header("USED CAR LOT", "menu")
	content.add_child(UITheme.label("Cheap cars hide expensive problems. Check the timing belt.", 16, Color(1, 1, 1, 0.6)))
	var hidden := GameState.difficulty == "iron"
	for i in GameState.lot_offers.size():
		var offer: Dictionary = GameState.lot_offers[i]
		var b := VehicleBuild.from_dict(offer["build"])
		var card := PanelContainer.new()
		var box := VBoxContainer.new()
		card.add_child(box)
		var top := HBoxContainer.new()
		var swatch := ColorRect.new()
		swatch.color = b.paint
		swatch.custom_minimum_size = Vector2(28, 28)
		top.add_child(swatch)
		var title := UITheme.label(" %s — %s" % [b.display_name(), UITheme.money(int(offer["price"]))], 20, UITheme.ACCENT)
		title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		top.add_child(title)
		box.add_child(top)
		box.add_child(UITheme.label("\"%s\"" % String(offer["blurb"]), 16, Color(1, 1, 1, 0.75)))
		var avg := 0.0
		for slot: String in b.installed.keys():
			avg += b.condition(slot)
		avg /= maxf(1.0, float(b.installed.size()))
		var cond_txt := "?" if hidden else "%d%%" % int(avg * 100.0)
		var belt := "?" if hidden else "%d%%" % int(b.condition("timing") * 100.0)
		box.add_child(UITheme.label("%d km · body %s · parts avg %s · timing belt %s" % [int(b.mileage_km), "?" if hidden else "%d%%" % int(b.body_condition * 100.0), cond_txt, belt], 16, UITheme.MINT))
		var row := HBoxContainer.new()
		var view := UITheme.button("Look", _preview.bind(b), 50)
		view.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(view)
		var buy := UITheme.button("Buy", _buy.bind(i), 50)
		buy.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		buy.disabled = not GameState.can_afford(int(offer["price"]))
		row.add_child(buy)
		box.add_child(row)
		content.add_child(card)


func _preview(b: VehicleBuild) -> void:
	var world: GarageWorld = router.get("world")
	if world != null:
		world.show_car(b)


func _buy(i: int) -> void:
	if GameState.buy_car(GameState.lot_offers[i]):
		goto("garage")
