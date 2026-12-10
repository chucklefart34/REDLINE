class_name ExpresswayBuilder
extends Node3D
## Builds a night expressway along any centreline (closed loop or point-to-point):
## asphalt deck with lane markings, jersey barriers + chain-link fence (with collision),
## sodium lamps with light pools, elevated deck on pillars, skyline, gantry signs, start line.
##
## Performance: every repeated object is a MultiMesh (one draw call per type) and only a small
## pool of real OmniLights follows the camera; the rest of the lighting is emissive + painted pools.

const SHOULDER := 1.6
const LAMP_SPACING := 32.0
const PILLAR_SPACING := 30.0
const GROUND_Y := -9.0

var points := PackedVector3Array()
var closed := false
var road_width := 11.0
var half_deck := 7.1
var lefts := PackedVector3Array()
var dists := PackedFloat32Array()
var total_length := 0.0
var lamp_heads: Array[Vector3] = []
var light_pool: LampLightPool
var atmosphere: Atmosphere
var rng := RandomNumberGenerator.new()


## Height of the ground under the deck (races: 9 m below a deck at 0; free roam: port level).
var ground_y := GROUND_Y
## [[side, i0, i1], ...]: barrier openings (e.g. where an on-ramp merges). side 1 = left.
var wall_gaps: Array = []


func build(pts: PackedVector3Array, is_closed: bool, opts: Dictionary = {}) -> void:
	points = pts
	ground_y = float(opts.get("ground_y", GROUND_Y))
	wall_gaps = opts.get("wall_gaps", [])
	closed = is_closed
	road_width = float(opts.get("width", 11.0))
	half_deck = road_width * 0.5 + SHOULDER
	rng.seed = int(opts.get("seed", 7))
	_frames()
	if bool(opts.get("atmosphere", true)):
		atmosphere = Atmosphere.create(Atmosphere.current)
		add_child(atmosphere)
	_deck()
	_walls_and_fence()
	_lamps(String(opts.get("lamps", "both")))
	if bool(opts.get("elevated", true)):
		_pillars()
	if bool(opts.get("ground", true)):
		_ground()
	if bool(opts.get("scenery", true)):
		_skyline()
		_far_lights()
		_cranes()
	_gantries(opts.get("signs", ["BAYSHORE", "PORT EXIT 2km", "DAIKOKU JCT", "AIRPORT 5km"]))
	_start_line(bool(opts.get("start_line", true)), int(opts.get("start_index", 3)))
	if atmosphere != null:
		light_pool = LampLightPool.new()
		light_pool.lamps = lamp_heads
		add_child(light_pool)
		atmosphere.pool = light_pool
		atmosphere.apply(atmosphere.time)


func point_count() -> int:
	return points.size()


## Transform at a path index, facing along the road. `lateral` > 0 is to the left.
func frame_at(i: int, lateral: float = 0.0, height: float = 0.5) -> Transform3D:
	i = clampi(i, 0, points.size() - 1)
	var fwd := _tangent(i)
	var rot := Basis(Vector3.UP, atan2(fwd.x, fwd.z))
	return Transform3D(rot, points[i] + lefts[i] * lateral + Vector3.UP * height)


func _tangent(i: int) -> Vector3:
	var n := points.size()
	var a: Vector3
	var b: Vector3
	if closed:
		a = points[(i - 1 + n) % n]
		b = points[(i + 1) % n]
	else:
		a = points[maxi(i - 1, 0)]
		b = points[mini(i + 1, n - 1)]
	var t := b - a
	t.y = 0.0
	return t.normalized() if t.length() > 0.001 else Vector3.FORWARD


func _frames() -> void:
	lefts.resize(points.size())
	dists.resize(points.size())
	var acc := 0.0
	for i in points.size():
		lefts[i] = Vector3.UP.cross(_tangent(i)).normalized()
		if i > 0:
			acc += points[i].distance_to(points[i - 1])
		dists[i] = acc
	total_length = acc + (points[0].distance_to(points[points.size() - 1]) if closed else 0.0)


func _seg_count() -> int:
	return points.size() if closed else points.size() - 1


func _deck() -> void:
	var kit := MeshKit.new()
	var under := MeshKit.new()
	var n := points.size()
	for i in _seg_count():
		var j := (i + 1) % n
		var vi := dists[i]
		var vj := dists[j] if j > i else total_length
		var li := points[i] + lefts[i] * half_deck
		var ri := points[i] - lefts[i] * half_deck
		var lj := points[j] + lefts[j] * half_deck
		var rj := points[j] - lefts[j] * half_deck
		kit.quad(li, lj, rj, ri, Vector3.UP, Vector3.UP, Vector3.UP, Vector3.UP,
			Vector2(0, vi), Vector2(0, vj), Vector2(1, vj), Vector2(1, vi))
		# Deck girders and underside.
		var d := Vector3.DOWN * 1.5
		var off := 0.6
		under.quad(li + lefts[i] * off, lj + lefts[j] * off, lj + lefts[j] * off + d, li + lefts[i] * off + d, lefts[i], lefts[j], lefts[j], lefts[i])
		under.quad(ri - lefts[i] * off, rj - lefts[j] * off, rj - lefts[j] * off + d, ri - lefts[i] * off + d, -lefts[i], -lefts[j], -lefts[j], -lefts[i])
		under.quad(li + lefts[i] * off + d, lj + lefts[j] * off + d, rj - lefts[j] * off + d, ri - lefts[i] * off + d, Vector3.DOWN, Vector3.DOWN, Vector3.DOWN, Vector3.DOWN)
	var road := kit.instance(Art.road_material(half_deck * 2.0, road_width))
	road.name = "Road"
	add_child(road)
	var col := kit.collision_body()
	col.name = "RoadCollision"
	add_child(col)
	add_child(under.instance(Art.mat("girder", Color(0.32, 0.31, 0.29), 0.0, 0.9)))


## Jersey barrier profile (lateral offset outward from the deck edge, height).
const WALL_PROFILE := [Vector2(-0.55, 0.0), Vector2(-0.42, 0.25), Vector2(-0.3, 0.95), Vector2(-0.1, 0.95), Vector2(0.6, 0.95), Vector2(0.6, -1.5)]


func _walls_and_fence() -> void:
	var wall := MeshKit.new()
	var fence := MeshKit.new()
	var collide := MeshKit.new()
	var posts: Array[Transform3D] = []
	var n := points.size()
	for side in [1.0, -1.0]:
		var s: float = side
		for i in _seg_count():
			var j := (i + 1) % n
			var vi := dists[i]
			var vj := dists[j] if j > i else total_length
			if _in_gap(s, i):
				continue
			for k in WALL_PROFILE.size() - 1:
				var p0: Vector2 = WALL_PROFILE[k]
				var p1: Vector2 = WALL_PROFILE[k + 1]
				var a := points[i] + lefts[i] * s * (half_deck + p0.x) + Vector3.UP * p0.y
				var b := points[j] + lefts[j] * s * (half_deck + p0.x) + Vector3.UP * p0.y
				var c := points[j] + lefts[j] * s * (half_deck + p1.x) + Vector3.UP * p1.y
				var d := points[i] + lefts[i] * s * (half_deck + p1.x) + Vector3.UP * p1.y
				var seg := p1 - p0
				# Profile normal facing inward toward the road (or up for the top).
				var nl := Vector2(seg.y, -seg.x).normalized()
				if nl.x > 0.01 or (absf(nl.x) <= 0.01 and nl.y < 0.0):
					nl = -nl
				if k == WALL_PROFILE.size() - 2:
					nl = Vector2(1, 0)   # outer face points away from the road
				var ni := lefts[i] * s * nl.x + Vector3.UP * nl.y
				var nj := lefts[j] * s * nl.x + Vector3.UP * nl.y
				wall.quad(a, b, c, d, ni, nj, nj, ni, Vector2(vi * 0.25, p0.y), Vector2(vj * 0.25, p0.y), Vector2(vj * 0.25, p1.y), Vector2(vi * 0.25, p1.y))
			# Fence on top of the barrier, from 0.95 m to 2.9 m.
			var fo := half_deck + 0.1
			var fa := points[i] + lefts[i] * s * fo + Vector3.UP * 0.95
			var fb := points[j] + lefts[j] * s * fo + Vector3.UP * 0.95
			var inward_i := -lefts[i] * s
			var inward_j := -lefts[j] * s
			fence.quad(fa, fb, fb + Vector3.UP * 1.95, fa + Vector3.UP * 1.95, inward_i, inward_j, inward_j, inward_i,
				Vector2(vi / 0.3, 6.5), Vector2(vj / 0.3, 6.5), Vector2(vj / 0.3, 0), Vector2(vi / 0.3, 0))
			# Invisible tall collision wall so cars can't leave the deck.
			var ca := points[i] + lefts[i] * s * (half_deck - 0.35)
			var cb := points[j] + lefts[j] * s * (half_deck - 0.35)
			collide.quad(ca + Vector3.DOWN, cb + Vector3.DOWN, cb + Vector3.UP * 3.2, ca + Vector3.UP * 3.2, inward_i, inward_j, inward_j, inward_i)
			if i % 2 == 0:
				var fwd := _tangent(i)
				posts.append(Transform3D(Basis(Vector3.UP, atan2(fwd.x, fwd.z)), points[i] + lefts[i] * s * fo + Vector3.UP * 1.9))
	var wmi := wall.instance(Art.concrete())
	wmi.name = "Barriers"
	add_child(wmi)
	add_child(fence.instance(Art.fence_material()))
	var cbody := collide.collision_body()
	cbody.name = "WallCollision"
	add_child(cbody)
	add_child(Art.multimesh(Art.box_mesh(Vector3(0.07, 1.95, 0.07)), posts, Art.mat("post", Color(0.4, 0.42, 0.4), 0.7, 0.5)))


func _in_gap(side: float, i: int) -> bool:
	for g: Array in wall_gaps:
		if float(g[0]) == side and i >= int(g[1]) and i < int(g[2]):
			return true
	return false


func _lamps(mode: String) -> void:
	if mode == "none":
		return
	var poles: Array[Transform3D] = []
	var arms: Array[Transform3D] = []
	var heads: Array[Transform3D] = []
	var pools: Array[Transform3D] = []
	var next := 10.0
	var side := 1.0
	for i in points.size():
		if dists[i] < next:
			continue
		next = dists[i] + LAMP_SPACING
		if mode == "both":
			side = -side
		if _in_gap(side, i) or _in_gap(side, i + 3) or _in_gap(side, i - 3):
			continue
		var base := points[i] + lefts[i] * side * (half_deck + 0.35)
		var fwd := _tangent(i)
		var inward := -lefts[i] * side
		var face := Basis.looking_at(inward, Vector3.UP)
		poles.append(Transform3D(Basis(), base + Vector3.UP * 4.75))
		var arm_c := base + inward * 1.3 + Vector3.UP * 9.4
		arms.append(Transform3D(face, arm_c))
		var head := base + inward * 2.5 + Vector3.UP * 9.25
		heads.append(Transform3D(face, head))
		lamp_heads.append(head + Vector3.DOWN * 0.3)
		var pool_c := Vector3(head.x, points[i].y + 0.035, head.z) + inward * 1.5
		pools.append(Transform3D(Basis(Vector3.UP, atan2(fwd.x, fwd.z)) * Basis.from_scale(Vector3(19, 1, 27)), pool_c))
	var pole_mesh := CylinderMesh.new()
	pole_mesh.top_radius = 0.07
	pole_mesh.bottom_radius = 0.11
	pole_mesh.height = 9.5
	pole_mesh.radial_segments = 8
	var metal := Art.mat("lamp_pole", Color(0.55, 0.56, 0.55), 0.6, 0.45)
	add_child(Art.multimesh(pole_mesh, poles, metal))
	add_child(Art.multimesh(Art.box_mesh(Vector3(0.1, 0.1, 2.6)), arms, metal))
	add_child(Art.multimesh(Art.box_mesh(Vector3(0.45, 0.14, 0.8)), heads, Art.emissive("lamp_head", Art.SODIUM_HOT, 6.0)))
	var plane := PlaneMesh.new()
	plane.size = Vector2(1, 1)
	add_child(Art.multimesh(plane, pools, Art.light_pool_material()))


func _pillars() -> void:
	var pillars: Array[Transform3D] = []
	var caps: Array[Transform3D] = []
	var next := 0.0
	for i in points.size():
		if dists[i] < next:
			continue
		next = dists[i] + PILLAR_SPACING
		var fwd := _tangent(i)
		var rot := Basis(Vector3.UP, atan2(fwd.x, fwd.z))
		var h := points[i].y - ground_y - 1.5
		pillars.append(Transform3D(rot * Basis.from_scale(Vector3(2.2, h, 2.2)), points[i] + Vector3.DOWN * (1.5 + h * 0.5)))
		caps.append(Transform3D(rot, points[i] + Vector3.DOWN * 2.0))
	var unit := Art.box_mesh(Vector3.ONE)
	var conc := Art.mat("pillar", Color(0.36, 0.35, 0.33), 0.0, 0.9)
	add_child(Art.multimesh(unit, pillars, conc))
	add_child(Art.multimesh(Art.box_mesh(Vector3(half_deck * 2.0 - 1.0, 1.2, 2.0)), caps, conc))


func _ground() -> void:
	var body := StaticBody3D.new()
	var cs := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(6000, 2, 6000)
	cs.shape = box
	cs.position = Vector3(0, GROUND_Y - 1.0, 0)
	body.add_child(cs)
	var mi := MeshInstance3D.new()
	var pm := PlaneMesh.new()
	pm.size = Vector2(6000, 6000)
	mi.mesh = pm
	mi.position = Vector3(0, GROUND_Y, 0)
	mi.material_override = Art.mat("ground", Color(0.05, 0.05, 0.045), 0.0, 1.0)
	body.add_child(mi)
	add_child(body)


## Index of path points in a coarse grid, so scenery can avoid the road.
func _near_road(p: Vector3, clearance: float, grid: Dictionary) -> bool:
	var cx := int(floor(p.x / 40.0))
	var cz := int(floor(p.z / 40.0))
	for dx in range(-2, 3):
		for dz in range(-2, 3):
			var key := Vector2i(cx + dx, cz + dz)
			if grid.has(key):
				for q: Vector3 in grid[key]:
					if Vector2(p.x - q.x, p.z - q.z).length() < clearance:
						return true
	return false


func _road_grid() -> Dictionary:
	var grid := {}
	for i in range(0, points.size(), 2):
		var q := points[i]
		var key := Vector2i(int(floor(q.x / 40.0)), int(floor(q.z / 40.0)))
		if not grid.has(key):
			grid[key] = []
		grid[key].append(q)
	return grid


func _skyline() -> void:
	var grid := _road_grid()
	var blocks: Array[Transform3D] = []
	var trees: Array[Transform3D] = []
	for i in range(0, points.size(), 6):
		for side in [1.0, -1.0]:
			var s: float = side
			var lat := rng.randf_range(30.0, 160.0)
			var p := points[i] + lefts[i] * s * lat
			var w := rng.randf_range(12.0, 38.0)
			var d := rng.randf_range(12.0, 38.0)
			if _near_road(p, maxf(w, d) * 0.75 + 14.0, grid):
				continue
			var h := rng.randf_range(8.0, 26.0) if rng.randf() < 0.6 else rng.randf_range(26.0, 70.0)
			var rot := Basis(Vector3.UP, rng.randf() * PI) * Basis.from_scale(Vector3(w, h, d))
			blocks.append(Transform3D(rot, Vector3(p.x, GROUND_Y + h * 0.5, p.z)))
			if rng.randf() < 0.5:
				var tp := points[i] + lefts[i] * s * rng.randf_range(12.0, 24.0)
				if not _near_road(tp, 9.0, grid):
					var sc := rng.randf_range(3.0, 6.0)
					trees.append(Transform3D(Basis().scaled(Vector3(sc, sc * 0.8, sc)), Vector3(tp.x, GROUND_Y + sc * 0.6, tp.z)))
	add_child(Art.multimesh(Art.box_mesh(Vector3.ONE), blocks, Art.building_material()))
	var crown := SphereMesh.new()
	crown.radial_segments = 8
	crown.rings = 5
	add_child(Art.multimesh(crown, trees, Art.mat("tree", Color(0.07, 0.1, 0.05), 0.0, 1.0)))


func _far_lights() -> void:
	var lights: Array[Transform3D] = []
	var centre := Vector3.ZERO
	for p in points:
		centre += p
	centre /= float(points.size())
	for i in 500:
		var a := rng.randf() * TAU
		var r := rng.randf_range(600.0, 1500.0)
		lights.append(Transform3D(Basis().scaled(Vector3.ONE * rng.randf_range(0.8, 2.5)), centre + Vector3(cos(a) * r, GROUND_Y + rng.randf_range(0.5, 40.0), sin(a) * r)))
	add_child(Art.multimesh(Art.box_mesh(Vector3.ONE), lights, Art.emissive("far_light", Color(1.0, 0.7, 0.35), 5.0)))


func _cranes() -> void:
	var centre := points[points.size() / 2]
	var orange := Art.mat("crane", Color(0.8, 0.32, 0.12), 0.3, 0.6)
	var red := Art.emissive("aviation", Color(1, 0.1, 0.05), 6.0)
	var legs: Array[Transform3D] = []
	var booms: Array[Transform3D] = []
	var beacons: Array[Transform3D] = []
	var a0 := rng.randf() * TAU
	for k in 6:
		var a := a0 + k * 0.09
		var base := centre + Vector3(cos(a), 0, sin(a)) * 520.0
		base.y = GROUND_Y
		var rot := Basis(Vector3.UP, a)
		for lx in [-6.0, 6.0]:
			legs.append(Transform3D(rot * Basis.from_scale(Vector3(1.2, 46, 1.2)), base + rot * Vector3(lx, 23, 0)))
		booms.append(Transform3D(rot * Basis.from_scale(Vector3(2, 2.5, 70)), base + rot * Vector3(0, 46, 14)))
		beacons.append(Transform3D(Basis().scaled(Vector3.ONE * 1.2), base + Vector3.UP * 49))
	add_child(Art.multimesh(Art.box_mesh(Vector3.ONE), legs, orange))
	add_child(Art.multimesh(Art.box_mesh(Vector3.ONE), booms, orange))
	add_child(Art.multimesh(Art.box_mesh(Vector3.ONE), beacons, red))


func _gantries(signs: Variant) -> void:
	var names: Array = signs if signs is Array else []
	if names.is_empty():
		return
	var green := Art.mat("sign_green", Color(0.04, 0.32, 0.16), 0.0, 0.6)
	var steel := Art.mat("gantry", Color(0.72, 0.72, 0.7), 0.6, 0.4)
	var k := 0
	var next := 380.0
	for i in points.size():
		if dists[i] < next or (not closed and dists[i] > total_length - 200.0):
			continue
		next = dists[i] + 820.0
		var f := frame_at(i, 0.0, 0.0)
		for s in [1.0, -1.0]:
			var post := MeshInstance3D.new()
			post.mesh = Art.box_mesh(Vector3(0.35, 7.0, 0.35))
			post.material_override = steel
			post.transform = Transform3D(f.basis, f.origin + f.basis.x * (half_deck + 0.3) * float(s) + Vector3.UP * 3.5)
			add_child(post)
		var beam := MeshInstance3D.new()
		beam.mesh = Art.box_mesh(Vector3(half_deck * 2.0 + 1.0, 0.4, 0.4))
		beam.material_override = steel
		beam.transform = Transform3D(f.basis, f.origin + Vector3.UP * 6.8)
		add_child(beam)
		var panel := MeshInstance3D.new()
		panel.mesh = Art.box_mesh(Vector3(5.5, 2.0, 0.12))
		panel.material_override = green
		panel.transform = Transform3D(f.basis, f.origin + f.basis.x * 2.0 + Vector3.UP * 5.6 - f.basis.z * 0.25)
		add_child(panel)
		var label := Label3D.new()
		label.text = String(names[k % names.size()])
		label.font_size = 96
		label.pixel_size = 0.006
		label.modulate = Color(0.95, 0.97, 0.95)
		label.outline_size = 0
		label.transform = Transform3D(f.basis * Basis(Vector3.UP, PI), f.origin + f.basis.x * 2.0 + Vector3.UP * 5.6 - f.basis.z * 0.33)
		add_child(label)
		k += 1


func _start_line(enabled: bool, start_index: int) -> void:
	if not enabled:
		return
	var img := Image.create(16, 2, false, Image.FORMAT_RGB8)
	for x in 16:
		for y in 2:
			img.set_pixel(x, y, Color.WHITE if (x + y) % 2 == 0 else Color(0.05, 0.05, 0.05))
	var m := StandardMaterial3D.new()
	m.albedo_texture = ImageTexture.create_from_image(img)
	m.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
	m.roughness = 0.7
	var f := frame_at(start_index, 0.0, 0.03)
	var mi := MeshInstance3D.new()
	var pm := PlaneMesh.new()
	pm.size = Vector2(road_width, 1.2)
	mi.mesh = pm
	mi.material_override = m
	mi.transform = f
	add_child(mi)
	if not closed:
		var f2 := frame_at(points.size() - 4, 0.0, 0.03)
		var mi2 := mi.duplicate() as MeshInstance3D
		mi2.transform = f2
		add_child(mi2)
