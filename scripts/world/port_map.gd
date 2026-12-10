class_name PortMap
extends Node3D
## Free-roam map: a night-time port district. Flat ground everywhere (drive anywhere), a road grid
## lined with sodium lamps, container yards, gantry cranes along the quay, warehouses, a parking
## structure and a perimeter fence. ~900 x 700 m.

const HALF_X := 450.0
const HALF_Z := 350.0
const ROAD_W := 14.0

var spawn := Transform3D(Basis(Vector3.UP, PI / 2.0), Vector3(-100, 0.7, 0))
var lamp_heads: Array[Vector3] = []
var rng := RandomNumberGenerator.new()
var _collide := MeshKit.new()


func _ready() -> void:
	rng.seed = 1987
	add_child(Art.night_environment())
	_ground()
	var xs := [-HALF_X + 30.0, -150.0, 150.0, HALF_X - 30.0]
	var zs := [-HALF_Z + 30.0, 0.0, HALF_Z - 80.0]
	for x in xs:
		_road(Vector3(float(x), 0, -HALF_Z + 30.0), Vector3(float(x), 0, HALF_Z - 80.0))
	for z in zs:
		_road(Vector3(-HALF_X + 30.0, 0, float(z)), Vector3(HALF_X - 30.0, 0, float(z)))
	_containers()
	_warehouses()
	_parking_structure(Vector3(260, 0, -180))
	_quay()
	_perimeter()
	_skyline()
	_build_lamps()
	var body := _collide.collision_body()
	body.name = "Obstacles"
	add_child(body)
	var pool := LampLightPool.new()
	pool.lamps = lamp_heads
	add_child(pool)


func _ground() -> void:
	var body := StaticBody3D.new()
	var cs := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(HALF_X * 2.0 + 200.0, 2, HALF_Z * 2.0 + 200.0)
	cs.shape = box
	cs.position = Vector3(0, -1, 0)
	body.add_child(cs)
	var mi := MeshInstance3D.new()
	var pm := PlaneMesh.new()
	pm.size = Vector2(HALF_X * 2.0 + 200.0, HALF_Z * 2.0 + 200.0)
	mi.mesh = pm
	var m := StandardMaterial3D.new()
	m.albedo_color = Color(0.34, 0.33, 0.31)
	m.albedo_texture = Art.noise_texture()
	m.uv1_triplanar = true
	m.uv1_scale = Vector3(0.05, 0.05, 0.05)
	m.roughness = 0.9
	mi.material_override = m
	body.add_child(mi)
	add_child(body)


func _road(a: Vector3, b: Vector3) -> void:
	var kit := MeshKit.new()
	var dir := (b - a).normalized()
	var left := Vector3.UP.cross(dir).normalized()
	var length := a.distance_to(b)
	var y := Vector3.UP * 0.02
	kit.quad(a + left * ROAD_W * 0.5 + y, b + left * ROAD_W * 0.5 + y, b - left * ROAD_W * 0.5 + y, a - left * ROAD_W * 0.5 + y,
		Vector3.UP, Vector3.UP, Vector3.UP, Vector3.UP, Vector2(0, 0), Vector2(0, length), Vector2(1, length), Vector2(1, 0))
	add_child(kit.instance(Art.road_material(ROAD_W, ROAD_W - 1.0)))
	# Lamps both sides, staggered.
	var d := 15.0
	var side := 1.0
	while d < length:
		side = -side
		var base := a + dir * d + left * side * (ROAD_W * 0.5 + 1.0)
		lamp_heads.append(base + Vector3.UP * 9.0 - left * side * 2.4)
		d += 34.0


func _build_lamps() -> void:
	var poles: Array[Transform3D] = []
	var heads: Array[Transform3D] = []
	var pools: Array[Transform3D] = []
	for h in lamp_heads:
		poles.append(Transform3D(Basis(), Vector3(h.x, 4.6, h.z)))
		heads.append(Transform3D(Basis(), h + Vector3.UP * 0.2))
		pools.append(Transform3D(Basis().scaled(Vector3(16, 1, 16)), Vector3(h.x, 0.04, h.z)))
	var pole := CylinderMesh.new()
	pole.top_radius = 0.08
	pole.bottom_radius = 0.12
	pole.height = 9.2
	pole.radial_segments = 8
	add_child(Art.multimesh(pole, poles, Art.mat("lamp_pole", Color(0.55, 0.56, 0.55), 0.6, 0.45)))
	add_child(Art.multimesh(Art.box_mesh(Vector3(0.6, 0.18, 1.0)), heads, Art.emissive("lamp_head", Art.SODIUM_HOT, 6.0)))
	var plane := PlaneMesh.new()
	plane.size = Vector2(1, 1)
	add_child(Art.multimesh(plane, pools, Art.light_pool_material()))


func _box_collider(center: Vector3, size: Vector3, yaw: float = 0.0) -> void:
	var b := Basis(Vector3.UP, yaw)
	var hx := b.x * size.x * 0.5
	var hz := b.z * size.z * 0.5
	var y0 := Vector3(0, center.y - size.y * 0.5, 0)
	var y1 := Vector3(0, center.y + size.y * 0.5, 0)
	var c := Vector3(center.x, 0, center.z)
	var corners := [c + hx + hz, c - hx + hz, c - hx - hz, c + hx - hz]
	for i in 4:
		var p0: Vector3 = corners[i]
		var p1: Vector3 = corners[(i + 1) % 4]
		var n := (p0 + p1) * 0.5 - c
		n = n.normalized()
		_collide.quad(p0 + y0, p1 + y0, p1 + y1, p0 + y1, n, n, n, n)


func _containers() -> void:
	var colors := [Color(0.62, 0.13, 0.1), Color(0.12, 0.25, 0.5), Color(0.75, 0.42, 0.1), Color(0.15, 0.38, 0.25), Color(0.5, 0.5, 0.5), Color(0.68, 0.6, 0.15)]
	var xf: Array[Transform3D] = []
	var cols: Array[Color] = []
	# Yards: blocks between roads, rows of stacks with lanes you can drift through.
	var yards := [Rect2(-410, -310, 230, 280), Rect2(-120, -310, 240, 280), Rect2(180, 30, 230, 200), Rect2(-410, 30, 230, 200)]
	for y: Rect2 in yards:
		var z := y.position.y + 12.0
		while z < y.end.y - 12.0:
			var x := y.position.x + 14.0
			while x < y.end.x - 14.0:
				if rng.randf() < 0.78:
					var height := rng.randi_range(1, 4)
					for k in height:
						xf.append(Transform3D(Basis(), Vector3(x, 1.3 + k * 2.6, z)))
						cols.append(colors[rng.randi() % colors.size()])
					_box_collider(Vector3(x, height * 1.3, z), Vector3(12.2, height * 2.6, 2.5))
				x += 13.5
			z += 3.0 if rng.randf() < 0.75 else 14.0
	var m := StandardMaterial3D.new()
	m.vertex_color_use_as_albedo = true
	m.albedo_texture = _corrugated()
	m.roughness = 0.75
	m.metallic = 0.3
	add_child(Art.multimesh(Art.box_mesh(Vector3(12.2, 2.6, 2.45)), xf, m, cols))


func _corrugated() -> ImageTexture:
	var img := Image.create(64, 8, false, Image.FORMAT_RGB8)
	for x in 64:
		var v := 0.75 + 0.25 * sin(float(x) / 64.0 * TAU * 16.0)
		for y in 8:
			img.set_pixel(x, y, Color(v, v, v))
	img.generate_mipmaps()
	return ImageTexture.create_from_image(img)


func _warehouses() -> void:
	var xf: Array[Transform3D] = []
	for i in 5:
		var c := Vector3(-330.0 + i * 120.0, 0, HALF_Z - 40.0)
		var size := Vector3(rng.randf_range(70, 100), rng.randf_range(10, 16), 40)
		if absf(c.x + 150.0) < 60.0 or absf(c.x - 150.0) < 60.0:
			continue
		xf.append(Transform3D(Basis().scaled(size), c + Vector3.UP * size.y * 0.5))
		_box_collider(c + Vector3.UP * size.y * 0.5, size)
	add_child(Art.multimesh(Art.box_mesh(Vector3.ONE), xf, Art.building_material()))


func _parking_structure(c: Vector3) -> void:
	var slab := Art.mat("ps_slab", Color(0.62, 0.62, 0.64), 0.0, 0.85)
	var slabs: Array[Transform3D] = []
	var cols: Array[Transform3D] = []
	var size := Vector2(120, 70)
	for level in 5:
		var y := 3.2 * level + 0.3
		if level > 0:
			slabs.append(Transform3D(Basis().scaled(Vector3(size.x, 0.4, size.y)), c + Vector3(0, y, 0)))
			# Parapet walls
			slabs.append(Transform3D(Basis().scaled(Vector3(size.x, 1.1, 0.3)), c + Vector3(0, y + 0.75, size.y * 0.5)))
			slabs.append(Transform3D(Basis().scaled(Vector3(size.x, 1.1, 0.3)), c + Vector3(0, y + 0.75, -size.y * 0.5)))
			slabs.append(Transform3D(Basis().scaled(Vector3(0.3, 1.1, size.y)), c + Vector3(size.x * 0.5, y + 0.75, 0)))
	for ix in 7:
		for iz in 4:
			var p := c + Vector3(-size.x * 0.5 + ix * size.x / 6.0, 6.5, -size.y * 0.5 + iz * size.y / 3.0)
			cols.append(Transform3D(Basis().scaled(Vector3(0.8, 13.0, 0.8)), p))
	add_child(Art.multimesh(Art.box_mesh(Vector3.ONE), slabs, slab))
	add_child(Art.multimesh(Art.box_mesh(Vector3.ONE), cols, slab))
	_box_collider(c + Vector3.UP * 7.0, Vector3(size.x, 14.0, size.y))
	var l := OmniLight3D.new()
	l.light_color = Color(0.75, 0.9, 1.0)
	l.light_energy = 1.5
	l.omni_range = 50.0
	l.position = c + Vector3(0, 4.0, 0)
	add_child(l)


func _quay() -> void:
	var water := MeshInstance3D.new()
	var pm := PlaneMesh.new()
	pm.size = Vector2(3000, 1200)
	water.mesh = pm
	var wm := StandardMaterial3D.new()
	wm.albedo_color = Color(0.01, 0.02, 0.025)
	wm.metallic = 0.6
	wm.roughness = 0.08
	water.material_override = wm
	water.position = Vector3(0, -3.0, -HALF_Z - 600.0)
	add_child(water)
	# Gantry cranes on the quay edge.
	var orange := Art.mat("crane", Color(0.8, 0.32, 0.12), 0.3, 0.6)
	var legs: Array[Transform3D] = []
	var beams: Array[Transform3D] = []
	var beacons: Array[Transform3D] = []
	for i in 7:
		var x := -360.0 + i * 120.0
		var z := -HALF_Z + 8.0
		for lx in [-9.0, 9.0]:
			for lz in [-6.0, 6.0]:
				legs.append(Transform3D(Basis().scaled(Vector3(1.4, 44, 1.4)), Vector3(x + float(lx), 22, z + float(lz))))
				_box_collider(Vector3(x + float(lx), 22, z + float(lz)), Vector3(1.4, 44, 1.4))
		beams.append(Transform3D(Basis().scaled(Vector3(22, 3, 3)), Vector3(x, 44, z)))
		beams.append(Transform3D(Basis().scaled(Vector3(3, 3, 90)), Vector3(x, 46, z - 30)))
		beacons.append(Transform3D(Basis().scaled(Vector3.ONE * 1.3), Vector3(x, 48.5, z)))
	add_child(Art.multimesh(Art.box_mesh(Vector3.ONE), legs, orange))
	add_child(Art.multimesh(Art.box_mesh(Vector3.ONE), beams, orange))
	add_child(Art.multimesh(Art.box_mesh(Vector3.ONE), beacons, Art.emissive("aviation", Color(1, 0.1, 0.05), 6.0)))


func _perimeter() -> void:
	var wall := Art.concrete()
	var segs := [[Vector3(-HALF_X, 0, -HALF_Z), Vector3(HALF_X, 0, -HALF_Z)], [Vector3(HALF_X, 0, -HALF_Z), Vector3(HALF_X, 0, HALF_Z)],
		[Vector3(HALF_X, 0, HALF_Z), Vector3(-HALF_X, 0, HALF_Z)], [Vector3(-HALF_X, 0, HALF_Z), Vector3(-HALF_X, 0, -HALF_Z)]]
	var fence := MeshKit.new()
	for sgm: Array in segs:
		var a: Vector3 = sgm[0]
		var b: Vector3 = sgm[1]
		var mid := (a + b) * 0.5
		var seg_len := a.distance_to(b)
		var yaw := atan2(b.x - a.x, b.z - a.z)
		var mi := MeshInstance3D.new()
		mi.mesh = Art.box_mesh(Vector3(0.5, 1.0, seg_len))
		mi.material_override = wall
		mi.transform = Transform3D(Basis(Vector3.UP, yaw), mid + Vector3.UP * 0.5)
		add_child(mi)
		_box_collider(mid + Vector3.UP * 1.5, Vector3(0.5, 3.0, seg_len), yaw)
		var inward := -mid.normalized()
		fence.quad(a + Vector3.UP, b + Vector3.UP, b + Vector3.UP * 3.0, a + Vector3.UP * 3.0, inward, inward, inward, inward,
			Vector2(0, 6.5), Vector2(seg_len / 0.3, 6.5), Vector2(seg_len / 0.3, 0), Vector2(0, 0))
	add_child(fence.instance(Art.fence_material()))


func _skyline() -> void:
	var xf: Array[Transform3D] = []
	for i in 160:
		var a := rng.randf() * TAU
		var r := rng.randf_range(560.0, 1100.0)
		var p := Vector3(cos(a) * r, 0, sin(a) * r)
		if p.z < -HALF_Z - 80.0:
			continue   # that's the sea
		var h := rng.randf_range(12.0, 90.0)
		var w := rng.randf_range(15.0, 45.0)
		xf.append(Transform3D(Basis(Vector3.UP, rng.randf() * PI) * Basis.from_scale(Vector3(w, h, w)), p + Vector3.UP * h * 0.5))
	add_child(Art.multimesh(Art.box_mesh(Vector3.ONE), xf, Art.building_material()))
