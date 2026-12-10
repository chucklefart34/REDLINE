class_name MainMenuScreen
extends Screen
## Hub between runs and races: what you've got, and where to go next.


func _init() -> void:
	dock_left = true


func panel_width_landscape() -> float:
	return 0.36


func panel_height_portrait() -> float:
	return 0.55


func build_content() -> void:
	content.add_child(UITheme.header("REDLINE", 64))
	var tag := UITheme.label("B U I L T   T O   R I S K", 17, UITheme.ACCENT)
	content.add_child(tag)
	sep()
	var tier_name: String = RaceGen.TIERS[GameState.tier()]["name"]
	content.add_child(UITheme.label("%s   ·   Rep %d (%s)   ·   %s" % [UITheme.money(GameState.money), GameState.reputation, tier_name, GameState.difficulty.capitalize()], 18, UITheme.MINT))
	var c := GameState.career
	var nxt := (GameState.tier() + 1) * GameState.REP_PER_TIER
	var next_txt := "next tier at %d rep" % nxt if GameState.tier() < RaceGen.TIERS.size() - 1 else ("Midnight Crown at %d rep" % GameState.CROWN_REP if GameState.reputation < GameState.CROWN_REP else "the Midnight Crown is waiting")
	content.add_child(UITheme.label("Career: %d races, %d wins, %d crowns · %s" % [int(c["races"]), int(c["wins"]), int(c["crowns"]), next_txt], 15, Color(1, 1, 1, 0.6)))
	var b := GameState.build
	if b != null:
		var s := VehicleSpec.from_build(b)
		var crit := 0
		for n: Dictionary in s.notes:
			if int(n["severity"]) == 2:
				crit += 1
		var r := GameState.run
		content.add_child(UITheme.label("Run #%d: %s" % [int(r.get("number", 1)), b.display_name()], 20))
		content.add_child(UITheme.label("%d hp · %d kg · body %d%% · %d km · %d races, %d wins" % [int(s.engine.peak_hp()), int(s.mass_kg), int(b.body_condition * 100.0), int(b.mileage_km), int(r.get("races", 0)), int(r.get("wins", 0))], 16, Color(1, 1, 1, 0.7)))
		if crit > 0 or not s.drivable:
			content.add_child(UITheme.label("⚠ Mechanic: %d critical issue%s — check the garage before racing." % [crit, "" if crit == 1 else "s"], 16, Color(1, 0.45, 0.35)))
		sep()
		var race := UITheme.button("RACE", func() -> void: goto("events"), 68)
		race.disabled = not s.drivable
		content.add_child(race)
		content.add_child(UITheme.button("GARAGE", func() -> void: goto("garage"), 60))
		var fr := UITheme.button("FREE ROAM — Port District · Dealership", func() -> void: goto("free"), 60)
		fr.disabled = not s.drivable
		content.add_child(fr)
	else:
		content.add_child(UITheme.label("No car. Every run starts with a cheap used car — pick one, build it, race it, and try not to lose it.", 18))
		sep()
		content.add_child(UITheme.button("WALK TO THE USED CAR LOT", func() -> void: goto("free", {"on_foot": true}), 68))
	content.add_child(UITheme.button("Settings & history", func() -> void: goto("settings"), 52))
