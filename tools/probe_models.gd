extends SceneTree
## Sonda: inspeciona modelos Kenney (nós, animações, AABB).

func _init() -> void:
	var paths := [
		"res://assets/kenney/models/mini/character-male-a.glb",
		"res://assets/kenney/models/mini/character-alien.glb",
		"res://assets/kenney/models/trains/train-electric-subway-a.glb",
		"res://assets/kenney/models/trains/train-electric-city-a.glb",
		"res://assets/kenney/models/trains/train-carriage-container-blue.glb",
		"res://assets/kenney/models/tracks/railroad-straight.glb",
		"res://assets/kenney/models/city/building-skyscraper-a.glb",
		"res://assets/kenney/models/city-suburban/tree-large.glb",
		"res://assets/kenney/models/props/light-curved.glb",
		"res://assets/kenney/models/road-block/tunnel.glb",
	]
	for p in paths:
		var ps := load(p) as PackedScene
		if ps == null:
			print("LOAD_FAIL ", p)
			continue
		var node := ps.instantiate()
		root.add_child(node)
		var aabb: AABB = _scene_aabb(node)
		var anims: Array = []
		var ap := node.find_child("AnimationPlayer", true, false) as AnimationPlayer
		if ap:
			anims = ap.get_animation_list()
		print("OK %s | aabb=%s | anims=%s | animplayer=%s" % [p.get_file(), _fmt(aabb), anims, ap != null])
		root.remove_child(node)
		node.free()
	quit(0)


func _scene_aabb(n: Node) -> AABB:
	var result := AABB()
	var first := true
	for c in _meshes(n):
		var mi := c as MeshInstance3D
		var t := mi.get_transform()
		var b := mi.get_aabb()
		if first:
			result = t * b
			first = false
		else:
			result = result.merge(t * b)
	return result


func _meshes(n: Node) -> Array:
	var out: Array = []
	if n is MeshInstance3D:
		out.append(n)
	for c in n.get_children():
		out.append_array(_meshes(c))
	return out


func _fmt(a: AABB) -> String:
	return "%.2f x %.2f x %.2f (center %s)" % [a.size.x, a.size.y, a.size.z, a.get_center()]