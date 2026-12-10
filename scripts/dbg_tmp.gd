extends Node
func _ready():
	await get_tree().create_timer(3.0).timeout
	var s = get_tree().root.get_node("Main").session
	print("vp ", get_viewport().get_visible_rect(), " ui ", s._ui.size, " ui anchors ", s._ui.anchor_right, " hud ", s.hud.size, " parent ", s._ui.get_parent())
	get_tree().quit()
