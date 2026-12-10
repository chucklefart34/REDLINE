class_name DriveSession
extends Node3D
## Shared driving setup for races and free roam: the player's car (with damage), chase camera,
## HUD with analogue gauges, touch controls, speed blur, engine sound, and a pause menu.

signal exit_requested(result: Dictionary)

var build: VehicleBuild
var spec: VehicleSpec
var car: CarController
var cam: ChaseCamera
var hud: DriveHUD
var touch: TouchControls
var audio: EngineAudio
var impacts: PackedStringArray = []
var failure := ""
var _blur: ColorRect
var _pause: PanelContainer
var _ui: Control
var _ui_layers: Array[Node] = []


func setup_session(b: VehicleBuild) -> void:
	build = b


func spawn_player(at: Transform3D) -> void:
	spec = VehicleSpec.from_build(build)
	car = CarController.new()
	car.name = "PlayerCar"
	car.setup(spec)
	add_child(car)
	car.global_transform = at
	car.add_headlights()
	car.damage_enabled = true
	car.impacted.connect(_on_impact)
	car.shifted.connect(func(_g: int) -> void: Quality.haptic(0.12))
	car.failed.connect(_on_failed)
	cam = ChaseCamera.new()
	add_child(cam)
	cam.target = car
	cam.current = true
	cam.global_position = at.origin - at.basis.z * 6.0 + Vector3.UP * 2.0
	audio = EngineAudio.new()
	audio.car = car
	add_child(audio)
	_build_ui()
	apply_settings()


func _build_ui() -> void:
	var blur_layer := CanvasLayer.new()
	blur_layer.layer = 0
	add_child(blur_layer)
	_ui_layers.append(blur_layer)
	_blur = ColorRect.new()
	_blur.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_blur.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var sm := ShaderMaterial.new()
	sm.shader = load("res://shaders/speed_blur.gdshader")
	_blur.material = sm
	blur_layer.add_child(_blur)
	var layer := CanvasLayer.new()
	layer.layer = 1
	layer.process_mode = Node.PROCESS_MODE_ALWAYS
	add_child(layer)
	_ui_layers.append(layer)
	_ui = Control.new()
	_ui.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_ui.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_ui.theme = UITheme.get_theme()
	layer.add_child(_ui)
	touch = TouchControls.new()
	_ui.add_child(touch)
	hud = DriveHUD.new()
	_ui.add_child(hud)
	hud.set_car(car)
	hud.menu_pressed.connect(open_pause)
	hud.reset_pressed.connect(reset_player)
	hud.camera_pressed.connect(_cycle_cam)
	UITheme.animate_in(hud)


func _cycle_cam() -> void:
	if cam != null:
		cam.cycle_mode()


func _clear_ui() -> void:
	for n in _ui_layers:
		if is_instance_valid(n):
			n.queue_free()
	_ui_layers.clear()


func apply_settings() -> void:
	var auto := bool(SaveManager.setting("auto_transmission", true)) or UIManager.is_portrait
	var assists := bool(SaveManager.setting("traction_control", true))
	car.set_auto(auto)
	car.traction_control = assists
	car.abs_enabled = assists
	touch.manual_shifting = not auto
	# Mouse-to-touch emulation makes desktops report a touchscreen, so go by platform.
	touch.visible = OS.has_feature("mobile") or OS.has_feature("web_android") or OS.has_feature("web_ios") or bool(SaveManager.setting("touch_controls", false))
	hud.touch_mode = touch.visible
	touch.relayout()
	hud.relayout()
	_blur.visible = bool(SaveManager.setting("motion_blur", not OS.has_feature("mobile")))


func _process(_delta: float) -> void:
	if car != null and is_instance_valid(car) and _blur != null and _blur.visible:
		var sp := absf(car.speed_ms)
		(_blur.material as ShaderMaterial).set_shader_parameter("strength", clampf((sp - 15.0) / 45.0, 0.0, 1.0) * 0.9)


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("pause"):
		open_pause()
		return
	if car == null or not is_instance_valid(car):
		return
	if event.is_action_pressed("reset_car"):
		reset_player()
	elif event.is_action_pressed("toggle_camera"):
		cam.cycle_mode()


## Overridden by races (reset onto the track); free roam resets upright in place.
func reset_player() -> void:
	car.reset_upright()


func _on_impact(energy: float, local_dir: Vector3) -> void:
	var line := DamageModel.impact(build, energy, local_dir)
	if line == "":
		return
	car.body.apply_damage(build.dents, true)
	car.update_headlight()
	Quality.haptic(clampf(energy / 120000.0, 0.3, 1.0))
	impacts.append(line)
	hud.show_message(line, 3.0)
	if DamageModel.is_totaled(build) and not car.engine_dead:
		car.engine_dead = true
		_on_failed("TOTALED. The chassis is bent beyond repair.")


func _on_failed(text: String) -> void:
	failure = text
	hud.show_message(text, 8.0)


func pause_options() -> Array:
	return [["Resume", close_pause], ["Back to garage", func() -> void: finish_session({})]]


func open_pause() -> void:
	if _pause != null:
		return
	GameInput.release_all()
	get_tree().paused = true
	_pause = PanelContainer.new()
	_pause.process_mode = Node.PROCESS_MODE_ALWAYS
	_pause.set_anchors_preset(Control.PRESET_CENTER)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 12)
	var title := Label.new()
	title.text = "PAUSED"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_font_size_override("font_size", 30)
	box.add_child(title)
	for opt: Array in pause_options():
		var b := UITheme.button(String(opt[0]), opt[1], 60)
		b.custom_minimum_size.x = 300
		box.add_child(b)
	_pause.add_child(box)
	_ui.add_child(_pause)
	UITheme.focus_first(box)
	_pause.position = (_ui.size - Vector2(340, 80.0 * pause_options().size() + 60.0)) * 0.5


func close_pause() -> void:
	get_tree().paused = false
	if _pause != null:
		_pause.queue_free()
		_pause = null


## Ends the session: applies wear for whatever was driven, then hands control back.
func finish_session(result: Dictionary) -> void:
	get_tree().paused = false
	var r := result.duplicate()
	if car != null and is_instance_valid(car) and build != null:
		r["wear"] = DamageModel.post_race(build, car.trip, car.stress_log)
		r["distance_m"] = float(car.trip.get("distance_m", 0.0))
	r["impacts"] = impacts
	r["failure"] = failure
	exit_requested.emit(r)
