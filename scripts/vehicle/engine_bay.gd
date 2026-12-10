class_name EngineBay
extends Node3D
## Detailed engine bay built from the installed parts. Each slot owns its meshes, so:
## - replacing a part changes what you see (stock vs. upgraded look per part),
## - wear shows as rust/grime (and a red overlay in inspection mode for parts that need replacing),
## - selecting a slot highlights it; internal parts (pistons, rods, crank, springs, oil pump) appear
##   in an x-ray cut-away of the block.
## Engine-space axes: +Z = timing/front end of the crank, +X = intake side, +Y = up.

const RUST := Color(0.3, 0.15, 0.07)
const INTERNAL := ["pistons", "rods", "crankshaft", "valve_springs", "oil_pump"]
const NOT_IN_BAY := {"fuel_pump": "in the fuel tank", "clutch": "between engine and gearbox", "flywheel": "inside the bellhousing",
	"differential": "at the rear axle", "exhaust": "under the car", "springs": "at each corner", "dampers": "at each corner",
	"sway_bars": "under the car", "tires": "on the wheels", "wheels": "on the car", "brake_pads": "in the calipers", "rotors": "behind the wheels"}

var build: VehicleBuild
var slots: Dictionary = {}           # slot -> Array[MeshInstance3D]
var _engine: Node3D
var _block_meshes: Array[MeshInstance3D] = []
var _highlight_mat: StandardMaterial3D
var _wear_mat: StandardMaterial3D
var _xray_mat: StandardMaterial3D
var _selected := ""
var _wear_on := false
var _len := 0.55
var _ncyl := 4


static func create(b: VehicleBuild, bay: Dictionary) -> EngineBay:
	var e := EngineBay.new()
	e.name = "EngineBay"
	e.build = b
	e._build(bay)
	return e


# --- Materials -----------------------------------------------------------------------------

func _cmat(base: Color, metal: float, rough: float, slot: String) -> StandardMaterial3D:
	var cond := build.condition(slot) if build.has_part(slot) else 1.0
	var m := StandardMaterial3D.new()
	var wear := 1.0 - cond
	m.albedo_color = base.lerp(RUST, wear * 0.6).darkened(wear * 0.25)
	m.metallic = metal * (1.0 - wear * 0.6)
	m.roughness = lerpf(rough, 0.95, wear * 0.8)
	return m


func _add(slot: String, mesh: Mesh, pos: Vector3, rot: Vector3, mat: Material, parent: Node3D = null) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.position = pos
	mi.rotation = rot
	mi.material_override = mat
	(parent if parent != null else _engine).add_child(mi)
	if slot != "":
		if not slots.has(slot):
			slots[slot] = []
		slots[slot].append(mi)
	return mi


func _box(size: Vector3) -> BoxMesh:
	return Art.box_mesh(size)


func _cyl(r: float, h: float, segs: int = 16) -> CylinderMesh:
	var c := CylinderMesh.new()
	c.top_radius = r
	c.bottom_radius = r
	c.height = h
	c.radial_segments = segs
	c.rings = 1
	return c


func _pid(slot: String) -> String:
	return build.part_id(slot)


func _q(slot: String) -> int:
	return int(build.part(slot).get("quality", 2))


# --- Build ---------------------------------------------------------------------------------

func _build(bay: Dictionary) -> void:
	_highlight_mat = StandardMaterial3D.new()
	_highlight_mat.albedo_color = Color(1.0, 0.6, 0.15, 0.35)
	_highlight_mat.emission_enabled = true
	_highlight_mat.emission = Color(1.0, 0.55, 0.1)
	_highlight_mat.emission_energy_multiplier = 1.5
	_highlight_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_highlight_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_wear_mat = _highlight_mat.duplicate() as StandardMaterial3D
	_wear_mat.albedo_color = Color(1.0, 0.1, 0.05, 0.3)
	_wear_mat.emission = Color(1.0, 0.1, 0.05)
	_xray_mat = StandardMaterial3D.new()
	_xray_mat.albedo_color = Color(0.4, 0.45, 0.5, 0.18)
	_xray_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_xray_mat.cull_mode = BaseMaterial3D.CULL_DISABLED

	var z_rear := float(bay.get("z_rear", 0.62))
	var z_front := float(bay.get("z_front", 2.0))
	var half_w := float(bay.get("half_w", 0.7))
	var floor_y := float(bay.get("floor_y", 0.28))
	var layout := String((build.def.get("body", {}) as Dictionary).get("engine", "inline"))
	_ncyl = int(build.stat("block", "cylinders", 4.0))
	_len = 0.13 * _ncyl + 0.03
	_engine = Node3D.new()
	_engine.name = "Engine"
	add_child(_engine)
	if layout == "transverse":
		_engine.position = Vector3(0.05, 0, (z_rear + z_front) * 0.5 - 0.05)
		_engine.rotation.y = PI / 2.0
	else:
		_engine.position = Vector3(0, 0, z_rear + 0.14 + _len * 0.5)
	_engine_core(floor_y)
	_intake_side(floor_y)
	_exhaust_side(floor_y)
	_front_end(z_front, half_w, floor_y)
	_firewall(z_rear, half_w)
	_ancillaries(z_rear, z_front, half_w, floor_y, layout)
	for slot: String in slots.keys():
		for mi: MeshInstance3D in slots[slot]:
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_apply_visibility()


func _engine_core(fy: float) -> void:
	var L := _len
	var iron := _cmat(Color(0.3, 0.31, 0.33), 0.5, 0.6, "block")
	var block := _add("block", _box(Vector3(0.34, 0.22, L)), Vector3(0, fy + 0.15, 0), Vector3.ZERO, iron)
	var pan := _add("block", _box(Vector3(0.28, 0.07, L * 0.85)), Vector3(0, fy + 0.02, 0), Vector3.ZERO, iron)
	_block_meshes = [block, pan]
	# Cylinder head: stock cast aluminium vs. ported/polished.
	var ported := _q("head") >= 4
	var head_col := Color(0.78, 0.79, 0.8) if ported else Color(0.55, 0.56, 0.55)
	_add("head", _box(Vector3(0.36, 0.09, L * 0.97)), Vector3(0, fy + 0.305, 0), Vector3.ZERO, _cmat(head_col, 0.8 if ported else 0.5, 0.25 if ported else 0.5, "head"))
	# Twin-cam valve covers: colour comes from the head/cam brand.
	var cover_col := Color(0.04, 0.04, 0.045)
	if ported:
		cover_col = Color(0.65, 0.05, 0.04)
	elif _q("camshaft") >= 3:
		cover_col = Color(0.08, 0.15, 0.45)
	for s in [-1.0, 1.0]:
		_add("camshaft", _box(Vector3(0.13, 0.05, L * 0.9)), Vector3(float(s) * 0.075, fy + 0.375, 0), Vector3.ZERO, _cmat(cover_col, 0.3, 0.45, "camshaft"))
	# Spark plug leads
	var lead := Art.mat("plug_lead", Color(0.75, 0.1, 0.06), 0.0, 0.6)
	for i in _ncyl:
		var z := -L * 0.42 + L * 0.84 * float(i) / maxf(_ncyl - 1, 1)
		_add("", _cyl(0.012, 0.1), Vector3(0, fy + 0.41, z), Vector3(0, 0, PI / 2.0), lead)
	# Timing belt and cam gears at the front (+Z).
	var belt_col := Color(0.06, 0.06, 0.06).lerp(Color(0.45, 0.43, 0.4), 1.0 - build.condition("timing"))
	var belt_m := StandardMaterial3D.new()
	belt_m.albedo_color = belt_col
	belt_m.roughness = 0.9
	_add("timing", _box(Vector3(0.26, 0.34, 0.025)), Vector3(0, fy + 0.22, L * 0.5 + 0.03), Vector3.ZERO, Art.mat("belt_cover", Color(0.05, 0.05, 0.05), 0.1, 0.5))
	_add("timing", _box(Vector3(0.03, 0.3, 0.03)), Vector3(0.11, fy + 0.22, L * 0.5 + 0.05), Vector3.ZERO, belt_m)
	var gear_col := Color(0.1, 0.25, 0.75) if _q("camshaft") >= 3 else Color(0.2, 0.2, 0.2)
	for s in [-1.0, 1.0]:
		_add("camshaft", _cyl(0.055, 0.02), Vector3(float(s) * 0.075, fy + 0.35, L * 0.5 + 0.055), Vector3(PI / 2.0, 0, 0), _cmat(gear_col, 0.7, 0.3, "camshaft"))
	_add("crankshaft", _cyl(0.075, 0.04), Vector3(0, fy + 0.06, L * 0.5 + 0.05), Vector3(PI / 2.0, 0, 0), _cmat(Color(0.45, 0.45, 0.47), 0.7, 0.4, "crankshaft"))
	_add("water_pump", _cyl(0.05, 0.04), Vector3(-0.09, fy + 0.15, L * 0.5 + 0.06), Vector3(PI / 2.0, 0, 0), _cmat(Color(0.6, 0.6, 0.62), 0.6, 0.4, "water_pump"))
	# Internals (x-ray only): pistons, rods, crank, springs, oil pump.
	var forged_p := _q("pistons") >= 4
	var forged_r := _q("rods") >= 4
	for i in _ncyl:
		var z := -L * 0.42 + L * 0.84 * float(i) / maxf(_ncyl - 1, 1)
		_add("pistons", _cyl(0.04, 0.05), Vector3(0, fy + 0.22, z), Vector3.ZERO, _cmat(Color(0.85, 0.86, 0.88) if forged_p else Color(0.6, 0.6, 0.58), 0.8, 0.3, "pistons"))
		_add("rods", _box(Vector3(0.02, 0.13, 0.025)), Vector3(0, fy + 0.13, z), Vector3.ZERO, _cmat(Color(0.75, 0.76, 0.8) if forged_r else Color(0.4, 0.4, 0.42), 0.8, 0.35, "rods"))
		for s in [-1.0, 1.0]:
			_add("valve_springs", _cyl(0.012, 0.04, 8), Vector3(float(s) * 0.075, fy + 0.33, z), Vector3.ZERO, _cmat(Color(0.15, 0.3, 0.8) if _q("valve_springs") >= 4 else Color(0.7, 0.7, 0.7), 0.7, 0.3, "valve_springs"))
	_add("crankshaft", _cyl(0.025, L * 0.95), Vector3(0, fy + 0.06, 0), Vector3(PI / 2.0, 0, 0), _cmat(Color(0.6, 0.6, 0.62), 0.9, 0.3, "crankshaft"))
	_add("oil_pump", _box(Vector3(0.12, 0.06, 0.06)), Vector3(0, fy + 0.03, L * 0.42), Vector3.ZERO, _cmat(Color(0.5, 0.5, 0.5), 0.6, 0.4, "oil_pump"))
	# Gearbox bellhousing behind the engine.
	_add("transmission", _box(Vector3(0.3, 0.24, 0.25)), Vector3(0, fy + 0.12, -L * 0.5 - 0.13), Vector3.ZERO, _cmat(Color(0.7, 0.71, 0.72), 0.6, 0.45, "transmission"))
	# Engine mounts
	for s in [-1.0, 1.0]:
		_add("engine_mounts", _box(Vector3(0.06, 0.06, 0.08)), Vector3(float(s) * 0.21, fy + 0.04, 0.0), Vector3.ZERO, _cmat(Color(0.05, 0.05, 0.05), 0.0, 0.9, "engine_mounts"))
	_add("", _cyl(0.035, 0.08), Vector3(-0.19, fy + 0.08, L * 0.2), Vector3(0, 0, PI / 2.0), Art.mat("oil_filter", Color(0.9, 0.4, 0.05), 0.2, 0.5))


func _intake_side(fy: float) -> void:
	var L := _len
	var race := _q("intake_manifold") >= 3
	var im := _cmat(Color(0.72, 0.73, 0.75) if race else Color(0.42, 0.43, 0.43), 0.7 if race else 0.4, 0.3 if race else 0.6, "intake_manifold")
	var runner_len := 0.12 if race else 0.2
	for i in _ncyl:
		var z := -L * 0.42 + L * 0.84 * float(i) / maxf(_ncyl - 1, 1)
		_add("intake_manifold", _box(Vector3(runner_len, 0.045, 0.045)), Vector3(0.18 + runner_len * 0.5, fy + 0.3, z), Vector3(0, 0, -0.15), im)
	_add("intake_manifold", _box(Vector3(0.12, 0.11, L * (0.8 if race else 0.95))), Vector3(0.24 + runner_len, fy + 0.3, 0), Vector3.ZERO, im)
	var tb_r := 0.045 if _q("throttle_body") >= 3 else 0.034
	_add("throttle_body", _cyl(tb_r, 0.07), Vector3(0.24 + runner_len, fy + 0.3, -L * 0.48 - 0.04), Vector3(PI / 2.0, 0, 0), _cmat(Color(0.8, 0.8, 0.82), 0.8, 0.3, "throttle_body"))
	# Injectors and fuel rail
	var inj_col := Color(0.15, 0.35, 0.9) if _q("injectors") >= 3 else Color(0.25, 0.15, 0.08)
	for i in _ncyl:
		var z := -L * 0.42 + L * 0.84 * float(i) / maxf(_ncyl - 1, 1)
		_add("injectors", _cyl(0.011, 0.06, 8), Vector3(0.19, fy + 0.35, z), Vector3(0, 0, 0.5), _cmat(inj_col, 0.3, 0.4, "injectors"))
	_add("injectors", _cyl(0.012, L * 0.9), Vector3(0.21, fy + 0.385, 0), Vector3(PI / 2.0, 0, 0), _cmat(Color(0.8, 0.8, 0.8), 0.9, 0.2, "injectors"))
	# Supercharger sits on the intake side.
	if build.has_part("forced_induction") and int(build.stat("forced_induction", "type", 1)) == 2:
		_add("forced_induction", _box(Vector3(0.2, 0.16, L * 0.6)), Vector3(0.36, fy + 0.2, 0), Vector3.ZERO, _cmat(Color(0.75, 0.76, 0.8), 0.8, 0.25, "forced_induction"))
		_add("forced_induction", _cyl(0.06, 0.03), Vector3(0.36, fy + 0.2, L * 0.33), Vector3(PI / 2.0, 0, 0), Art.mat("sc_pulley", Color(0.1, 0.1, 0.1), 0.4, 0.5))


func _exhaust_side(fy: float) -> void:
	var L := _len
	var pid := _pid("exhaust_manifold")
	var turbo_flange := build.stat("exhaust_manifold", "turbo_flange", 0.0) > 0.5
	var tubular := _q("exhaust_manifold") >= 3 and not (turbo_flange and _q("exhaust_manifold") < 4)
	if tubular:
		var tube := _cmat(Color(0.55, 0.45, 0.6), 0.9, 0.25, "exhaust_manifold")   # heat-blued steel
		for i in _ncyl:
			var z := -L * 0.42 + L * 0.84 * float(i) / maxf(_ncyl - 1, 1)
			_add("exhaust_manifold", _cyl(0.022, 0.2, 10), Vector3(-0.25, fy + 0.22, z), Vector3(0, 0, 0.9), tube)
		_add("exhaust_manifold", _cyl(0.035, L * 0.7, 12), Vector3(-0.3, fy + 0.12, -L * 0.1), Vector3(PI / 2.0, 0, 0), tube)
	else:
		var cast := _cmat(Color(0.28, 0.22, 0.2), 0.3, 0.8, "exhaust_manifold")
		_add("exhaust_manifold", _box(Vector3(0.09, 0.12, L * 0.9)), Vector3(-0.23, fy + 0.25, 0), Vector3.ZERO, cast)
		_add("exhaust_manifold", _box(Vector3(0.14, 0.03, L * 0.85)), Vector3(-0.21, fy + 0.33, 0), Vector3.ZERO, Art.mat("heat_shield", Color(0.6, 0.6, 0.58), 0.8, 0.4))
	# Turbo: compressor (aluminium) + turbine (cast iron) snail, size from the compressor rating.
	if build.has_part("forced_induction") and int(build.stat("forced_induction", "type", 1)) == 1:
		var size := clampf(build.stat("forced_induction", "compressor_hp", 250.0) / 2800.0, 0.07, 0.15)
		var twin := pid.begins_with("kg25") and _q("forced_induction") <= 2
		for k in (2 if twin else 1):
			var tz := -L * 0.15 + (L * 0.35 * k if twin else 0.0)
			_add("forced_induction", _cyl(size, size * 0.8, 20), Vector3(-0.36, fy + 0.2, tz - size * 0.5), Vector3(PI / 2.0, 0, 0), _cmat(Color(0.3, 0.25, 0.22), 0.5, 0.6, "forced_induction"))
			_add("forced_induction", _cyl(size * 1.05, size * 0.8, 20), Vector3(-0.36, fy + 0.2, tz + size * 0.5), Vector3(PI / 2.0, 0, 0), _cmat(Color(0.75, 0.76, 0.78), 0.8, 0.3, "forced_induction"))
		# Boost pipe to the intercooler/intake
		_add("forced_induction", _cyl(0.03, 0.5, 10), Vector3(-0.36, fy + 0.2, L * 0.35), Vector3(PI / 2.0, 0, 0), _cmat(Color(0.12, 0.12, 0.12), 0.1, 0.6, "forced_induction"))


func _front_end(z_front: float, half_w: float, fy: float) -> void:
	var alloy := _q("radiator") >= 4
	var rad := _cmat(Color(0.78, 0.8, 0.83) if alloy else Color(0.62, 0.42, 0.18), 0.7, 0.45, "radiator")
	_add("radiator", _box(Vector3(half_w * 1.5, 0.3, 0.05)), Vector3(0, fy + 0.2, z_front - 0.05), Vector3.ZERO, rad, self)
	_add("radiator", _cyl(0.13, 0.03), Vector3(0, fy + 0.2, z_front - 0.1), Vector3(PI / 2.0, 0, 0), Art.mat("fan", Color(0.08, 0.08, 0.08), 0.1, 0.6), self)
	_add("", _box(Vector3(0.12, 0.15, 0.1)), Vector3(half_w * 0.6, fy + 0.25, z_front - 0.18), Vector3.ZERO, Art.mat("reservoir", Color(0.85, 0.85, 0.8, 0.8), 0.0, 0.3), self)
	if build.has_part("intercooler"):
		var fmic := build.stat("intercooler", "efficiency", 0.55) > 0.7
		var ic := _cmat(Color(0.75, 0.76, 0.78), 0.8, 0.35, "intercooler")
		if fmic:
			_add("intercooler", _box(Vector3(half_w * 1.6, 0.18, 0.06)), Vector3(0, fy + 0.02, z_front + 0.12), Vector3.ZERO, ic, self)
		else:
			_add("intercooler", _box(Vector3(0.3, 0.2, 0.06)), Vector3(-half_w * 0.75, fy + 0.04, z_front + 0.06), Vector3.ZERO, ic, self)


func _firewall(z_rear: float, half_w: float) -> void:
	var tunable := build.stat("ecu", "tunable", 0.0) > 0.5
	var ecu_col := Color(0.7, 0.08, 0.05) if tunable else Color(0.65, 0.66, 0.68)
	_add("ecu", _box(Vector3(0.2, 0.14, 0.05)), Vector3(-half_w * 0.6, 0.55, z_rear + 0.06), Vector3.ZERO, _cmat(ecu_col, 0.6, 0.35, "ecu"), self)
	if tunable:
		_add("ecu", _box(Vector3(0.02, 0.02, 0.01)), Vector3(-half_w * 0.6 + 0.07, 0.6, z_rear + 0.09), Vector3.ZERO, Art.emissive("ecu_led", Color(0.2, 1.0, 0.3), 3.0), self)
	_add("", _cyl(0.11, 0.08), Vector3(half_w * 0.55, 0.52, z_rear + 0.08), Vector3(PI / 2.0, 0, 0), Art.mat("booster", Color(0.1, 0.1, 0.1), 0.5, 0.4), self)


func _ancillaries(z_rear: float, z_front: float, half_w: float, fy: float, layout: String) -> void:
	# Battery, strut towers, air box.
	_add("", _box(Vector3(0.24, 0.18, 0.16)), Vector3(half_w * 0.62, fy + 0.13, z_front - 0.35), Vector3.ZERO, Art.mat("battery", Color(0.06, 0.06, 0.07), 0.0, 0.5), self)
	_add("", _box(Vector3(0.03, 0.01, 0.03)), Vector3(half_w * 0.62 + 0.07, fy + 0.225, z_front - 0.33), Vector3.ZERO, Art.mat("terminal", Color(0.8, 0.1, 0.05), 0.3, 0.4), self)
	var wheel_z := float(build.def.get("wheelbase", 2.4)) * 0.5
	for s in [-1.0, 1.0]:
		_add("", _cyl(0.08, 0.2), Vector3(float(s) * (half_w - 0.08), fy + 0.2, wheel_z), Vector3.ZERO, Art.mat("strut_tower", Color(0.16, 0.16, 0.17), 0.3, 0.6), self)
	_add("", _box(Vector3(0.25, 0.14, 0.2)), Vector3(half_w * 0.55, fy + 0.18, z_front - 0.62 if layout != "transverse" else z_rear + 0.25), Vector3.ZERO, Art.mat("airbox", Color(0.1, 0.1, 0.1), 0.0, 0.7), self)


# --- Highlighting --------------------------------------------------------------------------

## Highlight a slot ("" clears). Internal parts switch the block to x-ray.
func highlight(slot: String) -> void:
	_selected = slot
	_apply_visibility()


## Red overlay on every part at or below 40% condition.
func show_wear(on: bool) -> void:
	_wear_on = on
	_apply_visibility()


func _apply_visibility() -> void:
	var xray := INTERNAL.has(_selected)
	for slot: String in slots.keys():
		var internal := INTERNAL.has(slot)
		var cond := build.condition(slot) if build.has_part(slot) else 1.0
		for mi: MeshInstance3D in slots[slot]:
			if slot == "block":
				mi.material_overlay = null
				mi.transparency = 0.0
			mi.visible = (not internal) or xray
			if slot == _selected:
				mi.material_overlay = _highlight_mat
			elif _wear_on and cond <= 0.4:
				mi.material_overlay = _wear_mat
			else:
				mi.material_overlay = null
	for mi in _block_meshes:
		mi.material_overlay = _xray_mat if xray else (_highlight_mat if _selected == "block" else null)
		mi.transparency = 0.85 if xray else 0.0
	for slot in ["head", "camshaft", "intake_manifold"]:
		if slots.has(slot):
			for mi: MeshInstance3D in slots[slot]:
				mi.transparency = 0.8 if xray else 0.0


## World position to point the camera at for a slot.
func focus_point(slot: String) -> Vector3:
	if slots.has(slot) and not (slots[slot] as Array).is_empty():
		var c := Vector3.ZERO
		for mi: MeshInstance3D in slots[slot]:
			c += mi.global_position
		return c / float((slots[slot] as Array).size())
	return _engine.global_position + Vector3.UP * 0.3


static func location_hint(slot: String) -> String:
	return String(NOT_IN_BAY.get(slot, ""))
