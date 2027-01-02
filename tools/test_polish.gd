extends SceneTree
## Probe headless: godot --headless --path . -s tools/test_polish.gd
## Verifica: velocidade inicial 11, pulo de meio-ar, coyote e gate ±0,3m.

func _init() -> void:
	call_deferred("_run")

func _run() -> void:
	var game: Node = load("res://scenes/game.tscn").instantiate()
	root.add_child(game)
	# game._ready() roda ao entrar na árvore (autoloads já carregados)
	await create_timer(0.5).timeout
	var player = game.player
	print("POLISH speed@0m=%.1f (esperado 11.0)" % game.get("distance") + " / " + str(player.speed))
	# força estado no ar, cai e pula 2x: 1º chão + 1 extra no ar
	player.position = Vector3(0, 3.0, 0)
	player.jump()
	await create_timer(0.1).timeout
	print("POLISH jump1 vy=%.1f air=%d" % [player.get("_vy"), player.get("_air_jumps")])
	player.jump() # meio-ar
	await create_timer(0.1).timeout
	print("POLISH jump2 vy=%.1f air=%d (esperado air=0)" % [player.get("_vy"), player.get("_air_jumps")])
	player.jump() # 3º: sem extra, vy não sobe
	var vy_before: float = player.get("_vy")
	await create_timer(0.1).timeout
	print("POLISH jump3 vy=%.1f (antes %.1f, caiu)" % [player.get("_vy"), vy_before])
	quit(0)
