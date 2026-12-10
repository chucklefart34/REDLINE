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


func set_headlights(on: bool) -> void:
	head_mat.emission_energy_multiplier = 5.0 if on else 0.3
	for pod in _popups:
		pod.rotation.x = -1.1 if on else 0.0


func open_hood(open: bool, animate: bool = true) -> void:
	var target := 1.15 if open else 0.0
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
	add_child(body_kit.instance(paint_mat, true))
	hood_pivot = Node3D.new()
	hood_pivot.name = "HoodPivot"
	hood_pivot.position = hinge
	add_child(hood_pivot)
	hood_pivot.add_child(hood_kit.instance(paint_mat, true))
	hood_pivot.add_child(hood_in.instance(bay_mat, false))

	# Engine bay tub (only visible with the hood open).
	var bay_front := L - 0.2
	var bay_w := _hw((cowl + bay_front) * 0.5) * 0.86
	bay_info = {"z_rear": cowl, "z_front": bay_front, "half_w": bay_w, "floor_y": 0.28, "top_y": _top(cowl)}
	var bay_len := bay_front - cowl
	var bay_z := (bay_front + cowl) * 0.5
	_box(Vector3(bay_w * 2.0, 0.04, bay_len), Vector3(0, 0.27, bay_z), bay_mat)
	_box(Vector3(bay_w * 2.0, _top(cowl) - 0.27, 0.04), Vector3(0, (_top(cowl) + 0.27) * 0.5, cowl + 0.02), bay_mat)
	for s in [-1.0, 1.0]:
		var sx: float = s
		_box(Vector3(0.03, _top(cowl) - 0.3, bay_len), Vector3(sx * bay_w, (_top(cowl) + 0.3) * 0.5 - 0.02, bay_z), bay_mat)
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
	add_child(glass_kit.instance(glass, true))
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

	# Front: bumper, intake, plate, grille, lights
	_box(Vector3(front_w + 0.04, 0.2, 0.14), Vector3(0, 0.33, L + 0.02), dark_paint)
	_box(Vector3(front_w + 0.05, 0.05, 0.15), Vector3(0, 0.4, L + 0.025), _trim)
	_box(Vector3(front_w * 0.55, 0.07, 0.05), Vector3(0, 0.29, L + 0.08), _trim)
	_box(Vector3(0.36, 0.11, 0.02), Vector3(0, 0.33, L + 0.1), plate)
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
			_popups.append(pod)
			_box(Vector3(0.44, 0.045, 0.04), Vector3(sx * W * 0.58, nose - 0.08, L + 0.005), amber)
		elif lights == "quad":
			for k in 2:
				var lx := sx * (W * 0.45 + k * W * 0.2)
				_box(Vector3(0.17, 0.12, 0.04), Vector3(lx, nose - 0.09, L - 0.01), _trim)
				_box(Vector3(0.14, 0.09, 0.02), Vector3(lx, nose - 0.09, L + 0.012), head_mat)
			_box(Vector3(0.12, 0.05, 0.02), Vector3(sx * W * 0.8, 0.42, L + 0.09), amber)
		else:
			_box(Vector3(0.46, 0.1, 0.05), Vector3(sx * W * 0.58, nose - 0.08, L - 0.01), _trim)
			_box(Vector3(0.42, 0.065, 0.02), Vector3(sx * W * 0.58, nose - 0.08, L + 0.018), head_mat)
			_box(Vector3(0.14, 0.05, 0.02), Vector3(sx * W * 0.82, 0.42, L + 0.09), amber)
		if style == "fastback" or style == "sedan":
			_box(Vector3(0.13, 0.06, 0.02), Vector3(sx * W * 0.55, 0.3, L + 0.095), Art.emissive("fog", Color(1.0, 0.95, 0.8), 1.2))

	# Rear: bumper, lights, plate, exhaust
	_box(Vector3(rear_w + 0.04, 0.22, 0.14), Vector3(0, 0.36, -L - 0.02), dark_paint)
	_box(Vector3(rear_w + 0.05, 0.05, 0.15), Vector3(0, 0.44, -L - 0.025), _trim)
	var tl_y := tail - 0.1
	if String(P("taillights", "bar")) == "split":
		for s in [-1.0, 1.0]:
			_box(Vector3(0.22, 0.24, 0.04), Vector3(float(s) * rear_w * 0.42, tl_y - 0.05, -L - 0.005), tail_mat)
		_box(Vector3(0.36, 0.13, 0.02), Vector3(0, tl_y - 0.12, -L - 0.005), plate)
	else:
		for s in [-1.0, 1.0]:
			_box(Vector3(rear_w * 0.36, 0.14, 0.04), Vector3(float(s) * rear_w * 0.29, tl_y, -L - 0.005), tail_mat)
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
	for s in [-1.0, 1.0]:
		var wiper := _box(Vector3(0.45, 0.012, 0.02), Vector3(float(s) * 0.25 - 0.1, _belt(cowl) + 0.02, cowl - 0.05), _trim)
		wiper.rotation.y = 0.12
	var seat := Art.mat("seat", Color(0.12, 0.11, 0.1), 0.0, 0.9)
	var seat_z := lerpf(float(P("roof_f", 0.0)), rr, 0.45)
	for s in [-0.36, 0.36]:
		_box(Vector3(0.48, 0.5, 0.12), Vector3(float(s), _belt(seat_z) + 0.18, seat_z), seat)
	_box(Vector3(W * 1.25, 0.14, 0.35), Vector3(0, _belt(cowl) + 0.06, cowl - 0.38), seat)
	var under := Art.mat("underbody", Color(0.015, 0.015, 0.015), 0.0, 1.0)
	var rear_end := -L * 0.9
	_box(Vector3(W * 1.75, 0.4, cowl - rear_end), Vector3(0, 0.35, (cowl + rear_end) * 0.5), under)
	_box(Vector3(W * 1.75, 0.12, L - cowl), Vector3(0, 0.2, (L + cowl) * 0.5), under)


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
	mi.position = pos
	add_child(mi)
	return mi
