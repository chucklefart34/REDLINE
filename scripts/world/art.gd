class_name Art
extends RefCounted
## Shared art kit for the night look in the reference shots: sodium-orange street lights in a
## warm haze, pale concrete barriers, chain-link fences, dark sky, glowing windows.
## Everything is generated in code, so there are no external textures to manage or export.

const SODIUM := Color(1.0, 0.6, 0.24)
const SODIUM_HOT := Color(1.0, 0.78, 0.45)
const HAZE := Color(0.16, 0.12, 0.06)
const CONCRETE := Color(0.5, 0.49, 0.46)

static var _cache: Dictionary = {}


static func night_environment() -> WorldEnvironment:
	var env := Environment.new()
	env.background_mode = Environment.BG_SKY
	var sky := Sky.new()
	var sm := ProceduralSkyMaterial.new()
	sm.sky_top_color = Color(0.015, 0.016, 0.012)
	sm.sky_horizon_color = Color(0.07, 0.055, 0.025)
	sm.sky_curve = 0.06
	sm.ground_bottom_color = Color(0.01, 0.01, 0.01)
	sm.ground_horizon_color = Color(0.09, 0.075, 0.035)
	sm.sun_angle_max = 0.0
	sky.sky_material = sm
	env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.32, 0.25, 0.16)
	env.ambient_light_energy = 0.75
	env.reflected_light_source = Environment.REFLECTION_SOURCE_SKY
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	env.tonemap_exposure = 1.25
	env.tonemap_white = 6.0
	env.glow_enabled = true
	env.glow_intensity = 0.9
	env.glow_strength = 1.0
	env.glow_bloom = 0.08
	env.glow_hdr_threshold = 0.9
	env.glow_blend_mode = Environment.GLOW_BLEND_MODE_ADDITIVE
	env.fog_enabled = true
	env.fog_light_color = Color(0.26, 0.17, 0.07)
	env.fog_light_energy = 1.0
	env.fog_density = 0.0045
	env.fog_sky_affect = 0.18
	env.adjustment_enabled = true
	env.adjustment_contrast = 1.12
	env.adjustment_saturation = 0.92
	var we := WorldEnvironment.new()
	we.environment = env
	return we


static func noise_texture() -> NoiseTexture2D:
	if _cache.has("noise"):
		return _cache["noise"]
	var n := FastNoiseLite.new()
	n.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	n.frequency = 0.06
	n.fractal_octaves = 4
	var t := NoiseTexture2D.new()
	t.width = 256
	t.height = 256
	t.seamless = true
	t.generate_mipmaps = true
	t.noise = n
	_cache["noise"] = t
	return t


static func road_material(deck_width: float, road_width: float) -> ShaderMaterial:
	var key := "road_%d_%d" % [int(deck_width * 10), int(road_width * 10)]
	if _cache.has(key):
		return _cache[key]
	var m := ShaderMaterial.new()
	m.shader = load("res://shaders/road.gdshader")
	m.set_shader_parameter("noise_tex", noise_texture())
	m.set_shader_parameter("deck_width", deck_width)
	m.set_shader_parameter("road_width", road_width)
	_cache[key] = m
	return m


## Soaks (1.0) or dries (0.35 = night damp) every road material that's been made.
static func set_road_wet(w: float) -> void:
	for k: String in _cache.keys():
		if k.begins_with("road_"):
			(_cache[k] as ShaderMaterial).set_shader_parameter("wet", w)


static func building_material() -> ShaderMaterial:
	if _cache.has("building"):
		return _cache["building"]
	var m := ShaderMaterial.new()
	m.shader = load("res://shaders/building.gdshader")
	_cache["building"] = m
	return m


static func concrete() -> StandardMaterial3D:
	return _std("concrete", CONCRETE, 0.0, 0.85, noise_texture())


static func mat(key: String, c: Color, metal: float = 0.0, rough: float = 0.8) -> StandardMaterial3D:
	return _std(key, c, metal, rough, null)


static func emissive(key: String, c: Color, energy: float) -> StandardMaterial3D:
	if _cache.has(key):
		return _cache[key]
	var m := StandardMaterial3D.new()
	m.albedo_color = c
	m.emission_enabled = true
	m.emission = c
	m.emission_energy_multiplier = energy
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_cache[key] = m
	return m


static func _std(key: String, c: Color, metal: float, rough: float, tex: Texture2D) -> StandardMaterial3D:
	if _cache.has(key):
		return _cache[key]
	var m := StandardMaterial3D.new()
	m.albedo_color = c
	m.metallic = metal
	m.roughness = rough
	if tex != null:
		m.albedo_texture = tex
		m.uv1_triplanar = true
		m.uv1_scale = Vector3(0.6, 0.6, 0.6)
	_cache[key] = m
	return m


## Chain-link fence: diamond wire pattern with alpha cut-out.
static func fence_material() -> StandardMaterial3D:
	if _cache.has("fence"):
		return _cache["fence"]
	var size := 64
	var img := Image.create(size, size, false, Image.FORMAT_RGBA8)
	img.fill(Color(0, 0, 0, 0))
	for y in size:
		for x in size:
			var a := absf(float((x + y) % 32) - 16.0)
			var b := absf(float((x - y + 64) % 32) - 16.0)
			if a > 14.6 or b > 14.6:
				img.set_pixel(x, y, Color(0.62, 0.64, 0.62, 1.0))
	img.generate_mipmaps()
	var m := StandardMaterial3D.new()
	m.albedo_texture = ImageTexture.create_from_image(img)
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR
	m.alpha_scissor_threshold = 0.4
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	m.metallic = 0.6
	m.roughness = 0.5
	_cache["fence"] = m
	return m


## Soft orange pool of light painted onto the road under each street lamp (cheap fake lighting).
static func light_pool_material() -> StandardMaterial3D:
	if _cache.has("pool"):
		return _cache["pool"]
	var g := Gradient.new()
	g.set_color(0, Color(SODIUM.r, SODIUM.g, SODIUM.b, 0.62))
	g.set_color(1, Color(SODIUM.r, SODIUM.g, SODIUM.b, 0.0))
	var gt := GradientTexture2D.new()
	gt.gradient = g
	gt.fill = GradientTexture2D.FILL_RADIAL
	gt.fill_from = Vector2(0.5, 0.5)
	gt.fill_to = Vector2(1.0, 0.5)
	gt.width = 128
	gt.height = 128
	var m := StandardMaterial3D.new()
	m.albedo_texture = gt
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.no_depth_test = false
	m.disable_receive_shadows = true
	_cache["pool"] = m
	return m


static func multimesh(mesh: Mesh, transforms: Array[Transform3D], material: Material, colors: Array[Color] = []) -> MultiMeshInstance3D:
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = not colors.is_empty()
	mm.mesh = mesh
	mm.instance_count = transforms.size()
	for i in transforms.size():
		mm.set_instance_transform(i, transforms[i])
		if mm.use_colors:
			mm.set_instance_color(i, colors[i])
	var mmi := MultiMeshInstance3D.new()
	mmi.multimesh = mm
	mmi.material_override = material
	mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return mmi


static func box_mesh(size: Vector3) -> BoxMesh:
	var b := BoxMesh.new()
	b.size = size
	return b
