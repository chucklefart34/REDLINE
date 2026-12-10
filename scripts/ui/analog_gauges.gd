class_name AnalogGauges
extends Control
## Twin analogue dials (speedometer + tachometer) in a late-80s style: dark faces,
## mint-green glowing scale, white needles. The tach red zone starts at the car's real rev limit.

const MINT := Color(0.55, 1.0, 0.85)
const FACE := Color(0.015, 0.03, 0.03, 0.78)
const A0 := deg_to_rad(135.0)
const A1 := deg_to_rad(405.0)

var car: CarController
var radius := 100.0
var _shown_rpm := 0.0
var _shown_kmh := 0.0


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func _process(delta: float) -> void:
	if car != null and is_instance_valid(car):
		_shown_rpm = lerpf(_shown_rpm, car.engine_rpm, clampf(delta * 14.0, 0.0, 1.0))
		_shown_kmh = lerpf(_shown_kmh, absf(car.speed_ms) * 3.6, clampf(delta * 10.0, 0.0, 1.0))
	queue_redraw()


func _draw() -> void:
	if car == null or not is_instance_valid(car) or car.spec == null:
		return
	var r := radius
	var gap := r * 0.18
	var speedo_c := Vector2(r, r)
	var tach_c := Vector2(r * 3.0 + gap, r)
	var max_kmh := 180.0 if car.spec.engine.peak_hp() < 170.0 else 260.0
	_dial(speedo_c, r, max_kmh, 20.0, 10.0, _shown_kmh, -1.0, "km/h", 1.0)
	var limit := car.spec.engine.rev_limit
	var max_rpm := maxf(9000.0, ceilf((limit + 600.0) / 1000.0) * 1000.0)
	_dial(tach_c, r, max_rpm / 1000.0, 1.0, 0.5, _shown_rpm / 1000.0, limit / 1000.0, "x1000r/min", 1.0)
	var font := ThemeDB.fallback_font
	var g := car.gear_label()
	var fs := int(r * 0.26)
	var gw := font.get_string_size(g, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
	draw_string(font, tach_c + Vector2(-gw / 2.0, r * 0.62), g, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, Color(1, 0.8, 0.45))
	# Small status line under the dials: coolant temp and boost.
	var tc := car.coolant_c
	var tcol := MINT if tc < 105.0 else (Color(1.0, 0.75, 0.2) if tc < CarController.OVERHEAT_C else Color(1, 0.25, 0.2))
	var info := "%d°C" % int(tc)
	if car.spec.engine.induction != EngineModel.Induction.NA:
		info += "   %+.2f bar" % (car.boost_bar if car.throttle > 0.05 else -0.5)
	var iw := font.get_string_size(info, HORIZONTAL_ALIGNMENT_LEFT, -1, int(r * 0.16)).x
	draw_string(font, Vector2(r * 2.0 + gap * 0.5 - iw / 2.0, r * 2.05), info, HORIZONTAL_ALIGNMENT_LEFT, -1, int(r * 0.16), tcol)


func _dial(c: Vector2, r: float, max_v: float, major: float, minor: float, value: float, red_from: float, unit: String, _scale: float) -> void:
	var font := ThemeDB.fallback_font
	draw_circle(c, r, FACE)
	draw_arc(c, r - 1.0, 0.0, TAU, 64, Color(MINT, 0.25), 2.0, true)
	if red_from > 0.0:
		var ra := lerpf(A0, A1, clampf(red_from / max_v, 0.0, 1.0))
		draw_arc(c, r * 0.86, ra, A1, 24, Color(1.0, 0.15, 0.1, 0.85), r * 0.06, true)
	var v := 0.0
	while v <= max_v + 0.001:
		var a := lerpf(A0, A1, v / max_v)
		var dir := Vector2(cos(a), sin(a))
		var is_major := is_equal_approx(fmod(v, major), 0.0) or fmod(v, major) < 0.001
		var inner := r * (0.78 if is_major else 0.84)
		var col := Color(1.0, 0.3, 0.25) if red_from > 0.0 and v >= red_from else MINT
		draw_line(c + dir * inner, c + dir * (r * 0.92), Color(col, 0.25), 5.0 if is_major else 3.0, true)
		draw_line(c + dir * inner, c + dir * (r * 0.92), col, 2.0 if is_major else 1.0, true)
		if is_major:
			var txt := str(int(round(v)))
			var fs := int(r * 0.15)
			var tw := font.get_string_size(txt, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
			draw_string(font, c + dir * r * 0.62 + Vector2(-tw / 2.0, fs * 0.35), txt, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, col)
		v += minor
	var uw := font.get_string_size(unit, HORIZONTAL_ALIGNMENT_LEFT, -1, int(r * 0.1)).x
	draw_string(font, c + Vector2(-uw / 2.0, -r * 0.28), unit, HORIZONTAL_ALIGNMENT_LEFT, -1, int(r * 0.1), Color(MINT, 0.8))
	var na := lerpf(A0, A1, clampf(value / max_v, 0.0, 1.03))
	var nd := Vector2(cos(na), sin(na))
	draw_line(c - nd * r * 0.12, c + nd * r * 0.88, Color(MINT, 0.35), 6.0, true)
	draw_line(c - nd * r * 0.12, c + nd * r * 0.88, Color(0.96, 0.98, 0.96), 2.5, true)
	draw_circle(c, r * 0.09, Color(0.1, 0.12, 0.12))
	draw_arc(c, r * 0.09, 0.0, TAU, 20, Color(MINT, 0.5), 1.5, true)


func gauge_size() -> Vector2:
	return Vector2(radius * 4.0 + radius * 0.18, radius * 2.2)
