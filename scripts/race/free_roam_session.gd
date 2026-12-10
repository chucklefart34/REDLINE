class_name FreeRoamSession
extends DriveSession
## Cruise the port district. Cars are bought by driving to them:
## - Bayside Motors (dealership): clean cars, trade-ins, models unlock with reputation.
## - Honest Kenji's Used Cars: cheap project cars with hidden problems.
## Drive into a glowing marker and press Interact (F / Enter, Xbox X, or tap ENTER).
## Without a car you start on foot at the used lot.

var map: PortMap
var on_foot := false
var _near := ""
var _shop: ShopPanel
var _enter_btn: Button
var _view_cam: ChaseCamera
var activities: FreeRoamActivities


func start_free_roam(b: VehicleBuild, foot: bool = false) -> void:
	setup_session(b)
	Atmosphere.current = String(SaveManager.setting("free_roam_time", "night"))
	Atmosphere.weather = String(SaveManager.setting("free_roam_weather", "dry"))
	map = PortMap.new()
	add_child(map)
	map.populate_dealer(GameState.dealer_stock())
	map.populate_lot(GameState.lot_offers)
	activities = FreeRoamActivities.new()
	add_child(activities)
	activities.setup(self, map.wangan.road)
	if b == null or foot:
		on_foot = true
		_start_on_foot()
	else:
		spawn_player(map.spawn)
		activities.set_player(car)
		_after_ui()


func _start_on_foot() -> void:
	_view_cam = ChaseCamera.new()
	_view_cam.mode = ChaseCamera.Mode.ORBIT
	add_child(_view_cam)
	_view_cam.current = true
	_build_ui()
	_after_ui()
	open_shop("lot")


func _after_ui() -> void:
	_enter_btn = UITheme.button("ENTER", _interact, 64)
	_enter_btn.custom_minimum_size = Vector2(200, 64)
	_enter_btn.visible = false
	_ui.add_child(_enter_btn)
	hud.race_info = "FREE ROAM — Port District"


func _process(delta: float) -> void:
	super._process(delta)
	if _shop != null or car == null or not is_instance_valid(car):
		return
	_near = ""
	var best := INF
	for id: String in map.locations.keys():
		var loc: Dictionary = map.locations[id]
		var d := car.global_position.distance_to(loc["pos"])
		if d < float(loc["radius"]) and absf(car.speed_ms) < 4.0:
			_near = id
		best = minf(best, d)
	var lines := PackedStringArray(["FREE ROAM — Port District"])
	for t in [activities.trial_text(), activities.challenge_text(), activities.delivery_text()]:
		if t != "":
			lines.append(t)
	var cr := activities.challengeable()
	if _near == "" and not cr.is_empty():
		var key2 := "X" if GameInput.kind == "gamepad" else ("tap ENTER" if GameInput.kind == "touch" else "F")
		lines.append("%s is cruising: press %s to race for %s" % [String(cr["name"]), key2, UITheme.money(FreeRoamActivities.WAGER * 2)])
	if _near != "":
		var key := "X" if GameInput.kind == "gamepad" else ("tap ENTER" if GameInput.kind == "touch" else "F")
		lines.append("%s — press %s" % [String(map.locations[_near]["name"]), key])
	else:
		for id: String in map.locations.keys():
			var loc: Dictionary = map.locations[id]
			lines.append("%s  %d m %s" % [String(loc["name"]), int(car.global_position.distance_to(loc["pos"])), _direction(loc["pos"])])
	hud.race_info = "\n".join(lines)
	_enter_btn.visible = _near != "" or not cr.is_empty()
	if _enter_btn.visible:
		var vp := _ui.size
		_enter_btn.position = Vector2(vp.x * 0.5 - 100.0, vp.y * 0.62)


func _direction(target: Vector3) -> String:
	var local := car.to_local(target)
	var a := rad_to_deg(atan2(local.x, local.z))
	if absf(a) < 30.0:
		return "ahead"
	if absf(a) > 150.0:
		return "behind"
	return "to the left" if a > 0.0 else "to the right"


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("interact") and _shop == null and (_near != "" or not activities.challengeable().is_empty()):
		_interact()
		return
	super._unhandled_input(event)


func _interact() -> void:
	if _near == "freight":
		activities.start_delivery()
	elif _near != "":
		open_shop(_near)
	else:
		activities.start_challenge(activities.challengeable())


func open_shop(location: String) -> void:
	if _shop != null:
		return
	GameInput.release_all()
	if car != null and is_instance_valid(car):
		car.frozen = true
	_enter_btn.visible = false
	if _view_cam == null:
		_view_cam = ChaseCamera.new()
		_view_cam.mode = ChaseCamera.Mode.ORBIT
		add_child(_view_cam)
	_view_cam.current = true
	hud.visible = false
	touch.visible = false
	_shop = ShopPanel.new()
	_shop.session = self
	_shop.location = location
	_ui.add_child(_shop)
	view_offer(0)


## Swing the showroom camera to the n-th car on display.
func view_offer(index: int) -> void:
	var cd := map.display_car(_shop.location if _shop != null else "lot", index)
	if cd != null and _view_cam != null:
		_view_cam.target = cd
		_view_cam.orbit_dist = 6.0
		_view_cam.orbit_pitch = 0.22
		_view_cam.auto_orbit = true
		_view_cam.frame_h = 0.0 if UIManager.is_portrait else 1.6
		_view_cam.frame_v = -1.0 if UIManager.is_portrait else 0.0


func close_shop() -> void:
	if _shop != null:
		_shop.queue_free()
		_shop = null
	if car != null and is_instance_valid(car):
		car.frozen = false
		cam.current = true
		hud.visible = true
		apply_settings()
	elif on_foot:
		finish_session({"free_roam": true, "no_car": true})


## Buy an offer. Returns an error message, or "" on success.
func buy(location: String, offer: Dictionary) -> String:
	var price := int(offer["price"])
	var had_car := GameState.build != null
	if not GameState.purchase_car(offer["build"], price, had_car):
		return "Not enough money (trade-in included)."
	var exit: Transform3D = map.locations[location]["exit"]
	if car != null and is_instance_valid(car):
		car.queue_free()
		car = null
		audio.queue_free()
		cam.queue_free()
	_clear_ui()   # rebuild the HUD around the new car
	build = GameState.build
	on_foot = false
	_shop = null
	map.populate_dealer(GameState.dealer_stock())
	map.populate_lot(GameState.lot_offers)
	spawn_player(exit)
	activities.set_player(car)
	_after_ui()
	hud.show_message("Your %s is ready. Drive safe." % build.display_name(), 5.0)
	return ""


func pause_options() -> Array:
	var nxt := _next_time()
	return [["Resume", close_pause], ["Time of day: %s → %s" % [Atmosphere.LABELS[map.atmosphere.time], Atmosphere.LABELS[nxt]], _cycle_time],
		["Weather: %s → %s" % ["Rain" if map.atmosphere.raining else "Dry", "Dry" if map.atmosphere.raining else "Rain"], _toggle_rain],
		["Back to garage", func() -> void: finish_session({"free_roam": true})]]


func _next_time() -> String:
	var i := Atmosphere.TIMES.find(map.atmosphere.time)
	return Atmosphere.TIMES[(i + 1) % Atmosphere.TIMES.size()]


## Changes the time live: sky, sun, lamps and windows all update in place. Air temperature
## follows (the tyres and radiator feel it from here on).
func _cycle_time() -> void:
	var t := _next_time()
	map.atmosphere.apply(t)
	Atmosphere.current = t
	SaveManager.set_setting("free_roam_time", t)
	if car != null:
		car.ambient_c = Atmosphere.ambient_for(t)
	close_pause()


func _on_impact(energy: float, local_dir: Vector3) -> void:
	super(energy, local_dir)
	if energy > 3000.0:
		activities.knock()


func _toggle_rain() -> void:
	map.atmosphere.set_rain(not map.atmosphere.raining)
	SaveManager.set_setting("free_roam_weather", Atmosphere.weather)
	close_pause()
