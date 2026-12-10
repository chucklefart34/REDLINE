class_name UIToast
extends PanelContainer
## Small message that slides up at the bottom of the screen and fades away.


static func pop(host: Node, text: String, seconds: float = 3.0) -> void:
	var t := UIToast.new()
	t.theme = UITheme.get_theme()
	var l := UITheme.label(text, 19)
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.custom_minimum_size.x = 560.0
	t.add_child(l)
	t.mouse_filter = Control.MOUSE_FILTER_IGNORE
	host.add_child(t)
	var vp := t.get_viewport_rect().size
	t.size = Vector2(minf(vp.x - 40.0, 620.0), 0)
	t.position = Vector2((vp.x - t.size.x) * 0.5, vp.y - 230.0)
	t.modulate.a = 0.0
	var tw := t.create_tween()
	tw.tween_property(t, "modulate:a", 1.0, 0.2)
	tw.tween_interval(seconds)
	tw.tween_property(t, "modulate:a", 0.0, 0.4)
	tw.tween_callback(t.queue_free)
