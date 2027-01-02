extends SceneTree

func _init() -> void:
	for scene in ["res://scenes/main_menu.tscn", "res://scenes/shop.tscn", "res://scenes/game.tscn"]:
		DisplayServer.window_set_size(Vector2i(720, 1280))
		var ps = load(scene)
		var n = ps.instantiate()
		root.add_child(n)
		await create_timer(0.5).timeout
		DisplayServer.window_set_size(Vector2i(720, 1280))
		print("=== ", scene, " viewport=", root.get_viewport().get_visible_rect())
		_check(n, scene)
		root.remove_child(n)
		n.free()
	quit()

func _check(node: Node, scene: String) -> void:
	if node is Control:
		var r = node.get_global_rect()
		if r.position.x < -2 or r.position.y < -2 or r.end.x > 722 or r.end.y > 1282:
			print("OVERFLOW ", scene, " ", node.name, " ", node.get_class(), " rect=", r)
	for c in node.get_children():
		_check(c, scene)
