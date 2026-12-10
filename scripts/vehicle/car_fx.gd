class_name CarFx
extends Node3D
## Particle effects that show what the car is going through:
## - steam from the grille when the radiator is damaged or the coolant is boiling
## - blue-grey oil smoke from the exhaust on worn pistons/rings, black smoke when the engine dies
## - tyre smoke from the driven wheels when they spin or lock
## CPU particles so it behaves the same on the Mobile renderer and on iPhone.

var car: CarController
var steam: CPUParticles3D
var exhaust: CPUParticles3D
var bay_smoke: CPUParticles3D
var tyre: Array[CPUParticles3D] = []
var _tyre_wheels: Array[VehicleWheel3D] = []


static func attach(c: CarController, wheels: Array[VehicleWheel3D]) -> CarFx:
	var fx := CarFx.new()
	fx.name = "CarFx"
	fx.car = c
	c.add_child(fx)
	var bp: Dictionary = c.spec.build.def.get("body", {})
	var L := float(bp.get("L", 2.22))
	fx.steam = fx._emitter(Color(0.92, 0.94, 0.96, 0.5), 0.5, 1.6, Vector3(0, 0.62, L - 0.15), Vector3(0, 1.6, 0.4), 40)
	fx.exhaust = fx._emitter(Color(0.45, 0.5, 0.62, 0.3), 0.35, 1.5, Vector3(-0.37, 0.24, -L - 0.12), Vector3(0, 0.3, -1.5), 40)
	fx.bay_smoke = fx._emitter(Color(0.08, 0.08, 0.08, 0.7), 0.6, 2.4, Vector3(0, 0.7, L - 0.7), Vector3(0, 2.2, 0), 50)
	for w in wheels:
		if not w.use_as_traction and w.use_as_steering:
			continue
		var p := fx._emitter(Color(0.85, 0.85, 0.85, 0.45), 0.5, 1.8, Vector3(w.position.x, 0.1, w.position.z), Vector3(0, 0.6, 0), 60)
		p.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
		p.emission_box_extents = Vector3(0.1, 0.05, 0.2)
		fx.tyre.append(p)
		fx._tyre_wheels.append(w)
	return fx


func _emitter(col: Color, size: float, life: float, pos: Vector3, vel: Vector3, amount: int) -> CPUParticles3D:
	var p := CPUParticles3D.new()
	p.emitting = false
	p.amount = amount
	p.lifetime = life
	p.local_coords = false
	p.position = pos
	var q := QuadMesh.new()
	q.size = Vector2(size, size)
	var m := StandardMaterial3D.new()
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	m.vertex_color_use_as_albedo = true
	m.albedo_texture = _puff_texture()
	m.disable_receive_shadows = true
	q.material = m
	p.mesh = q
	p.direction = vel.normalized() if vel.length() > 0.0 else Vector3.UP
	p.spread = 25.0
	p.initial_velocity_min = vel.length() * 0.6
	p.initial_velocity_max = vel.length() * 1.2
	p.gravity = Vector3(0, 0.6, 0)
	p.damping_min = 0.8
	p.damping_max = 1.6
	p.scale_amount_min = 0.6
	p.scale_amount_max = 1.0
	var sc := Curve.new()
	sc.add_point(Vector2(0, 0.4))
	sc.add_point(Vector2(1, 2.6))
	p.scale_amount_curve = sc
	var g := Gradient.new()
	g.set_color(0, Color(col.r, col.g, col.b, col.a))
	g.set_color(1, Color(col.r, col.g, col.b, 0.0))
	p.color_ramp = g
	add_child(p)
	return p


static var _puff: Texture2D


static func _puff_texture() -> Texture2D:
	if _puff != null:
		return _puff
	var img := Image.create(32, 32, false, Image.FORMAT_RGBA8)
	for y in 32:
		for x in 32:
			var d := Vector2(x - 15.5, y - 15.5).length() / 15.5
			var a := clampf(1.0 - d, 0.0, 1.0)
			img.set_pixel(x, y, Color(1, 1, 1, a * a))
	_puff = ImageTexture.create_from_image(img)
	return _puff


## 0..1 levels, kept separate from the particle nodes so they can be tested headless.
func levels() -> Dictionary:
	var b := car.spec.build
	var rad := b.condition("radiator") if b.has_part("radiator") else 1.0
	var steam_l := clampf((0.45 - rad) * 2.5, 0.0, 1.0)
	steam_l = maxf(steam_l, clampf((car.coolant_c - 104.0) / 12.0, 0.0, 1.0))
	steam_l = maxf(steam_l, clampf((float(b.dents.get("front", 0.0)) - 0.55) * 2.5, 0.0, 1.0))
	var wear := minf(b.condition("pistons") if b.has_part("pistons") else 1.0, b.condition("head") if b.has_part("head") else 1.0)
	var oil := clampf((0.4 - wear) * 3.0, 0.0, 1.0) * (0.3 + 0.7 * car.throttle)
	var dead := 1.0 if car.engine_dead and b.condition("pistons") < 0.2 else 0.0
	return {"steam": steam_l, "oil_smoke": oil, "engine_fire": dead}


func _process(_delta: float) -> void:
	if car == null or car.spec == null:
		return
	var lv := levels()
	_emit(steam, float(lv["steam"]))
	_emit(exhaust, float(lv["oil_smoke"]))
	_emit(bay_smoke, float(lv["engine_fire"]))
	for i in tyre.size():
		var w := _tyre_wheels[i]
		var slip := 0.0
		if w.is_in_contact():
			slip = clampf((0.6 - w.get_skidinfo()) * 2.0, 0.0, 1.0)
			if car.speed_ms < 1.0 and not car.wheelspin:
				slip = 0.0
		# In the wet every driven wheel throws up spray, more with speed.
		var spray := clampf((absf(car.speed_ms) - 6.0) / 30.0, 0.0, 1.0) * car.wet
		_emit(tyre[i], maxf(slip, spray), Color(1, 1, 1) if slip >= spray else Color(0.42, 0.44, 0.47))
		if slip > 0.0 or spray > 0.0:
			tyre[i].global_position = w.global_position - Vector3(0, w.wheel_radius * 0.8, 0)


func _emit(p: CPUParticles3D, level: float, tint: Color = Color(1, 1, 1)) -> void:
	if p == null:
		return
	p.emitting = level > 0.02
	# Godot 4.3's CPUParticles3D has no amount_ratio; thicker = more opaque puffs instead.
	var m := (p.mesh as QuadMesh).material as StandardMaterial3D
	m.albedo_color = Color(tint.r, tint.g, tint.b, clampf(0.25 + level * 0.75, 0.0, 1.0) * (0.45 if tint.r < 0.9 else 1.0))
