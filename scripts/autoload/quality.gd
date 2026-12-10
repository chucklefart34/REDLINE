class_name Quality
extends RefCounted
## Graphics presets and phone-friendly options, applied live.
## - low:    70% render scale, no MSAA, no sun shadows, 3 real lamp lights, thin rain.
## - medium: 85% render scale, 2x MSAA, short sun shadows, 4 lamp lights (phone default).
## - high:   full resolution, 2x MSAA, sun shadows, 6 lamp lights (desktop default).
## Frame cap: 60 by default on phones; "battery saver" caps at 30.

const LEVELS := ["low", "medium", "high"]
const LABELS := {"low": "Low (fastest)", "medium": "Medium", "high": "High"}


static func level() -> String:
	var d := "medium" if OS.has_feature("mobile") else "high"
	var l := String(SaveManager.setting("quality", d))
	return l if l in LEVELS else d


static func render_scale() -> float:
	return {"low": 0.7, "medium": 0.85, "high": 1.0}[level()]


static func lamp_lights() -> int:
	return {"low": 3, "medium": 4, "high": 6}[level()]


static func shadows() -> bool:
	return level() != "low"


static func shadow_distance() -> float:
	return 60.0 if level() == "medium" else 140.0


static func rain_drops() -> int:
	return {"low": 300, "medium": 550, "high": 1100}[level()]


static func fps_cap() -> int:
	if bool(SaveManager.setting("battery_saver", false)):
		return 30
	return 60 if OS.has_feature("mobile") else 0


## Applies the viewport-wide parts (scale, MSAA, frame cap). Scene parts (shadows, lamp lights,
## rain) read the getters above when they're built and when apply_scene() is called.
static func apply(vp: Viewport) -> void:
	vp.scaling_3d_mode = Viewport.SCALING_3D_MODE_BILINEAR
	vp.scaling_3d_scale = render_scale()
	vp.msaa_3d = Viewport.MSAA_DISABLED if level() == "low" else Viewport.MSAA_2X
	Engine.max_fps = fps_cap()
	apply_scene(vp.get_tree())


static func apply_scene(tree: SceneTree) -> void:
	if tree == null:
		return
	for a in tree.get_nodes_in_group("atmosphere"):
		(a as Atmosphere).apply((a as Atmosphere).time)
	for p in tree.get_nodes_in_group("lamp_pool"):
		(p as LampLightPool).set_pool_size(lamp_lights())


## Short haptic tick for touch players (impacts, shifts). Strength 0..1.
static func haptic(strength: float) -> void:
	if not OS.has_feature("mobile") or not bool(SaveManager.setting("haptics", true)):
		return
	Input.vibrate_handheld(int(lerpf(15.0, 90.0, clampf(strength, 0.0, 1.0))), clampf(strength, 0.1, 1.0))
