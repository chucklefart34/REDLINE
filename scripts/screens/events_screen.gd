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
	_crown_card()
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


## The end of the career road: the Midnight Crown, a three-round series against Gen Kurosawa.
func _crown_card() -> void:
	var card := PanelContainer.new()
	card.add_theme_stylebox_override("panel", UITheme.card_style(false))
	var box := VBoxContainer.new()
	card.add_child(box)
	box.add_child(UITheme.label("THE MIDNIGHT CROWN", 22, Color(1.0, 0.4, 0.3)))
	var sr := GameState.series
	if not sr.is_empty():
		box.add_child(UITheme.label("Round %d of %d · Points: you %d, Gen 'The Foreman' Kurosawa %d (10-6-4-3-2-1)" % [int(sr["round"]) + 1, GameState.CROWN_ROUNDS, int(sr["you"]), int(sr["gen"])], 16, UITheme.MINT))
		box.add_child(UITheme.label("Lose the car and the series is over.", 14, Color(1, 1, 1, 0.6)))
		content.add_child(card)
		return
	var req := GameState.crown_requirements()
	box.add_child(UITheme.label("Three rounds against Gen 'The Foreman' Kurosawa and the best drivers on the Shutoko. Win on points and the crown is yours (%s)." % UITheme.money(GameState.CROWN_PRIZE), 15))
	box.add_child(UITheme.label("%s Reputation %d / %d" % ["✓" if bool(req["rep_ok"]) else "✗", int(req["rep"]), int(req["rep_needed"])], 15, UITheme.MINT if bool(req["rep_ok"]) else Color(1, 1, 1, 0.6)))
	var unb: Array = req["unbeaten"]
	if unb.is_empty():
		box.add_child(UITheme.label("✓ You've beaten every rival at least once", 15, UITheme.MINT))
	else:
		box.add_child(UITheme.label("✗ Still to beat: " + ", ".join(PackedStringArray(unb)), 15, Color(1, 1, 1, 0.6)))
	if int(GameState.career.get("crowns", 0)) > 0:
		box.add_child(UITheme.label("Crowns won: %d" % int(GameState.career["crowns"]), 15, UITheme.ACCENT))
	if bool(req["ready"]):
		var go := UITheme.button("Enter the Midnight Crown (%s)" % UITheme.money(GameState.CROWN_ENTRY), _start_crown, 54)
		go.disabled = not GameState.can_afford(GameState.CROWN_ENTRY)
		box.add_child(go)
	content.add_child(card)


func _start_crown() -> void:
	if GameState.start_crown():
		UIToast.pop(self, "Gen Kurosawa: \"So you're the one. Let's see what you've built.\"", 5.0)
	rebuild()
