extends SceneTree
func _init():
	DisplayServer.window_set_size(Vector2i(576, 1280))
	var ps = load("res://scenes/main_menu.tscn")
	var n = ps.instantiate()
	root.add_child(n)
	await create_timer(0.3).timeout
	print("viewport=", root.get_viewport().get_visible_rect(), " root.size=", root.size)
	var c = n.get_node("CenterContainer") if n.has_node("CenterContainer") else null
	print("scene root size=", n.size)
	quit()
