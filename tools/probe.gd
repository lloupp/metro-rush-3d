extends SceneTree
## Sonda rápida de API: roda com `godot --headless -s tools/probe.gd`

func _init() -> void:
	var env := Environment.new()
	var names: Array[String] = []
	for p in env.get_property_list():
		var n := String(p["name"])
		if "fog" in n or "background" in n or "ambient" in n:
			names.append(n)
	print("ENV_PROPS: ", names)
	print("vibrate_handheld: ", Input.has_method("vibrate_handheld"))
	print("loop_forward: ", AudioStreamWAV.LOOP_FORWARD)
	print("bg_color_enum: ", Environment.BG_COLOR)
	print("ambient_color_enum: ", Environment.AMBIENT_SOURCE_COLOR)
	quit(0)