extends SceneTree
func _init():
	await create_timer(0.2).timeout
	var coin = load("res://scripts/coin.gd").new()
	root.add_child(coin)
	coin.global_position = Vector3(2.5, 1.0, 10.0)
	var g = load("res://scenes/game.tscn").instantiate()
	root.add_child(g)
	await create_timer(0.3).timeout
	g.player.global_position = Vector3(0, 0, 0)
	var before = coin.global_position.distance_to(g.player.global_position)
	for i in 20:
		g._magnet_pull(0.016)
	var after = coin.global_position.distance_to(g.player.global_position)
	print("MAGNET dist before=", before, " after=", after)
	quit()
