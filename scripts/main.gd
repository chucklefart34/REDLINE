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
	"menu": MainMenuScreen, "garage": GarageScreen, "events": EventsScreen, "lot": LotScreen,
	"results": ResultsScreen, "settings": SettingsScreen,
}


func _ready() -> void:
	_layer = CanvasLayer.new()
	_layer.layer = 5
	add_child(_layer)
	var args := _args()
	var start := String(args.get("goto", "menu"))
	if start in ["race", "free", "garage", "events"] and GameState.build == null:
		GameState.buy_car({"price": 0, "build": GameState.lot_offers[0]["build"]})
		if _args().has("autodrive"):
			for slot: String in GameState.build.installed.keys():
				GameState.build.installed[slot]["condition"] = 1.0
			GameState.build.body_condition = 1.0
	if start == "race":
		GameState.refresh_events()
		goto("race", GameState.event_offers[1])
	else:
		goto(start)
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
		fs.start_free_roam(GameState.build)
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
