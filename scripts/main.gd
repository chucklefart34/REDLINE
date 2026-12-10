extends Node
## Milestone 1 entry point: test track, the player's current build as a drivable car,
## chase camera, HUD, touch controls and the parts bench. Builds are saved between sessions.

const START_VEHICLE := "hoshino_kestrel_87"

var build: VehicleBuild
var spec: VehicleSpec
var car: CarController
var track: TestTrack
var cam: ChaseCamera
var hud: DriveHUD
var touch: TouchControls
var bench: GarageBench


func _ready() -> void:
	track = TestTrack.new()
	add_child(track)
	cam = ChaseCamera.new()
	add_child(cam)
	cam.current = true

	var saved: Dictionary = SaveManager.data.get("current_build", {})
	build = VehicleBuild.from_dict(saved) if not saved.is_empty() else null
	if build == null:
		build = VehicleBuild.create_stock(START_VEHICLE)

	var ui := CanvasLayer.new()
	add_child(ui)
	var root := Control.new()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var theme := Theme.new()
	theme.default_font_size = 20
	root.theme = theme
	ui.add_child(root)
	touch = TouchControls.new()
	root.add_child(touch)
	hud = DriveHUD.new()
	root.add_child(hud)
	bench = GarageBench.new()
	bench.hide()
	root.add_child(bench)

	hud.bench_pressed.connect(_open_bench)
	hud.reset_pressed.connect(func() -> void: car.reset_upright())
	hud.camera_pressed.connect(func() -> void: cam.cycle_mode())
	hud.gearbox_toggled.connect(_on_gearbox_toggled)
	hud.assists_toggled.connect(_on_assists_toggled)
	bench.build_changed.connect(_on_build_changed)
	bench.closed.connect(_on_bench_closed)
	UIManager.layout_changed.connect(_on_layout_changed)

	_spawn_car(track.spawn_transform)
	_on_layout_changed(UIManager.is_portrait)


func _spawn_car(at: Transform3D) -> void:
	if car != null and is_instance_valid(car):
		car.queue_free()
	spec = VehicleSpec.from_build(build)
	car = CarController.new()
	car.name = "PlayerCar"
	car.setup(spec)
	add_child(car)
	car.global_transform = at
	_apply_settings()
	cam.target = car
	hud.car = car


func _apply_settings() -> void:
	var auto := bool(SaveManager.setting("auto_transmission", true)) or UIManager.is_portrait
	var assists := bool(SaveManager.setting("traction_control", true))
	car.set_auto(auto)
	car.traction_control = assists
	car.abs_enabled = assists
	touch.manual_shifting = not auto
	touch.relayout()
	hud.sync_buttons(auto, assists)


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("reset_car"):
		car.reset_upright()
	elif event.is_action_pressed("toggle_camera"):
		cam.cycle_mode()


func _open_bench() -> void:
	GameInput.release_all()
	touch.hide()
	cam.mode = ChaseCamera.Mode.ORBIT
	bench.open(build, spec)


func _on_bench_closed() -> void:
	touch.show()
	cam.mode = ChaseCamera.Mode.CHASE


func _on_build_changed() -> void:
	# Respawn the car where it stands so the new parts take physical effect immediately.
	var t := car.global_transform
	var yaw := atan2(t.basis.z.x, t.basis.z.z)
	_spawn_car(Transform3D(Basis(Vector3.UP, yaw), t.origin + Vector3.UP * 0.4))
	cam.mode = ChaseCamera.Mode.ORBIT
	SaveManager.data["current_build"] = build.to_dict()
	SaveManager.save_game()


func _on_gearbox_toggled(auto: bool) -> void:
	SaveManager.set_setting("auto_transmission", auto)
	_apply_settings()


func _on_assists_toggled(on: bool) -> void:
	SaveManager.set_setting("traction_control", on)
	SaveManager.set_setting("abs", on)
	_apply_settings()


func _on_layout_changed(_is_portrait: bool) -> void:
	if car != null:
		_apply_settings()
