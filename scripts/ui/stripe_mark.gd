class_name StripeMark
extends Control
## Three slanted livery stripes (red, orange, yellow) used before headings and in the logo.


func _draw() -> void:
	var h := size.y
	var w := size.x / 3.6
	var slant := h * 0.35
	var cols := [UITheme.RED, UITheme.ACCENT, UITheme.YELLOW]
	for i in 3:
		var x := float(i) * w * 1.2
		var pts := PackedVector2Array([Vector2(x + slant, 0), Vector2(x + slant + w, 0), Vector2(x + w, h), Vector2(x, h)])
		draw_colored_polygon(pts, cols[i])
