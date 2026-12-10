class_name EventsScreen
extends Screen
## Tonight's events: one easier, one at your level, one that's a stretch. Each has its own
## randomly generated track. Entry fees are paid up front; prizes go to the top three.


func build_content() -> void:
	header("TONIGHT'S EVENTS", "menu")
	var b := GameState.build
	var spec := VehicleSpec.from_build(b)
	var crit: PackedStringArray = []
	for n: Dictionary in spec.notes:
		if int(n["severity"]) == 2:
			crit.append(String(n["text"]))
	if not crit.is_empty():
		var warn := UITheme.label("⚠ Your mechanic says: " + crit[0], 15, Color(1, 0.45, 0.35))
		content.add_child(warn)
	content.add_child(UITheme.label("Car: %d hp, %d kg, body %d%%. If it's destroyed out there, it's gone." % [int(spec.engine.peak_hp()), int(spec.mass_kg), int(b.body_condition * 100.0)], 15, Color(1, 1, 1, 0.6)))
	for ev: Dictionary in GameState.event_offers:
		var card := PanelContainer.new()
		var box := VBoxContainer.new()
		card.add_child(box)
		box.add_child(UITheme.label(String(ev["title"]), 19, UITheme.ACCENT))
		var kind := "%d-lap circuit, %.1f km/lap" % [int(ev["laps"]), float(ev["length_m"]) / 1000.0] if String(ev["type"]) == "circuit" else "Point-to-point sprint, %.1f km" % (float(ev["length_m"]) / 1000.0)
		var prizes: Array = ev["prizes"]
		var rival := GameState.rival_by_id(String(ev.get("rival_id", "")))
		if not rival.is_empty():
			var txt := "RIVAL: %s · %s · %s" % [Rivals.display_name(rival), Rivals.style_label(rival), Rivals.record_text(rival)]
			if bool(ev.get("pink_slip", false)):
				txt = "%s wants your car. Winner takes the loser's keys. No insurance." % Rivals.display_name(rival)
			box.add_child(UITheme.label(txt, 15, Color(1.0, 0.45, 0.35)))
		var tod := String(ev.get("time", "night"))
		box.add_child(UITheme.label("%s · %d rivals · Tier %d · %s (%d°C)" % [kind, int(ev["rivals"]), int(ev["tier"]) + 1, Atmosphere.LABELS.get(tod, "Night") + (", rain" if String(ev.get("weather", "dry")) == "rain" else ""), int(Atmosphere.ambient_for(tod))], 15))
		box.add_child(UITheme.label("Entry %s · Prizes %s / %s / %s · +%d rep for a win" % [UITheme.money(int(ev["entry"])), UITheme.money(int(prizes[0])), UITheme.money(int(prizes[1])), UITheme.money(int(prizes[2])), int(ev["rep"])], 15, UITheme.MINT))
		var go := UITheme.button("Enter (%s)" % UITheme.money(int(ev["entry"])), _enter.bind(ev), 52)
		go.disabled = not spec.drivable or not GameState.can_afford(int(ev["entry"]))
		box.add_child(go)
		content.add_child(card)


func _enter(ev: Dictionary) -> void:
	if GameState.enter_event(ev):
		goto("race", ev)
