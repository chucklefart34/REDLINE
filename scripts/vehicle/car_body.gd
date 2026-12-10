class_name CarBody
extends Node3D
## Procedural late-80s notchback coupé body (fictional Hoshino Kestrel), lofted from
## cross-sections. Front is +Z. Wheel arches are cut around the stock wheel centre, so a lowered
## car visibly tucks its tyres into the arches.

const LENGTH_HALF := 2.22
const WHEELBASE_HALF := 1.2
const WHEEL_Y := 0.29          # stock wheel centre height above chassis origin
const ARCH_R := 0.35
const STEP := 0.05

var paint := Color(0.86, 0.85, 0.8)
var tail_mat: StandardMaterial3D
var head_mat: StandardMaterial3D
var paint_mat: StandardMaterial3D


static func create(color: Color) -> CarBody:
	var b := CarBody.new()
	b.name = "Body"
	b.paint = color
	b._build()
	return b


func set_brake(on: bool) -> void:
	tail_mat.emission_energy_multiplier = 5.0 if on else 1.5


func set_headlights(on: bool) -> void:
	head_mat.emission_energy_multiplier = 5.0 if on else 0.4


# --- Shape functions -------------------------------------------------------------------------

func _hw(z: float) -> float:
	return 0.845 - 0.07 * smoothstep(1.85, 2.22, z) - 0.05 * smoothstep(1.95, 2.22, -z)


func _top(z: float) -> float:
	if z > 0.62:
		var t := (z - 0.62) / 1.6
		return 0.80 - 0.13 * t - 0.03 * t * t
	if z > -1.25:
		return _belt(z)
	return lerpf(0.80, 0.885, smoothstep(1.25, 1.42, -z)) - 0.075 * smoothstep(2.0, 2.22, -z)


func _belt(z: float) -> float:
	return lerpf(0.79, 0.84, smoothstep(0.6, 1.5, -z))


func _crown(z: float) -> float:
	if z > 0.62:
		return 0.03
	if z < -1.3:
		return 0.02
	return 0.0


func _sill(z: float) -> float:
	return 0.22 + 0.06 * smoothstep(1.95, 2.22, absf(z))


func _arch(z: float) -> float:
	var best := -1.0
	for zw in [WHEELBASE_HALF, -WHEELBASE_HALF]:
		var dz: float = z - float(zw)
		if absf(dz) < ARCH_R:
			best = maxf(best, WHEEL_Y + sqrt(ARCH_R * ARCH_R - dz * dz))
	return best


func _body_ring(z: float) -> Array[Vector3]:
	var hw := _hw(z)
	var top := _top(z)
	var belt := minf(_belt(z), top - 0.015)
	var sill := _sill(z)
	var arch := _arch(z)
	var y0 := maxf(sill, arch)
	var y1 := maxf(sill + 0.1, arch + 0.015)
	var y2 := maxf(belt - 0.14, y1 + 0.01)
	var y3 := maxf(belt - 0.015, y2 + 0.005)
	var cr := _crown(z)
	var half: Array[Vector2] = [Vector2(hw * 0.93, y0), Vector2(hw, y1), Vector2(hw, y2), Vector2(hw * 0.985, y3),
		Vector2(hw * 0.9, top), Vector2(hw * 0.5, top + cr), Vector2(0.0, top + cr * 1.1)]
	var ring: Array[Vector3] = []
	for p in half:
		ring.append(Vector3(-p.x, p.y, z))
	for k in range(half.size() - 2, -1, -1):
		ring.append(Vector3(half[k].x, half[k].y, z))
	return ring


func _roof(z: float) -> float:
	var b := _belt(z)
	if z > 0.0:
		return lerpf(1.275, b, clampf(z / 0.6, 0.0, 1.0))
	if z > -0.72:
		return 1.275
	return lerpf(1.275, b + 0.03, clampf((-0.72 - z) / 0.58, 0.0, 1.0))


func _glass_ring(z: float) -> Array[Vector3]:
	var b := _belt(z)
	var r := _roof(z)
	var hb := _hw(z) * 0.93
	var ht := lerpf(hb, 0.63, clampf((r - b) / 0.45, 0.0, 1.0))
	var rail := minf(0.045, (r - b) * 0.25)
	# base -> top of side glass -> roof rail / pillar (painted) -> roof centre, then mirrored
	return [Vector3(-hb, b, z), Vector3(-ht - 0.01, r - rail, z), Vector3(-ht + 0.03, r, z), Vector3(0, r + 0.015, z),
		Vector3(ht - 0.03, r, z), Vector3(ht + 0.01, r - rail, z), Vector3(hb, b, z)]


# --- Mesh assembly ---------------------------------------------------------------------------

func _build() -> void:
	paint_mat = StandardMaterial3D.new()
	paint_mat.albedo_color = paint
	paint_mat.metallic = 0.35
	paint_mat.roughness = 0.3
	paint_mat.clearcoat_enabled = true
	paint_mat.clearcoat = 1.0
	paint_mat.clearcoat_roughness = 0.12
	var glass := StandardMaterial3D.new()
	glass.albedo_color = Color(0.07, 0.08, 0.09)
	glass.metallic = 0.55
	glass.roughness = 0.04
	var trim := Art.mat("car_trim", Color(0.035, 0.035, 0.04), 0.0, 0.6)
	var dark_paint := paint_mat.duplicate() as StandardMaterial3D
	dark_paint.albedo_color = paint.darkened(0.12)

	# Body loft
	var stations: Array[float] = []
	var z := -LENGTH_HALF
	while z < LENGTH_HALF:
		stations.append(z)
		z += STEP
	stations.append(LENGTH_HALF)
	var grid: Array = []
	for zz in stations:
		grid.append(_body_ring(zz))
	var body := _loft(grid, Vector3(0, 0.55, 0))
	# Vector3.FORWARD is -Z (the rear of this car); Vector3.BACK is +Z (the nose).
	_cap(body, grid[0], Vector3.FORWARD)
	_cap(body, grid[grid.size() - 1], Vector3.BACK)
	_add(body, paint_mat, true)

	# Greenhouse: side glass + windscreen/rear glass, with a painted roof panel.
	var gst: Array[float] = []
	z = -1.30
	while z < 0.6:
		gst.append(z)
		z += STEP
	gst.append(0.6)
	var ggrid: Array = []
	for zz in gst:
		ggrid.append(_glass_ring(zz))
	var glass_kit := MeshKit.new()
	var roof_kit := MeshKit.new()
	for i in ggrid.size() - 1:
		var zm := (gst[i] + gst[i + 1]) * 0.5
		var segs: int = (ggrid[i] as Array).size() - 1
		for j in segs:
			var a: Vector3 = ggrid[i][j]
			var b2: Vector3 = ggrid[i + 1][j]
			var c: Vector3 = ggrid[i + 1][j + 1]
			var d: Vector3 = ggrid[i][j + 1]
			var n := (b2 - a).cross(d - a).normalized()
			var mid := (a + c) * 0.5
			if n.dot(mid - Vector3(0, 0.75, zm)) < 0.0:
				n = -n
			# Segments 1 and 4 are the roof rails, which become the A- and C-pillars at the screens.
			var painted := j == 1 or j == 4 or ((j == 2 or j == 3) and zm < -0.03 and zm > -0.7)
			(roof_kit if painted else glass_kit).quad(a, b2, c, d, n, n, n, n)
	_add(glass_kit, glass, true)
	_add(roof_kit, paint_mat, true)

	# B-pillars
	for s in [-1.0, 1.0]:
		var sx: float = s
		var by := _belt(-0.38)
		var p := _box(Vector3(0.03, 1.27 - by, 0.11), Vector3(sx * 0.73, (1.27 + by) * 0.5, -0.38), paint_mat)
		p.rotation.z = sx * 0.2

	# Bumpers, grille, lights, plates
	_box(Vector3(1.6, 0.22, 0.14), Vector3(0, 0.34, 2.24), dark_paint)
	_box(Vector3(1.0, 0.08, 0.05), Vector3(0, 0.36, 2.31), trim)          # lower intake
	_box(Vector3(0.36, 0.11, 0.02), Vector3(0, 0.36, 2.315), Art.mat("plate", Color(0.85, 0.85, 0.8), 0.0, 0.5))
	_box(Vector3(1.62, 0.24, 0.14), Vector3(0, 0.38, -2.24), dark_paint)
	_box(Vector3(0.36, 0.17, 0.02), Vector3(0, 0.62, -2.235), Art.mat("plate", Color(0.85, 0.85, 0.8), 0.0, 0.5))
	head_mat = StandardMaterial3D.new()
	head_mat.albedo_color = Color(0.9, 0.9, 0.85)
	head_mat.emission_enabled = true
	head_mat.emission = Color(1.0, 0.95, 0.82)
	head_mat.emission_energy_multiplier = 0.4
	tail_mat = StandardMaterial3D.new()
	tail_mat.albedo_color = Color(0.45, 0.02, 0.02)
	tail_mat.emission_enabled = true
	tail_mat.emission = Color(1.0, 0.08, 0.05)
	tail_mat.emission_energy_multiplier = 1.5
	var amber := Art.emissive("car_amber", Color(1.0, 0.5, 0.1), 0.8)
	for s in [-1.0, 1.0]:
		var sx: float = s
		_box(Vector3(0.46, 0.1, 0.05), Vector3(sx * 0.5, 0.58, 2.215), trim)           # headlight housing
		_box(Vector3(0.42, 0.065, 0.02), Vector3(sx * 0.5, 0.58, 2.242), head_mat)     # lens
		_box(Vector3(0.14, 0.05, 0.02), Vector3(sx * 0.72, 0.42, 2.312), amber)
		_box(Vector3(0.6, 0.15, 0.04), Vector3(sx * 0.47, 0.71, -2.24), tail_mat)      # taillights
		_box(Vector3(0.09, 0.07, 0.13), Vector3(sx * 0.9, 0.93, 0.52), paint_mat)      # mirrors
		_box(Vector3(0.02, 0.05, 1.66), Vector3(sx * 0.853, 0.47, 0.0), trim)          # rubbing strip
		_box(Vector3(0.02, 0.05, 0.38), Vector3(sx * 0.85, 0.47, 1.78), trim)
		_box(Vector3(0.02, 0.05, 0.3), Vector3(sx * 0.84, 0.47, -1.82), trim)
	_box(Vector3(0.36, 0.11, 0.03), Vector3(0, 0.71, -2.235), Art.mat("tail_garnish", Color(0.22, 0.03, 0.03), 0.3, 0.25))
	for x in [-0.42, -0.3]:
		var tip := MeshInstance3D.new()
		var cyl := CylinderMesh.new()
		cyl.top_radius = 0.04
		cyl.bottom_radius = 0.04
		cyl.height = 0.18
		cyl.radial_segments = 10
		tip.mesh = cyl
		tip.material_override = Art.mat("chrome", Color(0.8, 0.8, 0.82), 1.0, 0.15)
		tip.rotation = Vector3(PI / 2.0, 0, 0)
		tip.position = Vector3(float(x), 0.24, -2.27)
		add_child(tip)
	# Underbody / wheel-well liners (what you see through the arches) and interior silhouette.
	_box(Vector3(1.5, 0.4, 4.1), Vector3(0, 0.36, 0), Art.mat("underbody", Color(0.015, 0.015, 0.015), 0.0, 1.0))
	var seat := Art.mat("seat", Color(0.12, 0.11, 0.1), 0.0, 0.9)
	for s in [-0.36, 0.36]:
		_box(Vector3(0.48, 0.5, 0.12), Vector3(float(s), 0.98, -0.55), seat)
	_box(Vector3(1.05, 0.14, 0.35), Vector3(0, 0.86, 0.22), seat)


func _loft(grid: Array, centre: Vector3) -> MeshKit:
	var kit := MeshKit.new()
	var rows := grid.size()
	var cols: int = (grid[0] as Array).size()
	var normals: Array = []
	for i in rows:
		var nr: Array[Vector3] = []
		for j in cols:
			var p: Vector3 = grid[i][j]
			var pz_a: Vector3 = grid[maxi(i - 1, 0)][j]
			var pz_b: Vector3 = grid[mini(i + 1, rows - 1)][j]
			var pr_a: Vector3 = grid[i][maxi(j - 1, 0)]
			var pr_b: Vector3 = grid[i][mini(j + 1, cols - 1)]
			var n := (pz_b - pz_a).cross(pr_b - pr_a).normalized()
			var out := p - Vector3(0, centre.y, p.z)
			if n.dot(out) < 0.0:
				n = -n
			nr.append(n)
		normals.append(nr)
	for i in rows - 1:
		for j in cols - 1:
			kit.quad(grid[i][j], grid[i + 1][j], grid[i + 1][j + 1], grid[i][j + 1],
				normals[i][j], normals[i + 1][j], normals[i + 1][j + 1], normals[i][j + 1])
	return kit


func _cap(kit: MeshKit, ring: Array, n: Vector3) -> void:
	var c := Vector3.ZERO
	for p: Vector3 in ring:
		c += p
	c /= float(ring.size())
	for j in ring.size():
		var a: Vector3 = ring[j]
		var b: Vector3 = ring[(j + 1) % ring.size()]
		kit.tri(c, a, b, n, n, n)


func _add(kit: MeshKit, m: Material, shadows: bool) -> void:
	var mi := kit.instance(m, shadows)
	add_child(mi)


func _box(size: Vector3, pos: Vector3, m: Material) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = Art.box_mesh(size)
	mi.material_override = m
	mi.position = pos
	add_child(mi)
	return mi
