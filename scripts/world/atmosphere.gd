class_name Atmosphere
extends Node3D
## Sky, sun, fog and city lights for one time of day. Same streets, three moods:
## - night: the reference look. Black sky, sodium haze, lit windows.
## - dusk:  low orange sun under a violet sky, street lamps just on, offices still lit.
## - dawn:  pale blue morning mist, cool light, lamps fading, a cold track.
## Everything shared (lamp heads, the building shader, the light pool) is updated in place, so
## the time can change live (free-roam pause menu).

const TIMES := ["night", "dusk", "dawn"]
const LABELS := {"night": "Night", "dusk": "Dusk", "dawn": "Dawn"}
## Ambient air temperature: tyres, brakes and the radiator all start from here.
const AMBIENT_C := {"night": 22.0, "dusk": 28.0, "dawn": 13.0}

## The time the next world build uses (set by race/free-roam sessions before building).
static var current := "night"
## Weather for the next world build: "dry" or "rain".
static var weather := "dry"
const WEATHER_LABELS := {"dry": "Dry", "rain": "Rain"}

var raining := false
var rain: CPUParticles3D

var time := "night"
var env_node: WorldEnvironment
var sun: DirectionalLight3D
var pool: LampLightPool


static func create(t: String) -> Atmosphere:
	var a := Atmosphere.new()
	a.name = "Atmosphere"
	a.env_node = Art.night_environment()
	a.add_child(a.env_node)
	a.sun = DirectionalLight3D.new()
	a.sun.name = "Sun"
	a.sun.shadow_enabled = true
	a.sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS
	a.sun.directional_shadow_max_distance = Quality.shadow_distance()
	a.add_child(a.sun)
	a.add_to_group("atmosphere")
	a.apply(t)
	a.set_rain(weather == "rain")
	return a


## Grip multiplier for a tyre on the current surface (1.0 in the dry). Street tyres have siping
## and cope; sport tyres less so; R-compounds are nearly slicks. Worn tread is worse, and above
## ~100 km/h a shallow tread starts to aquaplane through standing water.
static func wet_grip(temp_opt: float, wet_stat: float, tread: float, speed_ms: float, wet: float) -> float:
	if wet <= 0.0:
		return 1.0
	var base := wet_stat if wet_stat > 0.0 else clampf(0.78 - (temp_opt - 70.0) * 0.0105, 0.5, 0.85)
	base *= lerpf(0.72, 1.0, clampf(tread, 0.0, 1.0))
	var aqua := clampf((speed_ms - 28.0) / 25.0, 0.0, 1.0) * (1.25 - clampf(tread, 0.0, 1.0)) * 0.3
	return lerpf(1.0, base * (1.0 - aqua), wet)


static func random_weather(rng: RandomNumberGenerator) -> String:
	return "rain" if rng.randf() < 0.25 else "dry"


static func current_wet() -> float:
	return 1.0 if weather == "rain" else 0.0


## Overcast and pouring: greyer sky, thicker haze, a dimmer sun, a soaked road, rain streaks
## around the camera. Call after apply() (apply re-runs it).
func set_rain(on: bool) -> void:
	raining = on
	weather = "rain" if on else "dry"
	apply(time)


func _apply_rain() -> void:
	var env := env_node.environment
	var sm := env.sky.sky_material as ProceduralSkyMaterial
	Art.set_road_wet(1.0 if raining else 0.35)
	if raining:
		var grey := Color(0.16, 0.17, 0.19) if time != "night" else Color(0.03, 0.03, 0.03)
		sm.sky_top_color = sm.sky_top_color.lerp(grey, 0.7)
		sm.sky_horizon_color = sm.sky_horizon_color.lerp(grey * 1.6, 0.65)
		env.fog_density *= 1.7
		env.fog_light_color = env.fog_light_color.lerp(Color(0.3, 0.31, 0.33), 0.4)
		env.ambient_light_energy *= 0.85
		sun.light_energy *= 0.25
		sun.shadow_enabled = false
		if rain != null and rain.amount != Quality.rain_drops():
			rain.queue_free()
			rain = null
		if rain == null:
			rain = _make_rain()
			add_child(rain)
		rain.emitting = true
	else:
		sun.shadow_enabled = Quality.shadows()
		sun.directional_shadow_max_distance = Quality.shadow_distance()
		if rain != null:
			rain.emitting = false


func _make_rain() -> CPUParticles3D:
	var p := CPUParticles3D.new()
	p.name = "Rain"
	p.amount = Quality.rain_drops()
	p.lifetime = 0.9
	p.preprocess = 1.0
	p.local_coords = false
	p.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	p.emission_box_extents = Vector3(22, 1, 22)
	p.direction = Vector3(0.08, -1, 0.05)
	p.spread = 2.0
	p.gravity = Vector3(0, -9.8, 0)
	p.initial_velocity_min = 16.0
	p.initial_velocity_max = 20.0
	var q := QuadMesh.new()
	q.size = Vector2(0.012, 0.55)
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.billboard_mode = BaseMaterial3D.BILLBOARD_FIXED_Y
	m.albedo_color = Color(0.75, 0.78, 0.82, 0.35)
	q.material = m
	p.mesh = q
	return p


func _process(_delta: float) -> void:
	if rain == null or not raining:
		return
	var cam := get_viewport().get_camera_3d()
	if cam != null:
		rain.global_position = cam.global_position - cam.global_transform.basis.z * 8.0 + Vector3.UP * 14.0


static func ambient_for(t: String) -> float:
	return float(AMBIENT_C.get(t, 22.0))


static func random_time(rng: RandomNumberGenerator) -> String:
	var r := rng.randf()
	return "night" if r < 0.5 else ("dusk" if r < 0.75 else "dawn")


func apply(t: String) -> void:
	time = t if t in TIMES else "night"
	var env := env_node.environment
	var sm := env.sky.sky_material as ProceduralSkyMaterial
	var bm := Art.building_material()
	var lamp_head := Art.emissive("lamp_head", Art.SODIUM_HOT, 6.0)
	var lamp_k := 1.0
	match time:
		"dusk":
			sm.sky_top_color = Color(0.09, 0.09, 0.2)
			sm.sky_horizon_color = Color(0.85, 0.42, 0.2)
			sm.sky_curve = 0.12
			sm.ground_horizon_color = Color(0.45, 0.25, 0.14)
			sm.ground_bottom_color = Color(0.04, 0.035, 0.04)
			sm.sun_angle_max = 18.0
			sm.sun_curve = 0.08
			env.ambient_light_color = Color(0.42, 0.36, 0.42)
			env.ambient_light_energy = 0.85
			env.fog_light_color = Color(0.46, 0.32, 0.26)
			env.fog_density = 0.0024
			env.fog_sky_affect = 0.25
			env.tonemap_exposure = 1.05
			sun.visible = true
			sun.light_color = Color(1.0, 0.52, 0.26)
			sun.light_energy = 1.1
			sun.rotation = Vector3(deg_to_rad(-5.0), deg_to_rad(-60.0), 0)
			lamp_k = 0.75
			bm.set_shader_parameter("lit_ratio", 0.34)
			bm.set_shader_parameter("glow", 1.6)
			bm.set_shader_parameter("wall_color", Color(0.22, 0.2, 0.22))
		"dawn":
			sm.sky_top_color = Color(0.24, 0.34, 0.52)
			sm.sky_horizon_color = Color(0.8, 0.72, 0.66)
			sm.sky_curve = 0.15
			sm.ground_horizon_color = Color(0.5, 0.5, 0.52)
			sm.ground_bottom_color = Color(0.08, 0.08, 0.09)
			sm.sun_angle_max = 12.0
			sm.sun_curve = 0.1
			env.ambient_light_color = Color(0.56, 0.6, 0.7)
			env.ambient_light_energy = 1.0
			env.fog_light_color = Color(0.55, 0.6, 0.68)
			env.fog_density = 0.0038
			env.fog_sky_affect = 0.4
			env.tonemap_exposure = 0.92
			sun.visible = true
			sun.light_color = Color(1.0, 0.8, 0.62)
			sun.light_energy = 0.9
			sun.rotation = Vector3(deg_to_rad(-8.0), deg_to_rad(110.0), 0)
			lamp_k = 0.35
			bm.set_shader_parameter("lit_ratio", 0.1)
			bm.set_shader_parameter("glow", 1.0)
			bm.set_shader_parameter("wall_color", Color(0.3, 0.31, 0.34))
		_:
			sm.sky_top_color = Color(0.015, 0.016, 0.012)
			sm.sky_horizon_color = Color(0.07, 0.055, 0.025)
			sm.sky_curve = 0.06
			sm.ground_horizon_color = Color(0.09, 0.075, 0.035)
			sm.ground_bottom_color = Color(0.01, 0.01, 0.01)
			sm.sun_angle_max = 0.0
			env.ambient_light_color = Color(0.32, 0.25, 0.16)
			env.ambient_light_energy = 0.75
			env.fog_light_color = Color(0.26, 0.17, 0.07)
			env.fog_density = 0.0045
			env.fog_sky_affect = 0.18
			env.tonemap_exposure = 1.25
			sun.visible = false
			bm.set_shader_parameter("lit_ratio", 0.28)
			bm.set_shader_parameter("glow", 2.2)
			bm.set_shader_parameter("wall_color", Color(0.09, 0.1, 0.12))
	if raining and time != "night":
		lamp_k = maxf(lamp_k, 0.8)       # gloomy enough that the lamps stay on
	lamp_head.emission_energy_multiplier = 6.0 * lamp_k
	if pool != null:
		pool.set_energy(lamp_k)
	_apply_rain()
