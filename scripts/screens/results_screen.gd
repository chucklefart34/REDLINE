class_name ResultsScreen
extends Screen
## After a race (or a drive): result, money, the standings, and the mechanic's damage report.
## If the car was lost, the run summary.


func panel_width_landscape() -> float:
	return 0.55


func build_content() -> void:
	var r := GameState.last_result
	var lost := String(r.get("lost", ""))
	var free_roam := bool(r.get("free_roam", false))
	if lost != "":
		header("CAR LOST", "")
		content.add_child(UITheme.label(lost.to_upper(), 30, Color(1, 0.35, 0.3)))
		content.add_child(UITheme.label("The car and everything bolted to it are gone. Your reputation and knowledge stay.", 17))
		if int(r.get("payout", 0)) > 0:
			content.add_child(UITheme.label("Insurance paid %s." % UITheme.money(int(r["payout"])), 17, UITheme.MINT))
		if not GameState.history.is_empty():
			var h: Dictionary = GameState.history[0]
			content.add_child(UITheme.label("Run #%d: %d races, %d wins, %s earned." % [int(h.get("number", 0)), int(h.get("races", 0)), int(h.get("wins", 0)), UITheme.money(int(h.get("earned", 0)))], 17, UITheme.ACCENT))
	elif free_roam:
		header("BACK IN THE GARAGE", "")
		content.add_child(UITheme.label("Drove %.1f km around the port." % (float(r.get("distance_m", 0.0)) / 1000.0), 18))
	else:
		header("RESULT", "")
		var dnf := bool(r.get("dnf", false))
		content.add_child(UITheme.label("DNF" if dnf else "P%d of %d" % [int(r.get("position", 0)), int(r.get("racers", 0))], 44, Color(1, 0.4, 0.3) if dnf else UITheme.ACCENT))
		content.add_child(UITheme.label("Prize %s · +%d reputation · time %s" % [UITheme.money(int(r.get("prize", 0))), int(r.get("rep", 0)), RaceSession._fmt_time(float(r.get("time", 0.0)))], 18, UITheme.MINT))
		for row: Dictionary in r.get("table", []):
			content.add_child(UITheme.label("%s %s" % [String(row["name"]).rpad(14), String(row["time"])], 16, UITheme.ACCENT if bool(row["player"]) else Color(1, 1, 1, 0.75)))
	var rv: Dictionary = r.get("rival", {})
	if not rv.is_empty():
		sep()
		content.add_child(UITheme.label(String(rv["name"]).to_upper(), 20, Color(1.0, 0.4, 0.3)))
		content.add_child(UITheme.label("\"%s\"" % String(rv["line"]), 18))
		content.add_child(UITheme.label(String(rv["record"]), 15, Color(1, 1, 1, 0.6)))
	var cr: Dictionary = r.get("crown", {})
	if not cr.is_empty():
		sep()
		if bool(cr["done"]):
			if bool(cr["won"]):
				content.add_child(UITheme.label("YOU WEAR THE MIDNIGHT CROWN", 30, UITheme.ACCENT))
				content.add_child(UITheme.label("%d points to %d. %s prize, and every crew on the Shutoko knows the name." % [int(cr["you"]), int(cr["gen"]), UITheme.money(GameState.CROWN_PRIZE)], 17, UITheme.MINT))
			else:
				content.add_child(UITheme.label("THE FOREMAN KEEPS HIS CROWN", 26, Color(1, 0.4, 0.3)))
				content.add_child(UITheme.label("%d points to %d. Build better, come back." % [int(cr["you"]), int(cr["gen"])], 17))
		else:
			content.add_child(UITheme.label("MIDNIGHT CROWN after round %d: you %d, Gen %d" % [int(cr["round"]), int(cr["you"]), int(cr["gen"])], 20, UITheme.ACCENT))
	var pw: Dictionary = r.get("pink_win", {})
	if not pw.is_empty() and GameState.build != null:
		sep()
		content.add_child(UITheme.label("YOU WON THE PINK SLIP", 24, UITheme.MINT))
		var theirs := VehicleBuild.from_dict(pw["build"])
		content.add_child(UITheme.label("%s hands over the keys to a %s. Worth about %s; yours is worth about %s." % [String(pw["name"]), theirs.display_name(), UITheme.money(Economy.car_value(theirs)), UITheme.money(Economy.car_value(GameState.build))], 16))
		content.add_child(UITheme.button("Keep their car (sell mine)", func() -> void: _pink(true), 54))
		content.add_child(UITheme.button("Sell their car", func() -> void: _pink(false), 54))
	sep()
	content.add_child(UITheme.label("MECHANIC'S REPORT", 20, UITheme.ACCENT))
	var any := false
	if String(r.get("failure", "")) != "":
		content.add_child(UITheme.label(String(r["failure"]), 16, Color(1, 0.4, 0.33)))
		any = true
	for line in r.get("impacts", []):
		content.add_child(UITheme.label(String(line), 15, Color(1, 0.75, 0.35)))
		any = true
	for line in r.get("wear", []):
		content.add_child(UITheme.label(String(line), 15, Color(1, 1, 1, 0.75)))
		any = true
	if not any:
		content.add_child(UITheme.label("Nothing worth mentioning. Clean drive.", 15))
	sep()
	if GameState.build != null:
		content.add_child(UITheme.button("To the garage", func() -> void: goto("garage"), 60))
		content.add_child(UITheme.button("Main menu", func() -> void: goto("menu"), 52))
	else:
		content.add_child(UITheme.button("Walk to the used car lot", func() -> void: goto("free", {"on_foot": true}), 60))


func _pink(keep: bool) -> void:
	var v := GameState.claim_pink_slip(keep)
	UIToast.pop(self, ("Your old car sold for %s. Enjoy the new ride." if keep else "Sold their car for %s.") % UITheme.money(v), 4.0)
	rebuild()
