class_name DynoGraph
extends Control
## Draws the engine's full-throttle torque and power curves from the live EngineModel.
## A "ghost" curve shows the previous build so the effect of a part swap is visible.

var engine: EngineModel
var ghost_torque: PackedVector2Array = []
var ghost_power: PackedVector2Array = []

const TORQUE_COL := Color(1.0, 0.55, 0.15)
const POWER_COL := Color(0.3, 0.8, 1.0)
const MAX_RPM := 9500.0


func _ready() -> void:
	custom_minimum_size = Vector2(300, 220)


func set_engine(e: EngineModel, keep_ghost: bool) -> void:
	if keep_ghost and engine != null and engine.complete:
		ghost_torque = _curve(engine, true)
		ghost_power = _curve(engine, false)
	elif not keep_ghost:
		ghost_torque = PackedVector2Array()
		ghost_power = PackedVector2Array()
	engine = e
	queue_redraw()


func _curve(e: EngineModel, torque: bool) -> PackedVector2Array:
	var pts := PackedVector2Array()
	var rpm := 1000.0
	while rpm <= e.rev_limit:
		var v := e.torque_at(rpm) if torque else e.power_hp(rpm)
		pts.append(Vector2(rpm, v))
		rpm += 100.0
	return pts


func _to_px(rect: Rect2, rpm: float, v: float, vmax: float) -> Vector2:
	return Vector2(rect.position.x + rect.size.x * (rpm - 1000.0) / (MAX_RPM - 1000.0),
			rect.end.y - rect.size.y * clampf(v / vmax, 0.0, 1.05))


func _draw() -> void:
	var font := ThemeDB.fallback_font
	draw_rect(Rect2(Vector2.ZERO, size), Color(0.05, 0.05, 0.06, 0.9))
	var plot := Rect2(Vector2(44, 30), size - Vector2(88, 60))
	var vmax := 250.0
	if engine != null and engine.complete:
		vmax = maxf(160.0, ceilf(maxf(engine.peak_torque_nm, engine.peak_hp()) / 40.0) * 40.0 + 20.0)
	for i in range(0, 9):
		var rpm := 1000.0 + i * 1000.0
		var x := _to_px(plot, rpm, 0, vmax).x
		draw_line(Vector2(x, plot.position.y), Vector2(x, plot.end.y), Color(1, 1, 1, 0.07))
		draw_string(font, Vector2(x - 6, plot.end.y + 18), str(int(rpm / 1000.0)), HORIZONTAL_ALIGNMENT_LEFT, -1, 14, Color(1, 1, 1, 0.5))
	draw_string(font, Vector2(plot.end.x - 70, plot.end.y + 34), "rpm x1000", HORIZONTAL_ALIGNMENT_LEFT, -1, 13, Color(1, 1, 1, 0.4))
	draw_rect(plot, Color(1, 1, 1, 0.25), false, 1.0)
	if engine == null or not engine.complete:
		draw_string(font, plot.get_center() - Vector2(90, 0), "Engine incomplete", HORIZONTAL_ALIGNMENT_LEFT, -1, 22, Color(1, 0.4, 0.3))
		return
	_draw_series(plot, ghost_torque, vmax, Color(TORQUE_COL, 0.3))
	_draw_series(plot, ghost_power, vmax, Color(POWER_COL, 0.3))
	_draw_series(plot, _curve(engine, true), vmax, TORQUE_COL)
	_draw_series(plot, _curve(engine, false), vmax, POWER_COL)
	var lx := _to_px(plot, engine.rev_limit, 0, vmax).x
	draw_line(Vector2(lx, plot.position.y), Vector2(lx, plot.end.y), Color(1, 0.2, 0.2, 0.7), 2.0)
	draw_string(font, Vector2(8, 20), "%d Nm @ %d" % [int(engine.peak_torque_nm), int(engine.peak_torque_rpm)], HORIZONTAL_ALIGNMENT_LEFT, -1, 16, TORQUE_COL)
	draw_string(font, Vector2(size.x * 0.5, 20), "%d hp @ %d" % [int(engine.peak_hp()), int(engine.peak_power_rpm)], HORIZONTAL_ALIGNMENT_LEFT, -1, 16, POWER_COL)


func _draw_series(plot: Rect2, pts: PackedVector2Array, vmax: float, col: Color) -> void:
	if pts.size() < 2:
		return
	var px := PackedVector2Array()
	for p in pts:
		px.append(_to_px(plot, p.x, p.y, vmax))
	draw_polyline(px, col, 2.5, true)
