class_name WanganLoop
extends Node3D
## The free-roam expressway: an elevated ~3.5 km loop north of the port, joined to it by a real
## on-ramp that climbs from the port road to deck height and merges through a gap in the barrier.
## It hosts the time trial (start/finish gantry at index 0) and the cruising traffic.

const DECK_Y := 9.0
const RAMP_W := 8.0
const CTRL := [Vector3(-300, 0, 462), Vector3(0, 0, 458), Vector3(300, 0, 462), Vector3(430, 0, 560), Vector3(440, 0, 760),
	Vector3(310, 0, 905), Vector3(70, 0, 940), Vector3(-110, 0, 860), Vector3(-300, 0, 930), Vector3(-440, 0, 790), Vector3(-430, 0, 580)]
## Ramp: from the end of the port's x=150 road, north and up, then a right-hand curve onto the
## loop's south side (which runs +x here, so the loop's left barrier is the south one).
const RAMP_START := Vector3(150, 0, 262)
const RAMP_ARC_R := 70.0

var road: ExpresswayBuilder
var ramp_points := PackedVector3Array()
var merge_x := Vector2(205, 300)
var merge_i := Vector2i.ZERO


func build_loop() -> void:
	var ctrl: Array[Vector3] = []
	for c: Vector3 in CTRL:
		ctrl.append(c + Vector3.UP * DECK_Y)
	var pts := RaceGen._catmull(ctrl, true, 4.0)
	road = ExpresswayBuilder.new()
	road.name = "Wangan"
	add_child(road)
	# Find where the south carriageway passes the merge, to open its barrier there.
	var i0 := -1
	for i in pts.size():
		if pts[i].z < 500.0 and pts[i].x >= merge_x.x:
			i0 = i
			break
	var i1 := i0
	while i1 + 1 < pts.size() and pts[i1 + 1].x <= merge_x.y:
		i1 += 1
	road.build(pts, true, {"seed": 4242, "elevated": true, "ground_y": 0.0, "ground": false, "scenery": false,
		"atmosphere": false, "start_index": 0, "signs": ["WANGAN LOOP", "PORT EXIT", "DAIKOKU JCT"],
		"wall_gaps": [[1.0, i0, i1]]})
	merge_i = Vector2i(i0, i1)
	_build_ramp(road.points, road.lefts, i0, i1, road.half_deck)


## Lane centreline of the ramp: straight north while climbing, a 90° right turn, then a merge
## lane that hugs the expressway's south edge (offset from its own points, so there's no gap).
func _ramp_path(pts: PackedVector3Array, lefts: PackedVector3Array, i0: int, i1: int, half_deck: float) -> PackedVector3Array:
	var out := PackedVector3Array()
	var off := half_deck + RAMP_W * 0.5 - 0.6
	var merge_start := pts[i0] + lefts[i0] * off
	var arc_c := Vector3(RAMP_START.x + RAMP_ARC_R, 0, merge_start.z - RAMP_ARC_R)
	var z := RAMP_START.z
	while z < arc_c.z:
		out.append(Vector3(RAMP_START.x, 0, z))
		z += 4.0
	for k in 28:
		var a := PI - (PI * 0.5) * float(k) / 27.0
		out.append(arc_c + Vector3(cos(a) * RAMP_ARC_R, 0, sin(a) * RAMP_ARC_R))
	# Bridge from the arc's end to the first merge point, then follow the expressway edge.
	var first := out.size()
	for i in range(i0, i1 + 4):
		var p := pts[i] + lefts[i] * off
		if p.x > out[out.size() - 1].x + 1.0:
			out.append(Vector3(p.x, 0, p.z))
	var total := 0.0
	var dist := PackedFloat32Array([0.0])
	for i in range(1, out.size()):
		total += out[i].distance_to(out[i - 1])
		dist.append(total)
	# Climb over the straight and the curve; level (deck height) along the merge.
	var climb_end := dist[first - 1]
	for i in out.size():
		out[i].y = DECK_Y * smoothstep(0.0, climb_end, dist[i])
	return out


func _build_ramp(pts: PackedVector3Array, lp: PackedVector3Array, i0: int, i1: int, half_deck: float) -> void:
	ramp_points = _ramp_path(pts, lp, i0, i1, half_deck)
	var deck := MeshKit.new()
	var wall := MeshKit.new()
	var collide := MeshKit.new()
	var hw := RAMP_W * 0.5
	var n := ramp_points.size()
	var lefts: Array[Vector3] = []
	for i in n:
		var a := ramp_points[maxi(i - 1, 0)]
		var b := ramp_points[mini(i + 1, n - 1)]
		var f := Vector3(b.x - a.x, 0, b.z - a.z).normalized()
		lefts.append(Vector3.UP.cross(f).normalized())
	var dl := 0.0
	for i in n - 1:
		var p0 := ramp_points[i]
		var p1 := ramp_points[i + 1]
		var l0 := lefts[i]
		var l1 := lefts[i + 1]
		var seg := p0.distance_to(p1)
		var up := Vector3.UP
		deck.quad(p0 + l0 * hw, p1 + l1 * hw, p1 - l1 * hw, p0 - l0 * hw, up, up, up, up,
			Vector2(0, dl), Vector2(0, dl + seg), Vector2(1, dl + seg), Vector2(1, dl))
		# Underside so it reads as a structure from below.
		deck.quad(p0 - l0 * hw - up * 0.8, p1 - l1 * hw - up * 0.8, p1 + l1 * hw - up * 0.8, p0 + l0 * hw - up * 0.8, -up, -up, -up, -up)
		collide.quad(p0 + l0 * hw, p1 + l1 * hw, p1 - l1 * hw, p0 - l0 * hw, up, up, up, up)
		for side in [1.0, -1.0]:
			var s: float = side
			# The left (north) barrier stops where the lane opens onto the expressway.
			if s > 0.0 and p0.x > merge_x.x - 2.0 and p0.y > DECK_Y - 0.5:
				continue
			var a0 := p0 + l0 * s * hw
			var a1 := p1 + l1 * s * hw
			var inward0 := -l0 * s
			var inward1 := -l1 * s
			wall.quad(a0 - up * 0.8, a1 - up * 0.8, a1 + up * 0.95, a0 + up * 0.95, inward0, inward1, inward1, inward0)
			collide.quad(a0 - up * 0.5, a1 - up * 0.5, a1 + up * 2.6, a0 + up * 2.6, inward0, inward1, inward1, inward0)
		dl += seg
	# End of the merge lane: a crash barrier across it.
	var e := ramp_points[n - 1]
	var le := lefts[n - 1]
	wall.quad(e - le * hw - Vector3.UP * 0.8, e + le * hw - Vector3.UP * 0.8, e + le * hw + Vector3.UP * 0.95, e - le * hw + Vector3.UP * 0.95, Vector3.LEFT, Vector3.LEFT, Vector3.LEFT, Vector3.LEFT)
	collide.quad(e - le * hw - Vector3.UP, e + le * hw - Vector3.UP, e + le * hw + Vector3.UP * 2.6, e - le * hw + Vector3.UP * 2.6, Vector3.LEFT, Vector3.LEFT, Vector3.LEFT, Vector3.LEFT)
	add_child(deck.instance(Art.road_material(RAMP_W, RAMP_W - 1.0)))
	add_child(wall.instance(Art.concrete()))
	var body := collide.collision_body()
	body.name = "RampCollision"
	add_child(body)
	# Pillars under the raised part.
	var pillars: Array[Transform3D] = []
	for i in range(0, n, 6):
		var p := ramp_points[i]
		if p.y > 2.5:
			pillars.append(Transform3D(Basis.from_scale(Vector3(1.6, p.y - 0.8, 1.6)), Vector3(p.x, (p.y - 0.8) * 0.5, p.z)))
	add_child(Art.multimesh(Art.box_mesh(Vector3.ONE), pillars, Art.mat("pillar", Color(0.36, 0.35, 0.33), 0.0, 0.9)))
	_ramp_lamps(lefts)


var _ramp_heads: Array[Vector3] = []


func lamp_heads() -> Array[Vector3]:
	var out: Array[Vector3] = road.lamp_heads.duplicate()
	out.append_array(_ramp_heads)
	return out


## Lamp posts along the ramp's outer (right) side, standing on the ramp structure.
func _ramp_lamps(lefts: Array[Vector3]) -> void:
	var poles: Array[Transform3D] = []
	var heads: Array[Transform3D] = []
	var acc := 0.0
	for i in range(1, ramp_points.size()):
		acc += ramp_points[i].distance_to(ramp_points[i - 1])
		if acc < 30.0:
			continue
		acc = 0.0
		var base := ramp_points[i] - lefts[i] * (RAMP_W * 0.5 + 0.3)
		poles.append(Transform3D(Basis(), base + Vector3.UP * 4.6))
		var head := base + Vector3.UP * 9.0 + lefts[i] * 2.0
		heads.append(Transform3D(Basis(), head + Vector3.UP * 0.2))
		_ramp_heads.append(head)
	var pole := CylinderMesh.new()
	pole.top_radius = 0.08
	pole.bottom_radius = 0.12
	pole.height = 9.2
	pole.radial_segments = 8
	add_child(Art.multimesh(pole, poles, Art.mat("lamp_pole", Color(0.55, 0.56, 0.55), 0.6, 0.45)))
	add_child(Art.multimesh(Art.box_mesh(Vector3(0.6, 0.18, 1.0)), heads, Art.emissive("lamp_head", Art.SODIUM_HOT, 6.0)))
