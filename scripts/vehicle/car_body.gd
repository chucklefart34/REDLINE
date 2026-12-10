class_name CarBody
extends Node3D
## Procedural car body lofted from cross-sections, driven by the vehicle's "body" profile in
## vehicles.json (styles: notch / sedan / fastback / hatch). Front is +Z.
## The hood is a separate hinged panel over an open engine bay (see EngineBay), so the garage can
## open it and show the parts. Wheel arches are cut around the stock wheel position, so lowering
## visibly tucks the tyres.

const WHEEL_Y := 0.29          # wheel centre above chassis origin at stock ride height
const STEP := 0.04

var p: Dictionary = {}
var paint := Color(0.86, 0.85, 0.8)
var wheelbase_half := 1.2
var arch_r := 0.35
var tail_mat: StandardMaterial3D
var head_mat: StandardMaterial3D
var paint_mat: StandardMaterial3D
var hood_pivot: Node3D
var bay_info := {}              # bay dimensions for EngineBay
var _popups: Array[Node3D] = []
var _trim: StandardMaterial3D
var _chrome: StandardMaterial3D
## Damage: meshes that can be dented (original arrays kept so damage is re-applied from clean),
## the bumpers on hinge pivots so they can sag and fall, and the lamp lenses so they can break.
var _dentables: Array = []
var bumper_f: Node3D
var bumper_r: Node3D
var _box_parent: Node3D = null
var _lamps := {"head_l": [], "head_r": [], "tail_l": [], "tail_r": []}
var broken := {"head_l": false, "head_r": false, "tail_l": false, "tail_r": false}
var bumper_state := {"front": 0, "rear": 0}     # 0 fitted, 1 hanging, 2 gone
var _broken_mat: StandardMaterial3D
var mirrors := {"left": null, "right": null}
var hood_popped := false
var _glass_mi: MeshInstance3D
var _scrapes: MeshInstance3D
var _cracks: MeshInstance3D
var cracked := false
var wipers: Array[Node3D] = []
var wipers_on := false
var _wiper_axis := Vector3.UP
var _wiper_t := 0.0


static func create(def: Dictionary, color: Color, stock_tire_r: float = 0.29) -> CarBody:
	var b := CarBody.new()
	b.name = "Body"
	b.paint = color
	b.p = def.get("body", {})
	b.wheelbase_half = float(def.get("wheelbase", 2.4)) * 0.5
	b.arch_r = stock_tire_r + 0.06
	b._build()
	return b


func P(key: String, default_value: Variant) -> Variant:
	return p.get(key, default_value)


func set_brake(on: bool) -> void:
	tail_mat.emission_energy_multiplier = 5.0 if on else 1.5


## Called by the car each frame: a popped hood buffets in the wind.
func hood_flutter(speed_ms: float, t: float) -> void:
	if not hood_popped or hood_pivot == null or hood_pivot.rotation.x > 0.5:
		return
	var amp := clampf(speed_ms / 40.0, 0.0, 1.0) * 0.035
	hood_pivot.rotation.x = 0.06 + amp * (0.5 + 0.5 * sin(t * 23.0) * sin(t * 7.0))


## Wipers sweep about 100 degrees and back, roughly once a second.
func _process(delta: float) -> void:
	if wipers.is_empty() or (not wipers_on and _wiper_t == 0.0):
		return
	_wiper_t += delta * 1.1
	var ph := fmod(_wiper_t, 1.0)
	var a := sin(ph * PI) * 1.75
	if not wipers_on and ph < 0.05:
		_wiper_t = 0.0
		a = 0.0
	for p in wipers:
		p.basis = Basis(_wiper_axis, 0.12 + a)


func set_headlights(on: bool) -> void:
	head_mat.emission_energy_multiplier = 5.0 if on else 0.3
	for pod in _popups:
		pod.rotation.x = -1.1 if on else 0.0


func open_hood(open: bool, animate: bool = true) -> void:
	var target := 1.15 if open else (0.06 if hood_popped else 0.0)
	if animate and is_inside_tree():
		var tw := create_tween()
		tw.tween_property(hood_pivot, "rotation:x", target, 0.6).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	else:
		hood_pivot.rotation.x = target


# --- Shape --------------------------------------------------------------------------------

func _L() -> float:
	return float(P("L", 2.22))


func _hw(z: float) -> float:
	var L := _L()
	var w := float(P("W", 0.845))
	w -= 0.075 * smoothstep(L - 0.38, L, z) + 0.055 * smoothstep(L - 0.32, L, -z)
	# Fender bulges over the wheels.
	w += 0.012 * exp(-pow((z - wheelbase_half) / 0.45, 2.0)) + 0.014 * exp(-pow((z + wheelbase_half) / 0.45, 2.0))
	return w


func _belt(z: float) -> float:
	var cowl := float(P("cowl", 0.62))
	var gr := float(P("glass_r", -1.3))
	var t := clampf((cowl - z) / maxf(cowl - gr, 0.1), 0.0, 1.0)
	return lerpf(float(P("belt_f", 0.79)), float(P("belt_r", 0.84)), smoothstep(0.0, 1.0, t))


func _top(z: float) -> float:
	var L := _L()
	var cowl := float(P("cowl", 0.62))
	var gr := float(P("glass_r", -1.3))
	if z >= cowl:
		var t := (z - cowl) / maxf(L - cowl, 0.1)
		return lerpf(_belt(cowl), float(P("nose_h", 0.64)), t * t * 0.55 + t * 0.45) - 0.045 * smoothstep(L - 0.1, L, z)
	if z >= gr:
		return _belt(z)
	var deck := float(P("deck_h", 0.885))
	var tail := float(P("tail_h", 0.81))
	var rise := smoothstep(0.0, 0.05, gr - z)
	return lerpf(_belt(z), deck, rise) - (deck - tail) * smoothstep(L - 0.2, L, -z)


func _crown(z: float) -> float:
	if z > float(P("cowl", 0.62)):
		return 0.03
	if z < float(P("glass_r", -1.3)):
		return 0.02
	return 0.0


func _sill(z: float) -> float:
	return 0.2 + 0.07 * smoothstep(_L() - 0.27, _L(), absf(z))


func _arch(z: float) -> float:
	var best := -1.0
	for zw in [wheelbase_half, -wheelbase_half]:
		var dz: float = z - float(zw)
		if absf(dz) < arch_r:
			best = maxf(best, WHEEL_Y + sqrt(arch_r * arch_r - dz * dz))
	return best


## 15-point cross-section: tuck-under, lower side, character line, shoulder, top.
func _body_ring(z: float) -> Array[Vector3]:
	var hw := _hw(z)
	var top := _top(z)
	var belt := minf(_belt(z), top - 0.015)
	var sill := _sill(z)
	var arch := _arch(z)
	var y0 := maxf(sill, arch)
	var y1 := maxf(sill + 0.1, arch + 0.012)
	var y2 := maxf(lerpf(sill, belt, 0.45), y1 + 0.01)
	var y3 := maxf(belt - 0.12, y2 + 0.01)
	var y4 := maxf(belt - 0.02, y3 + 0.005)
	var cr := _crown(z)
	var half: Array[Vector2] = [Vector2(hw * 0.92, y0), Vector2(hw * 0.99, y1), Vector2(hw, y2), Vector2(hw * 0.995, y3),
		Vector2(hw * 0.975, y4), Vector2(hw * 0.9, top), Vector2(hw * 0.55, top + cr * 0.8), Vector2(0.0, top + cr)]
	var ring: Array[Vector3] = []
	for v in half:
		ring.append(Vector3(-v.x, v.y, z))
	for k in range(half.size() - 2, -1, -1):
		ring.append(Vector3(half[k].x, half[k].y, z))
	return ring


func _roof(z: float) -> float:
	var cowl := float(P("cowl", 0.62))
	var rf := float(P("roof_f", 0.0))
	var rr := float(P("roof_r", -0.72))
	var gr := float(P("glass_r", -1.3))
	var rh := float(P("roof_h", 1.275))
	if z > rf:
		var t := clampf((z - rf) / maxf(cowl - rf, 0.1), 0.0, 1.0)
		return lerpf(rh, _belt(cowl), pow(t, 1.15))
	if z > rr:
		var mid := (rf + rr) * 0.5
		var half := maxf((rf - rr) * 0.5, 0.1)
		return rh + 0.012 * (1.0 - pow((z - mid) / half, 2.0))
	var base := float(P("tail_h", 0.95)) if String(P("style", "notch")) == "hatch" else float(P("deck_h", 0.885))
	var t2 := clampf((rr - z) / maxf(rr - gr, 0.1), 0.0, 1.0)
	return lerpf(rh, base, pow(t2, 0.9))


func _glass_ring(z: float) -> Array[Vector3]:
	var b := _belt(z)
	var r := maxf(_roof(z), b + 0.005)
	var hb := _hw(z) * 0.93
	var ht := lerpf(hb, float(P("W", 0.845)) * 0.75, clampf((r - b) / 0.45, 0.0, 1.0))
	var rail := minf(0.045, (r - b) * 0.25)
	return [Vector3(-hb, b, z), Vector3(-ht - 0.01, r - rail, z), Vector3(-ht + 0.03, r, z), Vector3(0, r + 0.015, z),
		Vector3(ht - 0.03, r, z), Vector3(ht + 0.01, r - rail, z), Vector3(hb, b, z)]


# --- Build --------------------------------------------------------------------------------

func _build() -> void:
	var L := _L()
	var cowl := float(P("cowl", 0.62))
	var style := String(P("style", "notch"))
	paint_mat = StandardMaterial3D.new()
	paint_mat.albedo_color = paint
	paint_mat.metallic = 0.4
	paint_mat.roughness = 0.28
	paint_mat.clearcoat_enabled = true
	paint_mat.clearcoat = 1.0
	paint_mat.clearcoat_roughness = 0.1
	var glass := StandardMaterial3D.new()
	glass.albedo_color = Color(0.06, 0.07, 0.08)
	glass.metallic = 0.55
	glass.roughness = 0.04
	_trim = Art.mat("car_trim", Color(0.03, 0.03, 0.035), 0.0, 0.55)
	_chrome = Art.mat("car_chrome", Color(0.8, 0.8, 0.82), 1.0, 0.12)
	var bay_mat := Art.mat("bay", Color(0.09, 0.09, 0.1), 0.2, 0.7)

	# Body loft; the hood's top surface is cut out into its own panel.
	var stations: Array[float] = []
	var z := -L
	while z < L:
		stations.append(z)
		z += STEP
	stations.append(L)
	var grid: Array = []
	for zz in stations:
		grid.append(_body_ring(zz))
	var body_kit := MeshKit.new()
	var hood_kit := MeshKit.new()
	var hood_in := MeshKit.new()
	var normals := _grid_normals(grid, 0.55)
	var hinge := Vector3(0, _top(cowl), cowl)
	var cols: int = (grid[0] as Array).size()
	for i in grid.size() - 1:
		var zm := (stations[i] + stations[i + 1]) * 0.5
		for j in cols - 1:
			var a: Vector3 = grid[i][j]
			var b: Vector3 = grid[i + 1][j]
			var c: Vector3 = grid[i + 1][j + 1]
			var d: Vector3 = grid[i][j + 1]
			var na: Vector3 = normals[i][j]
			var nb: Vector3 = normals[i + 1][j]
			var nc: Vector3 = normals[i + 1][j + 1]
			var nd: Vector3 = normals[i][j + 1]
			if zm > cowl + 0.01 and j >= 5 and j <= 8:
				var lift := Vector3(0, 0.004, 0)
				hood_kit.quad(a - hinge + lift, b - hinge + lift, c - hinge + lift, d - hinge + lift, na, nb, nc, nd)
				var dn := Vector3(0, -0.012, 0)
				hood_in.quad(a - hinge + dn, b - hinge + dn, c - hinge + dn, d - hinge + dn, -na, -nb, -nc, -nd)
			else:
				body_kit.quad(a, b, c, d, na, nb, nc, nd)
	# Vector3.FORWARD is -Z (the tail); Vector3.BACK is +Z (the nose).
	_cap(body_kit, grid[0], Vector3.FORWARD)
	_cap(body_kit, grid[grid.size() - 1], Vector3.BACK)
	var shell := body_kit.instance(paint_mat, true)
	shell.name = "Shell"
	add_child(shell)
	_register_dentable(shell, Vector3.ZERO)
	hood_pivot = Node3D.new()
	hood_pivot.name = "HoodPivot"
	hood_pivot.position = hinge
	add_child(hood_pivot)
	var hood_top := hood_kit.instance(paint_mat, true)
	hood_pivot.add_child(hood_top)
	_register_dentable(hood_top, hinge)
	var hood_under := hood_in.instance(bay_mat, false)
	hood_pivot.add_child(hood_under)
	_register_dentable(hood_under, hinge)

	# Engine bay tub (only visible with the hood open).
	var bay_front := L - 0.2
	var bay_w := _hw((cowl + bay_front) * 0.5) * 0.86
	bay_info = {"z_rear": cowl, "z_front": bay_front, "half_w": bay_w, "floor_y": 0.28, "top_y": _top(cowl)}
	var bay_len := bay_front - cowl
	var bay_z := (bay_front + cowl) * 0.5
	_box(Vector3(bay_w * 2.0, 0.04, bay_len), Vector3(0, 0.27, bay_z), bay_mat)
	_box(Vector3(bay_w * 2.0, _top(cowl) - 0.27, 0.04), Vector3(0, (_top(cowl) + 0.27) * 0.5, cowl + 0.02), bay_mat)
	# Inner fender lips only: below them is the wheel well (the strut and hub live there, see
	# CornerAssembly), so the wall must not hide the running gear when a wheel is off.
	for s in [-1.0, 1.0]:
		var sx: float = s
		_box(Vector3(0.03, 0.16, bay_len), Vector3(sx * bay_w, _top(cowl) - 0.1, bay_z), bay_mat)
	_box(Vector3(bay_w * 2.0, 0.12, 0.05), Vector3(0, _top(bay_front) - 0.08, bay_front + 0.02), bay_mat)

	_greenhouse(glass, style)
	_details(style)


func _grid_normals(grid: Array, centre_y: float) -> Array:
	var rows := grid.size()
	var cols: int = (grid[0] as Array).size()
	var normals: Array = []
	for i in rows:
		var nr: Array[Vector3] = []
		for j in cols:
			var pt: Vector3 = grid[i][j]
			var pz_a: Vector3 = grid[maxi(i - 1, 0)][j]
			var pz_b: Vector3 = grid[mini(i + 1, rows - 1)][j]
			var pr_a: Vector3 = grid[i][maxi(j - 1, 0)]
			var pr_b: Vector3 = grid[i][mini(j + 1, cols - 1)]
			var n := (pz_b - pz_a).cross(pr_b - pr_a).normalized()
			if n.dot(pt - Vector3(0, centre_y, pt.z)) < 0.0:
				n = -n
			nr.append(n)
		normals.append(nr)
	return normals


func _greenhouse(glass: Material, style: String) -> void:
	var gr := float(P("glass_r", -1.3))
	var cowl := float(P("cowl", 0.62))
	var rf := float(P("roof_f", 0.0))
	var rr := float(P("roof_r", -0.72))
	var gst: Array[float] = []
	var z := gr
	while z < cowl:
		gst.append(z)
		z += STEP
	gst.append(cowl)
	var ggrid: Array = []
	for zz in gst:
		ggrid.append(_glass_ring(zz))
	# Where the side window ends and the painted rear quarter (C-pillar / sail panel) begins.
	var quarter_z := rr - 0.12
	if style == "fastback":
		quarter_z = rr - 0.45
	elif style == "hatch":
		quarter_z = gr + 0.28
	var glass_kit := MeshKit.new()
	var paint_kit := MeshKit.new()
	for i in ggrid.size() - 1:
		var zm := (gst[i] + gst[i + 1]) * 0.5
		var segs: int = (ggrid[i] as Array).size() - 1
		for j in segs:
			var a: Vector3 = ggrid[i][j]
			var b: Vector3 = ggrid[i + 1][j]
			var c: Vector3 = ggrid[i + 1][j + 1]
			var d: Vector3 = ggrid[i][j + 1]
			var n := (b - a).cross(d - a).normalized()
			if n.dot((a + c) * 0.5 - Vector3(0, 0.75, zm)) < 0.0:
				n = -n
			var roof := (j == 2 or j == 3) and zm < rf - 0.03 and zm > rr + 0.02
			var rail := j == 1 or j == 4
			var sail := (j == 0 or j == 5) and zm < quarter_z
			(paint_kit if roof or rail or sail else glass_kit).quad(a, b, c, d, n, n, n, n)
	_cap(paint_kit, ggrid[0], Vector3.FORWARD)
	_glass_mi = glass_kit.instance(glass, true)
	_glass_mi.name = "Glass"
	add_child(_glass_mi)
	add_child(paint_kit.instance(paint_mat, true))
	var bz := lerpf(rf, rr, 0.35) if style != "sedan" else lerpf(rf, rr, 0.5)
	for s in [-1.0, 1.0]:
		var sx: float = s
		var by := _belt(bz)
		var top := _roof(bz)
		var pl := _box(Vector3(0.03, top - by, 0.1), Vector3(sx * (_hw(bz) * 0.93 - (top - by) * 0.18), (top + by) * 0.5, bz), _trim if style == "sedan" else paint_mat)
		pl.rotation.z = sx * 0.2
		var mid := (cowl + quarter_z) * 0.5
		_box(Vector3(0.015, 0.025, cowl - quarter_z), Vector3(sx * (_hw(mid) * 0.935), _belt(mid) + 0.005, mid), _trim)


func _details(style: String) -> void:
	var L := _L()
	var W := float(P("W", 0.845))
	var cowl := float(P("cowl", 0.62))
	var gr := float(P("glass_r", -1.3))
	var rr := float(P("roof_r", -0.72))
	var nose := float(P("nose_h", 0.64))
	var tail := float(P("tail_h", 0.81))
	var lights := String(P("headlights", "slim"))
	var dark_paint := paint_mat.duplicate() as StandardMaterial3D
	dark_paint.albedo_color = paint.darkened(0.15)
	var plate := Art.mat("plate", Color(0.86, 0.86, 0.82), 0.0, 0.5)
	head_mat = StandardMaterial3D.new()
	head_mat.albedo_color = Color(0.92, 0.92, 0.88)
	head_mat.emission_enabled = true
	head_mat.emission = Color(1.0, 0.95, 0.82)
	head_mat.emission_energy_multiplier = 0.3
	tail_mat = StandardMaterial3D.new()
	tail_mat.albedo_color = Color(0.45, 0.02, 0.02)
	tail_mat.emission_enabled = true
	tail_mat.emission = Color(1.0, 0.08, 0.05)
	tail_mat.emission_energy_multiplier = 1.5
	var amber := Art.emissive("car_amber", Color(1.0, 0.5, 0.1), 0.8)
	var front_w := _hw(L - 0.05) * 2.0
	var rear_w := _hw(-L + 0.05) * 2.0

	# Front: bumper (on a hinge at its left end so it can hang), intake, plate, grille, lights
	bumper_f = Node3D.new()
	bumper_f.name = "BumperFront"
	bumper_f.position = Vector3(front_w * 0.5 + 0.02, 0.42, L + 0.02)
	add_child(bumper_f)
	_box_parent = bumper_f
	_box(Vector3(front_w + 0.04, 0.2, 0.14), Vector3(0, 0.33, L + 0.02), dark_paint)
	_box(Vector3(front_w + 0.05, 0.05, 0.15), Vector3(0, 0.4, L + 0.025), _trim)
	_box(Vector3(front_w * 0.55, 0.07, 0.05), Vector3(0, 0.29, L + 0.08), _trim)
	_box(Vector3(0.36, 0.11, 0.02), Vector3(0, 0.33, L + 0.1), plate)
	_box_parent = null
	var grille_h := clampf(nose - 0.5, 0.06, 0.14)
	var gw := front_w * (0.3 if lights == "quad" else 0.38)
	_box(Vector3(gw, grille_h, 0.03), Vector3(0, nose - 0.06 - grille_h * 0.5, L - 0.005), _trim)
	if lights == "quad":
		for k in 3:
			_box(Vector3(gw, 0.008, 0.035), Vector3(0, nose - 0.08 - k * grille_h * 0.33, L - 0.003), _chrome)
	for s in [-1.0, 1.0]:
		var sx: float = s
		if lights == "popup":
			var pod := Node3D.new()
			pod.position = Vector3(sx * W * 0.58, _top(L - 0.42) + 0.005, L - 0.42)
			add_child(pod)
			var lid := MeshInstance3D.new()
			lid.mesh = Art.box_mesh(Vector3(0.4, 0.03, 0.26))
			lid.material_override = paint_mat
			lid.position = Vector3(0, 0.0, 0.13)
			pod.add_child(lid)
			var lens := MeshInstance3D.new()
			lens.mesh = Art.box_mesh(Vector3(0.36, 0.1, 0.02))
			lens.material_override = head_mat
			lens.position = Vector3(0, -0.05, 0.25)
			pod.add_child(lens)
			_lamps["head_l" if sx > 0.0 else "head_r"].append(lens)
			_popups.append(pod)
			_box(Vector3(0.44, 0.045, 0.04), Vector3(sx * W * 0.58, nose - 0.08, L + 0.005), amber)
		elif lights == "quad":
			for k in 2:
				var lx := sx * (W * 0.45 + k * W * 0.2)
				_box(Vector3(0.17, 0.12, 0.04), Vector3(lx, nose - 0.09, L - 0.01), _trim)
				_lamps["head_l" if sx > 0.0 else "head_r"].append(_box(Vector3(0.14, 0.09, 0.02), Vector3(lx, nose - 0.09, L + 0.012), head_mat))
			_box_parent = bumper_f
			_box(Vector3(0.12, 0.05, 0.02), Vector3(sx * W * 0.8, 0.42, L + 0.09), amber)
			_box_parent = null
		else:
			_box(Vector3(0.46, 0.1, 0.05), Vector3(sx * W * 0.58, nose - 0.08, L - 0.01), _trim)
			_lamps["head_l" if sx > 0.0 else "head_r"].append(_box(Vector3(0.42, 0.065, 0.02), Vector3(sx * W * 0.58, nose - 0.08, L + 0.018), head_mat))
			_box_parent = bumper_f
			_box(Vector3(0.14, 0.05, 0.02), Vector3(sx * W * 0.82, 0.42, L + 0.09), amber)
			_box_parent = null
		if style == "fastback" or style == "sedan":
			_box_parent = bumper_f
			_box(Vector3(0.13, 0.06, 0.02), Vector3(sx * W * 0.55, 0.3, L + 0.095), Art.emissive("fog", Color(1.0, 0.95, 0.8), 1.2))
			_box_parent = null

	# Rear: bumper (hinged at its right end), lights, plate, exhaust
	bumper_r = Node3D.new()
	bumper_r.name = "BumperRear"
	bumper_r.position = Vector3(-(rear_w * 0.5 + 0.02), 0.46, -L - 0.02)
	add_child(bumper_r)
	_box_parent = bumper_r
	_box(Vector3(rear_w + 0.04, 0.22, 0.14), Vector3(0, 0.36, -L - 0.02), dark_paint)
	_box(Vector3(rear_w + 0.05, 0.05, 0.15), Vector3(0, 0.44, -L - 0.025), _trim)
	_box_parent = null
	var tl_y := tail - 0.1
	if String(P("taillights", "bar")) == "split":
		for s in [-1.0, 1.0]:
			_lamps["tail_l" if float(s) > 0.0 else "tail_r"].append(_box(Vector3(0.22, 0.24, 0.04), Vector3(float(s) * rear_w * 0.42, tl_y - 0.05, -L - 0.005), tail_mat))
		_box(Vector3(0.36, 0.13, 0.02), Vector3(0, tl_y - 0.12, -L - 0.005), plate)
	else:
		for s in [-1.0, 1.0]:
			_lamps["tail_l" if float(s) > 0.0 else "tail_r"].append(_box(Vector3(rear_w * 0.36, 0.14, 0.04), Vector3(float(s) * rear_w * 0.29, tl_y, -L - 0.005), tail_mat))
		_box(Vector3(rear_w * 0.22, 0.11, 0.03), Vector3(0, tl_y, -L - 0.004), Art.mat("tail_garnish", Color(0.22, 0.03, 0.03), 0.3, 0.25))
		_box(Vector3(0.36, 0.15, 0.02), Vector3(0, tl_y - 0.2, -L - 0.005), plate)
	for k in (1 if style == "hatch" else 2):
		var tip := MeshInstance3D.new()
		var cyl := CylinderMesh.new()
		cyl.top_radius = 0.042
		cyl.bottom_radius = 0.042
		cyl.height = 0.18
		cyl.radial_segments = 12
		tip.mesh = cyl
		tip.material_override = _chrome
		tip.rotation = Vector3(PI / 2.0, 0, 0)
		tip.position = Vector3(-0.42 + k * 0.11, 0.24, -L - 0.06)
		add_child(tip)

	# Sides: rubbing strips, skirts, door shut lines, handles, mirrors, fuel cap, antenna
	var door_f := cowl - 0.08
	var door_r := rr + 0.05 if style != "sedan" else lerpf(float(P("roof_f", 0.0)), rr, 0.5)
	var shut_lines: Array = [door_f, door_r, rr - 0.2] if style == "sedan" else [door_f, door_r]
	var strip_len := (wheelbase_half - arch_r) * 2.0 - 0.06
	for s in [-1.0, 1.0]:
		var sx: float = s
		_box(Vector3(0.02, 0.04, strip_len), Vector3(sx * (_hw(0.0) + 0.006), 0.45, 0.0), _trim)
		_box(Vector3(0.03, 0.06, strip_len + 0.02), Vector3(sx * (_hw(0.0) - 0.02), 0.22, 0.0), _trim)
		for dz in shut_lines:
			var zz: float = dz
			var y0 := _sill(zz) + 0.05
			var y1 := _belt(zz) - 0.03
			_box(Vector3(0.006, y1 - y0, 0.008), Vector3(sx * (_hw(zz) + 0.002), (y0 + y1) * 0.5, zz), _trim)
		_box(Vector3(0.012, 0.025, 0.11), Vector3(sx * (_hw(door_r + 0.15) + 0.006), _belt(door_r) - 0.07, door_r + 0.15), _trim)
		var mz := cowl - 0.12
		var mirror := _box(Vector3(0.1, 0.075, 0.13), Vector3(sx * (_hw(mz) + 0.07), _belt(mz) + 0.09, mz), paint_mat)
		mirror.rotation.y = sx * 0.12
		mirrors["left" if sx > 0.0 else "right"] = mirror
		_box(Vector3(0.06, 0.02, 0.03), Vector3(sx * (_hw(mz) + 0.025), _belt(mz) + 0.05, mz), _trim)
	var fz := -wheelbase_half + 0.45
	var cap := MeshInstance3D.new()
	var cm := CylinderMesh.new()
	cm.top_radius = 0.06
	cm.bottom_radius = 0.06
	cm.height = 0.008
	cap.mesh = cm
	cap.material_override = _trim
	cap.rotation = Vector3(0, 0, PI / 2.0)
	cap.position = Vector3(-(_hw(fz) + 0.001), _belt(fz) - 0.12, fz)
	add_child(cap)
	var ant := _box(Vector3(0.008, 0.7, 0.008), Vector3(_hw(gr - 0.2) * 0.8, _top(gr - 0.2) + 0.35, gr - 0.2), _chrome)
	ant.rotation.x = -0.25
	if style != "hatch":
		_box(Vector3(_hw(gr - 0.06) * 1.7, 0.004, 0.008), Vector3(0, _top(gr - 0.06) + 0.003, gr - 0.06), _trim)
	# Wipers pivot at their outer... er, left base and sweep across the screen in its own plane.
	var roof_f := float(P("roof_f", 0.0))
	var up_screen := Vector3(0, _top(roof_f) - _belt(cowl), roof_f - cowl).normalized()
	_wiper_axis = Vector3(1, 0, 0).cross(up_screen).normalized()
	if _wiper_axis.y < 0.0:
		_wiper_axis = -_wiper_axis
	for s in [-1.0, 1.0]:
		var piv := Node3D.new()
		piv.position = Vector3(float(s) * 0.25 - 0.1 - 0.22, _belt(cowl) + 0.02, cowl - 0.05)
		add_child(piv)
		var wiper := MeshInstance3D.new()
		wiper.mesh = Art.box_mesh(Vector3(0.45, 0.012, 0.02))
		wiper.material_override = _trim
		wiper.position = Vector3(0.22, 0, 0)
		piv.add_child(wiper)
		piv.basis = Basis(_wiper_axis, 0.12)
		wipers.append(piv)
	var seat := Art.mat("seat", Color(0.12, 0.11, 0.1), 0.0, 0.9)
	var seat_z := lerpf(float(P("roof_f", 0.0)), rr, 0.45)
	for s in [-0.36, 0.36]:
		_box(Vector3(0.48, 0.5, 0.12), Vector3(float(s), _belt(seat_z) + 0.18, seat_z), seat)
	_box(Vector3(W * 1.25, 0.14, 0.35), Vector3(0, _belt(cowl) + 0.06, cowl - 0.38), seat)
	var under := Art.mat("underbody", Color(0.015, 0.015, 0.015), 0.0, 1.0)
	var rear_end := -L * 0.9
	_box(Vector3(W * 1.75, 0.4, cowl - rear_end), Vector3(0, 0.35, (cowl + rear_end) * 0.5), under)
	_box(Vector3(W * 1.1, 0.12, L - cowl), Vector3(0, 0.2, (L + cowl) * 0.5), under)


func _cap(kit: MeshKit, ring: Array, n: Vector3) -> void:
	var c := Vector3.ZERO
	for v: Vector3 in ring:
		c += v
	c /= float(ring.size())
	for j in ring.size():
		var a: Vector3 = ring[j]
		var b: Vector3 = ring[(j + 1) % ring.size()]
		kit.tri(c, a, b, n, n, n)


func _box(size: Vector3, pos: Vector3, m: Material) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = Art.box_mesh(size)
	mi.material_override = m
	if _box_parent != null:
		mi.position = pos - _box_parent.position
		_box_parent.add_child(mi)
	else:
		mi.position = pos
		add_child(mi)
	return mi


# --- Damage ---------------------------------------------------------------------------------

func _register_dentable(mi: MeshInstance3D, offset: Vector3) -> void:
	var arr := mi.mesh.surface_get_arrays(0)
	_dentables.append({"mi": mi, "off": offset, "v": arr[Mesh.ARRAY_VERTEX], "n": arr[Mesh.ARRAY_NORMAL], "uv": arr[Mesh.ARRAY_TEX_UV]})


## Crinkle pattern so dents are uneven creases rather than smooth scoops.
static func _crinkle(p: Vector3) -> float:
	return 0.72 + 0.28 * sin(p.x * 6.0 + p.y * 4.0) * sin(p.y * 7.0 + p.z * 3.1 + 0.4)


## How far the panel at body-space point p is pushed in for the given zone damage (0..1 each).
func dent_offset(p: Vector3, d: Dictionary) -> Vector3:
	var L := _L()
	var out := Vector3.ZERO
	var c := _crinkle(p)
	var f := float(d.get("front", 0.0))
	if f > 0.0:
		var w := smoothstep(L - 0.25 - 0.8 * f, L + 0.05, p.z)
		out.z -= w * f * 0.2 * c
		out.y += w * f * 0.025 * sin(p.x * 5.0 + 0.7)                # hood and wings buckle
		out.x -= w * f * 0.03 * signf(p.x) * c
	var r := float(d.get("rear", 0.0))
	if r > 0.0:
		var w := smoothstep(-L + 0.25 + 0.8 * r, -L - 0.05, p.z)
		out.z += w * r * 0.18 * c
		out.y += w * r * 0.04 * sin(p.x * 7.0 + 2.1)
	for side in ["left", "right"]:
		var a := float(d.get(side, 0.0))
		if a <= 0.0:
			continue
		var sgn := 1.0 if side == "left" else -1.0
		var hw := _hw(p.z)
		var w := smoothstep(hw * 0.45, hw, p.x * sgn)
		# One door-sized dent, wider the harder the hits.
		var z0 := 0.25 if side == "left" else -0.35
		var sigma := 0.45 + 0.6 * a
		w *= exp(-pow((p.z - z0) / sigma, 2.0))
		w *= smoothstep(1.25, 0.6, p.y)          # roof stays mostly straight
		out.x -= sgn * w * a * 0.14 * c
	return out


func apply_damage(d: Dictionary, live: bool = false) -> void:
	for e: Dictionary in _dentables:
		var mi: MeshInstance3D = e["mi"]
		var ov: PackedVector3Array = e["v"]
		var on: PackedVector3Array = e["n"]
		var off: Vector3 = e["off"]
		var nv := ov.duplicate()
		var nn := on.duplicate()
		var any := false
		for i in ov.size():
			var dp := dent_offset(ov[i] + off, d)
			if dp.length_squared() > 1e-8:
				nv[i] = ov[i] + dp
				any = true
		if any:
			# Creased shading: bend each moved triangle's normals toward its new face normal.
			for t in range(0, nv.size() - 2, 3):
				var moved := (nv[t] - ov[t]).length() + (nv[t + 1] - ov[t + 1]).length() + (nv[t + 2] - ov[t + 2]).length()
				if moved < 0.003:
					continue
				var fn := (nv[t + 1] - nv[t]).cross(nv[t + 2] - nv[t])
				if fn.length_squared() < 1e-12:
					continue
				fn = fn.normalized()
				if fn.dot(on[t]) < 0.0:
					fn = -fn
				var k := clampf(moved * 5.0, 0.0, 0.45)
				for q in 3:
					nn[t + q] = on[t + q].lerp(fn, k).normalized()
		var arr := []
		arr.resize(Mesh.ARRAY_MAX)
		arr[Mesh.ARRAY_VERTEX] = nv
		arr[Mesh.ARRAY_NORMAL] = nn
		arr[Mesh.ARRAY_TEX_UV] = e["uv"]
		var m := ArrayMesh.new()
		m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
		mi.mesh = m
	_apply_bumper(bumper_f, "front", float(d.get("front", 0.0)), 1.0, live)
	_apply_bumper(bumper_r, "rear", float(d.get("rear", 0.0)), -1.0, live)
	var f := float(d.get("front", 0.0))
	var r := float(d.get("rear", 0.0))
	var lft := float(d.get("left", 0.0))
	var rgt := float(d.get("right", 0.0))
	# A front hit breaks the lamp on the more-damaged side first, both once it's heavy.
	_break_lamp("head_l", f > 0.6 or (f > 0.3 and lft >= rgt) or lft > 0.75)
	_break_lamp("head_r", f > 0.6 or (f > 0.3 and rgt > lft) or rgt > 0.75)
	_break_lamp("tail_l", r > 0.6 or (r > 0.3 and lft >= rgt) or lft > 0.85)
	_break_lamp("tail_r", r > 0.6 or (r > 0.3 and rgt > lft) or rgt > 0.85)
	# Mirrors get knocked off by a side swipe.
	for side in ["left", "right"]:
		var m: MeshInstance3D = mirrors[side]
		if m != null:
			m.visible = float(d.get(side, 0.0)) < 0.5
	# A crumpled front pops the hood catch: it sits proud and flutters at speed.
	hood_popped = f > 0.55
	if hood_pivot != null and hood_pivot.rotation.x < 0.5:
		hood_pivot.rotation.x = 0.06 if hood_popped else 0.0
	_build_scrapes(d)
	_build_cracks(f > 0.5 or float(d.get("roof", 0.0)) > 0.3)


func _apply_bumper(bumper: Node3D, key: String, amount: float, dir: float, live: bool) -> void:
	if bumper == null:
		return
	var state := 0
	if amount > 0.85:
		state = 2
	elif amount > 0.45:
		state = 1
	if state == 2:
		if int(bumper_state[key]) != 2:
			if live and bumper.is_inside_tree():
				_drop_part(bumper)
			else:
				bumper.visible = false
	elif state == 1:
		bumper.visible = true
		# Hinged at one end: the free end drops and swings out.
		bumper.rotation = Vector3(0.05 * dir, 0.06 * dir, (0.12 + (amount - 0.45) * 0.55) * dir)
	else:
		bumper.visible = true
		bumper.rotation = Vector3.ZERO
	bumper_state[key] = state


## Knocks a part off the moving car as a loose physics object that tumbles down the road.
func _drop_part(part: Node3D) -> void:
	var world := get_tree().current_scene
	var centre := Vector3.ZERO
	for ch in part.get_children():
		centre += (ch as Node3D).position
	centre /= maxf(1.0, float(part.get_child_count()))
	var rb := RigidBody3D.new()
	rb.name = "LooseBumper"
	rb.mass = 8.0
	rb.collision_layer = 0
	rb.collision_mask = 1
	var cs := CollisionShape3D.new()
	var bs := BoxShape3D.new()
	bs.size = Vector3(1.4, 0.2, 0.15)
	cs.shape = bs
	cs.position = centre
	rb.add_child(cs)
	var gt := part.global_transform
	world.add_child(rb)
	rb.global_transform = gt
	var car := get_parent() as RigidBody3D
	if car != null:
		rb.linear_velocity = car.linear_velocity * 0.7 + Vector3.UP * 1.5
	rb.angular_velocity = Vector3(randf_range(-4, 4), randf_range(-4, 4), randf_range(-4, 4))
	part.get_parent().remove_child(part)
	rb.add_child(part)
	part.transform = Transform3D.IDENTITY
	get_tree().create_timer(20.0).timeout.connect(rb.queue_free)
	if part == bumper_f:
		bumper_f = null
	elif part == bumper_r:
		bumper_r = null


func _break_lamp(key: String, is_broken: bool) -> void:
	if _broken_mat == null:
		_broken_mat = StandardMaterial3D.new()
		_broken_mat.albedo_color = Color(0.1, 0.1, 0.1)
		_broken_mat.roughness = 0.9
	broken[key] = is_broken
	for lamp: MeshInstance3D in _lamps[key]:
		if not is_instance_valid(lamp):
			continue
		if is_broken:
			lamp.material_override = _broken_mat
			lamp.scale = Vector3(0.9, 0.6, 1.0)
		else:
			lamp.material_override = head_mat if key.begins_with("head") else tail_mat
			lamp.scale = Vector3.ONE


func headlights_working() -> int:
	return int(not broken["head_l"]) + int(not broken["head_r"])



# --- Scrapes and cracked glass ------------------------------------------------------------

static var _scrape_tex: Texture2D
static var _crack_tex: Texture2D


## Streaky horizontal scratches (primer and bare metal) with alpha for scissoring.
static func scrape_texture() -> Texture2D:
	if _scrape_tex != null:
		return _scrape_tex
	var w := 256
	var h := 128
	var img := Image.create(w, h, false, Image.FORMAT_RGBA8)
	img.fill(Color(0, 0, 0, 0))
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	for k in 140:
		var y := rng.randf_range(0, h)
		var x0 := rng.randf_range(-40, w)
		var len := rng.randf_range(20, 140)
		var slope := rng.randf_range(-0.08, 0.08)
		var bright := rng.randf_range(0.55, 0.95)
		var thick := rng.randi_range(1, 3)
		for i in int(len):
			var x := int(x0 + i) % w
			if x < 0:
				x += w
			for t in thick:
				var yy := int(y + i * slope + t) % h
				if yy < 0:
					yy += h
				var fade := 1.0 - absf(float(i) / len - 0.5) * 1.6
				img.set_pixel(x, yy, Color(bright, bright, bright * 1.02, clampf(fade, 0.0, 1.0)))
	_scrape_tex = ImageTexture.create_from_image(img)
	return _scrape_tex


## Spider-web crack: radial lines from an impact point plus a few rings.
static func crack_texture() -> Texture2D:
	if _crack_tex != null:
		return _crack_tex
	var n := 256
	var img := Image.create(n, n, false, Image.FORMAT_RGBA8)
	img.fill(Color(0, 0, 0, 0))
	var rng := RandomNumberGenerator.new()
	rng.seed = 11
	var c := Vector2(n * 0.38, n * 0.42)
	for k in 22:
		var a := rng.randf() * TAU
		var p := c
		var len := rng.randf_range(60, 200)
		for i in int(len):
			a += rng.randf_range(-0.06, 0.06)
			p += Vector2(cos(a), sin(a))
			if p.x < 0 or p.y < 0 or p.x >= n or p.y >= n:
				break
			img.set_pixel(int(p.x), int(p.y), Color(0.9, 0.92, 0.95, 0.9))
	for ring in [14.0, 28.0, 46.0]:
		for k in 220:
			var a := TAU * k / 220.0
			var r: float = ring + rng.randf_range(-2.5, 2.5)
			var p := c + Vector2(cos(a), sin(a)) * r
			if rng.randf() < 0.7 and p.x >= 0 and p.y >= 0 and p.x < n and p.y < n:
				img.set_pixel(int(p.x), int(p.y), Color(0.9, 0.92, 0.95, 0.8))
	_crack_tex = ImageTexture.create_from_image(img)
	return _crack_tex


## Copies the dented triangles of the shell a hair outward with scratch texture; how much shows
## follows how hard that spot was hit.
func _build_scrapes(d: Dictionary) -> void:
	if _scrapes != null:
		_scrapes.queue_free()
		_scrapes = null
	var any := false
	for k: String in d.keys():
		if float(d[k]) > 0.12:
			any = true
	if not any or _dentables.is_empty():
		return
	var e: Dictionary = _dentables[0]
	var mi: MeshInstance3D = e["mi"]
	var arr := mi.mesh.surface_get_arrays(0)
	var dv: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
	var dn: PackedVector3Array = arr[Mesh.ARRAY_NORMAL]
	var ov: PackedVector3Array = e["v"]
	var verts := PackedVector3Array()
	var norms := PackedVector3Array()
	var uvs := PackedVector2Array()
	var cols := PackedColorArray()
	for t in range(0, dv.size() - 2, 3):
		var moved := (dv[t] - ov[t]).length() + (dv[t + 1] - ov[t + 1]).length() + (dv[t + 2] - ov[t + 2]).length()
		if moved < 0.012:
			continue
		var a := clampf(moved * 5.0, 0.3, 1.0)
		for q in 3:
			var p := dv[t + q]
			var nn := dn[t + q]
			verts.append(p + nn * 0.003)
			norms.append(nn)
			uvs.append(Vector2(p.z * 0.9, p.y * 1.4) if absf(nn.x) > 0.5 else Vector2(p.x * 0.9, p.y * 1.4))
			cols.append(Color(1, 1, 1, a))
	if verts.is_empty():
		return
	var out := []
	out.resize(Mesh.ARRAY_MAX)
	out[Mesh.ARRAY_VERTEX] = verts
	out[Mesh.ARRAY_NORMAL] = norms
	out[Mesh.ARRAY_TEX_UV] = uvs
	out[Mesh.ARRAY_COLOR] = cols
	var m := ArrayMesh.new()
	m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, out)
	var mat := StandardMaterial3D.new()
	mat.albedo_texture = scrape_texture()
	mat.albedo_color = Color(0.72, 0.72, 0.74)
	mat.vertex_color_use_as_albedo = true
	mat.metallic = 0.55
	mat.roughness = 0.45
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR
	mat.alpha_scissor_threshold = 0.35
	mat.uv1_scale = Vector3(1, 1, 1)
	mat.texture_repeat = true
	_scrapes = MeshInstance3D.new()
	_scrapes.name = "Scrapes"
	_scrapes.mesh = m
	_scrapes.material_override = mat
	add_child(_scrapes)


## Cracked windscreen: the front-facing glass triangles get a crack overlay.
func _build_cracks(on: bool) -> void:
	cracked = on
	if _cracks != null:
		_cracks.queue_free()
		_cracks = null
	if not on or _glass_mi == null:
		return
	var arr := _glass_mi.mesh.surface_get_arrays(0)
	var gv: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
	var gn: PackedVector3Array = arr[Mesh.ARRAY_NORMAL]
	var rf := float(P("roof_f", 0.0))
	var cowl := float(P("cowl", 0.62))
	var verts := PackedVector3Array()
	var norms := PackedVector3Array()
	var uvs := PackedVector2Array()
	for t in range(0, gv.size() - 2, 3):
		var cz := (gv[t].z + gv[t + 1].z + gv[t + 2].z) / 3.0
		if cz < rf - 0.02 or gn[t].z < 0.2:
			continue
		for q in 3:
			var p := gv[t + q]
			verts.append(p + gn[t + q] * 0.004)
			norms.append(gn[t + q])
			uvs.append(Vector2(0.5 + p.x / (_hw(cowl) * 2.0), (p.z - rf) / maxf(0.1, cowl - rf)))
	if verts.is_empty():
		return
	var out := []
	out.resize(Mesh.ARRAY_MAX)
	out[Mesh.ARRAY_VERTEX] = verts
	out[Mesh.ARRAY_NORMAL] = norms
	out[Mesh.ARRAY_TEX_UV] = uvs
	var m := ArrayMesh.new()
	m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, out)
	var mat := StandardMaterial3D.new()
	mat.albedo_texture = crack_texture()
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.albedo_color = Color(0.85, 0.88, 0.92, 0.85)
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	_cracks = MeshInstance3D.new()
	_cracks.name = "Cracks"
	_cracks.mesh = m
	_cracks.material_override = mat
	add_child(_cracks)
