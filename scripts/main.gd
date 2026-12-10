extends Node
## App router. Menus live over the 3D workshop (GarageWorld); races and free roam are separate
## scenes that replace it, so the garage and the driving never share a screen.
##
## Debug command line (after `--`):  --goto=menu|garage|events|lot|settings|race|free
##   --shot=/path.png --shot-delay=4   capture a screenshot and quit (used for visual checks)

var world: GarageWorld
var session: DriveSession
var _layer: CanvasLayer
var _screen: Control
var _event: Dictionary = {}

var SCREENS := {
	"menu": MainMenuScreen, "garage": GarageScreen, "events": EventsScreen,
	"results": ResultsScreen, "settings": SettingsScreen, "controls": ControlsScreen,
}


func _ready() -> void:
	Quality.apply(get_viewport())
	_layer = CanvasLayer.new()
	_layer.layer = 5
	add_child(_layer)
	var args := _args()
	var start := String(args.get("goto", "menu"))
	if start in ["race", "garage", "events"] and GameState.build == null:
		GameState.buy_car({"price": 0, "build": GameState.lot_offers[0]["build"]})
		if _args().has("autodrive"):
			for slot: String in GameState.build.installed.keys():
				GameState.build.installed[slot]["condition"] = 1.0
			GameState.build.body_condition = 1.0
	if args.has("time"):
		# Debug: --time=night|dusk|dawn
		SaveManager.set_setting("free_roam_time", String(args["time"]))
	if args.has("weather"):
		SaveManager.set_setting("free_roam_weather", String(args["weather"]))
	if args.has("teleport") and GameState.build == null:
		GameState.buy_car({"price": 0, "build": VehicleBuild.create_stock("hoshino_kestrel_87").to_dict()})
	if start == "race":
		GameState.refresh_events()
		var ev: Dictionary = GameState.event_offers[1]
		if args.has("time"):
			ev["time"] = String(args["time"])
		if args.has("rival"):
			ev["rival_id"] = String(args["rival"])
		if args.has("weather"):
			ev["weather"] = String(args["weather"])
		goto("race", ev)
	else:
		goto(start)
	if args.has("bay") and world != null:
		# Debug: open the hood on a part, e.g. --bay=head
		await get_tree().create_timer(0.5).timeout
		world.focus_part(String(args["bay"]))
	if args.has("dents") and GameState.build != null:
		# Debug: --dents=front,left  (heavy damage on those zones)
		for z in String(args["dents"]).split(","):
			GameState.build.dents[z] = 0.75
		GameState.save()
	if args.has("lift") and world != null:
		# Debug: --lift=up|wheel|align|install:<slot>
		await get_tree().create_timer(0.5).timeout
		match String(args["lift"]):
			"up":
				world.set_lift(true)
			"wheel":
				world.set_wheel_off(true)
			"align":
				world._last_vehicle = ""
				GameState.build.install("springs", "stancelab_coilover_springs")
				GameState.build.set_tune("camber_f", -4.0)
				GameState.build.set_tune("camber_r", -3.0)
				GameState.save()
				world.cam.auto_orbit = false
				world.cam.orbit_yaw = 0.0
				world.cam.orbit_pitch = 0.04
				world.cam.orbit_dist = 5.0
			var other:
				if String(other).begins_with("install:"):
					var slot := String(other).substr(8)
					world._last_parts.erase(slot)
					world._last_parts[slot] = "x"
					GameState.save()
	if args.has("teleport") and session is FreeRoamSession:
		# Debug: --teleport=dealer|lot
		var fr := session as FreeRoamSession
		var tp := String(args["teleport"])
		if tp == "ramp" or tp == "wangan":
			var rp := fr.map.wangan.ramp_points
			var t: Transform3D = Transform3D(Basis(), rp[8] + Vector3(0, 0.7, 0)) if tp == "ramp" else fr.map.wangan.road.frame_at(40, 2.0, 0.7)
			fr.car.reset_to(t)
			fr.car.player_controlled = false
			fr.car.set_auto(true)
			fr.car.ai_throttle = 0.3
			if args.has("shot"):
				_screenshot(String(args["shot"]), float(args.get("shot-delay", 4.0)))
			return
		var loc: Dictionary = fr.map.locations[tp]
		fr.car.reset_to(Transform3D(Basis(Vector3.UP, PI if String(args["teleport"]) == "dealer" else 0.0), loc["pos"] + Vector3(0, 0.7, -14.0 if String(args["teleport"]) == "dealer" else 12.0)))
		fr.car.player_controlled = false
		if args.has("shop"):
			await get_tree().create_timer(1.0).timeout
			fr.open_shop(String(args["teleport"]))
	if args.has("shot"):
		_screenshot(String(args["shot"]), float(args.get("shot-delay", 4.0)))


func goto(name: String, arg: Variant = null) -> void:
	get_tree().paused = false
	GameInput.release_all()
	if _screen != null:
		_screen.queue_free()
		_screen = null
	if name == "race" or name == "free":
		_free_world()
		_start_session(name, arg)
		return
	if session != null:
		session.queue_free()
		session = null
	if world == null:
		world = GarageWorld.new()
		add_child(world)
	world.show_car(GameState.build)
	if not SCREENS.has(name):
		name = "menu"
	var s: Screen = SCREENS[name].new()
	s.router = self
	_screen = s
	_layer.add_child(s)


func _free_world() -> void:
	if world != null:
		world.queue_free()
		world = null


func _start_session(kind: String, arg: Variant) -> void:
	if session != null:
		session.queue_free()
	if kind == "race":
		_event = arg
		var rs := RaceSession.new()
		session = rs
		add_child(rs)
		rs.start_race(_event, GameState.build)
	else:
		var fs := FreeRoamSession.new()
		session = fs
		add_child(fs)
		var foot := arg is Dictionary and bool((arg as Dictionary).get("on_foot", false))
		fs.start_free_roam(GameState.build, foot or GameState.build == null)
	session.exit_requested.connect(_on_session_done.bind(kind))
	if _args().has("autodrive"):
		# Debug/visual checks: let the AI drive the player's car.
		if kind == "race":
			var rs2 := session as RaceSession
			var ai := AIDriver.new()
			rs2.add_child(ai)
			ai.setup(rs2.car, rs2.track.points, rs2.track.closed, rs2.track.lefts)
			ai.skill = 0.9
			ai.index = int(rs2.racers[rs2.racers.size() - 1]["index"])
		else:
			session.car.player_controlled = false
			session.car.ai_throttle = 0.55


func _on_session_done(result: Dictionary, kind: String) -> void:
	if kind == "race":
		GameState.apply_race_result(_event, result)
	else:
		if bool(result.get("no_car", false)) or GameState.build == null:
			goto.call_deferred("menu")
			return
		GameState.last_result = result.duplicate()
		GameState.last_result["free_roam"] = true
		if DamageModel.is_totaled(GameState.build):
			GameState.last_result["lost"] = "Totaled while cruising"
			GameState.last_result["payout"] = GameState.lose_car("Totaled while cruising")
		else:
			GameState.save()
	goto.call_deferred("results")


func _args() -> Dictionary:
	var out := {}
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--") and a.contains("="):
			var kv := a.substr(2).split("=", true, 1)
			out[kv[0]] = kv[1]
		elif a.begins_with("--"):
			out[a.substr(2)] = "1"
	return out


func _screenshot(path: String, delay: float) -> void:
	await get_tree().create_timer(delay).timeout
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(path)
	print("[screenshot] saved ", path)
	get_tree().quit()
