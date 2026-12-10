class_name RaceSession
extends DriveSession
## One race on a procedurally generated ("rogue") expressway. The player starts at the back
## of the grid. Positions come from distance along the track; circuits count laps across the
## start line. Ends with a result dictionary for GameState.apply_race_result().

const ROW_GAP := 3            # path points (x4 m) between grid rows

var event: Dictionary
var track: ExpresswayBuilder
var racers: Array = []        # [{name, car, ai, index, lap, progress, finished, time, player}]
var state := "countdown"
var countdown := 3.6
var race_time := 0.0
var laps := 1
var _end_timer := 0.0
var _finish_order := 0
var nemesis: Dictionary = {}    # the named rival in this race (from GameState.rivals), if any
var _nemesis_racer: Dictionary = {}


func start_race(ev: Dictionary, b: VehicleBuild) -> void:
	event = ev
	setup_session(b)
	Atmosphere.current = String(ev.get("time", "night"))
	Atmosphere.weather = String(ev.get("weather", "dry"))
	var tr := RaceGen.make_track(ev)
	var pts: PackedVector3Array = tr["points"]
	track = ExpresswayBuilder.new()
	add_child(track)
	track.build(pts, bool(tr["closed"]), {"seed": int(ev["seed"]), "elevated": true,
		"start_index": 0 if bool(tr["closed"]) else 6 + 5 * ROW_GAP})
	laps = int(ev.get("laps", 1)) if track.closed else 1
	var rng := RandomNumberGenerator.new()
	rng.seed = int(ev["seed"]) + 77
	var n_rivals := int(ev.get("rivals", 3))
	var total := n_rivals + 1
	nemesis = GameState.rival_by_id(String(ev.get("rival_id", "")))
	var styles := AIDriver.PERSONALITIES.keys()
	for k in total:
		var row := k / 2
		var lateral := 2.6 if k % 2 == 0 else -2.6
		var idx := _grid_index(row)
		var t := track.frame_at(idx, lateral, 0.7)
		if k == total - 1:
			spawn_player(t)
			car.frozen = true
			racers.append(_racer("You", car, null, idx, true))
		else:
			# The named rival lines up right in front of you.
			var is_nem := not nemesis.is_empty() and k == total - 2
			var rb := VehicleBuild.from_dict(nemesis["build"]) if is_nem else RaceGen.rival_build(int(ev.get("tier", 0)), rng)
			var rc := CarController.new()
			rc.setup(VehicleSpec.from_build(rb))
			add_child(rc)
			rc.global_transform = t
			rc.frozen = true
			var ai := AIDriver.new()
			add_child(ai)
			ai.setup(rc, track.points, track.closed, track.lefts)
			ai.skill = float(ev.get("skill", 0.88)) * rng.randf_range(0.96, 1.03)
			ai.set_lane(rng.randf_range(-2.4, 2.4))
			ai.index = idx
			var nm: String = RaceGen.DRIVERS[rng.randi() % RaceGen.DRIVERS.size()]
			ai.set_personality(String(styles[rng.randi() % styles.size()]))
			if is_nem:
				nm = Rivals.display_name(nemesis)
				ai.set_personality(String(nemesis["style"]))
				ai.skill = float(nemesis["skill"])
				_tag_car(rc, String(nemesis["tag"]).to_upper())
			ai.name_tag = nm
			var rr := _racer(nm, rc, ai, idx, false)
			if is_nem:
				_nemesis_racer = rr
			racers.append(rr)
	var all_cars: Array = []
	for r: Dictionary in racers:
		all_cars.append(r["car"])
	for r: Dictionary in racers:
		if r["ai"] != null:
			(r["ai"] as AIDriver).others = all_cars
	if not nemesis.is_empty():
		var line := Rivals.intro_line(nemesis, int(ev["seed"]))
		UIToast.pop(hud, "%s: \"%s\"" % [Rivals.display_name(nemesis), line], 5.0)
	hud.big_text = "3"


## Floating name over the rival's car so you know who you're fighting.
func _tag_car(c: CarController, text: String) -> void:
	var l := Label3D.new()
	l.text = text
	l.font = UITheme.font_heading()
	l.font_size = 64
	l.pixel_size = 0.006
	l.modulate = Color(1.0, 0.35, 0.25)
	l.outline_size = 12
	l.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	l.no_depth_test = true
	l.position = Vector3(0, 2.1, 0)
	c.add_child(l)


func _grid_index(row: int) -> int:
	if track.closed:
		return track.point_count() - 3 - row * ROW_GAP
	return 6 + (4 - row) * ROW_GAP


func _racer(nm: String, c: CarController, ai: AIDriver, idx: int, player: bool) -> Dictionary:
	return {"name": nm, "car": c, "ai": ai, "index": idx, "lap": -1 if track.closed else 0, "progress": 0.0,
		"finished": false, "time": 0.0, "player": player, "order": 0}


func _physics_process(delta: float) -> void:
	if racers.is_empty():
		return
	match state:
		"countdown":
			countdown -= delta
			hud.big_text = str(int(ceil(countdown))) if countdown > 0.6 else "GO!"
			if countdown <= 0.0:
				state = "racing"
				hud.big_text = ""
				for r: Dictionary in racers:
					(r["car"] as CarController).frozen = false
		"racing", "finishing":
			race_time += delta
			if state == "finishing":
				_end_timer -= delta
				if _end_timer <= 0.0:
					_end_race()
					return
	for r: Dictionary in racers:
		_update_progress(r)
	var order := standings()
	var me := _player()
	var pos := order.find(me) + 1
	if state != "countdown":
		var info := "POS %d/%d\n" % [pos, racers.size()]
		if track.closed:
			info += "LAP %d/%d\n" % [clampi(int(me["lap"]) + 1, 1, laps), laps]
		else:
			info += "%.1f km to go\n" % maxf(0.0, (track.total_length - float(me["progress"])) / 1000.0)
		info += _fmt_time(race_time)
		hud.race_info = info
	if state == "racing":
		if bool(me["finished"]):
			state = "finishing"
			_end_timer = 4.0
			hud.big_text = "P%d" % pos
		elif car.engine_dead:
			state = "finishing"
			_end_timer = 4.0
			hud.big_text = "DNF"
	if state == "racing" and car.global_position.y < ExpresswayBuilder.GROUND_Y + 2.0:
		reset_player()


func _update_progress(r: Dictionary) -> void:
	if bool(r["finished"]):
		return
	var c: CarController = r["car"]
	var prev := int(r["index"])
	var idx := AIDriver.nearest_index(c.global_position, prev, track.points, track.closed)
	var n := track.point_count()
	if track.closed:
		if prev > n * 0.8 and idx < n * 0.2:
			r["lap"] = int(r["lap"]) + 1
		elif prev < n * 0.2 and idx > n * 0.8:
			r["lap"] = int(r["lap"]) - 1
		r["progress"] = float(r["lap"]) * track.total_length + track.dists[idx]
		if int(r["lap"]) >= laps and state != "countdown":
			_finish(r)
	else:
		r["progress"] = track.dists[idx]
		if idx >= n - 5 and state != "countdown":
			_finish(r)
	r["index"] = idx


func _finish(r: Dictionary) -> void:
	r["finished"] = true
	r["time"] = race_time
	_finish_order += 1
	r["order"] = _finish_order
	if r["ai"] != null:
		(r["ai"] as AIDriver).active = false


func _player() -> Dictionary:
	for r: Dictionary in racers:
		if bool(r["player"]):
			return r
	return {}


## Finished cars in finishing order first, then everyone else by distance covered.
func standings() -> Array:
	var arr := racers.duplicate()
	arr.sort_custom(_ahead)
	return arr


static func _ahead(a: Dictionary, b: Dictionary) -> bool:
	if bool(a["finished"]) != bool(b["finished"]):
		return bool(a["finished"])
	if bool(a["finished"]):
		return int(a["order"]) < int(b["order"])
	return float(a["progress"]) > float(b["progress"])


func reset_player() -> void:
	var r := _player()
	var idx := int(r.get("index", 0))
	car.reset_to(track.frame_at(idx, 0.0, 0.7))


func pause_options() -> Array:
	return [["Resume", close_pause], ["Retire (DNF)", _retire]]


func _retire() -> void:
	close_pause()
	car.engine_dead = true
	failure = "Retired"


func _end_race() -> void:
	state = "done"
	var me := _player()
	var order := standings()
	var dnf := not bool(me["finished"])
	var table: Array = []
	for i in order.size():
		var r: Dictionary = order[i]
		table.append({"name": r["name"], "player": r["player"],
			"time": _fmt_time(float(r["time"])) if bool(r["finished"]) else ("DNF" if bool(r["player"]) and dnf else "—")})
	var res := {"position": order.find(me) + 1 if not dnf else racers.size(), "dnf": dnf,
		"time": race_time, "table": table, "racers": racers.size()}
	if not _nemesis_racer.is_empty():
		res["rival_pos"] = order.find(_nemesis_racer) + 1 if bool(_nemesis_racer["finished"]) else racers.size() + 1
	finish_session(res)


static func _fmt_time(t: float) -> String:
	return "%d:%04.1f" % [int(t / 60.0), fmod(t, 60.0)]
