extends Node3D
## Moeda — cilindro dourado girando; Area3D de coleta.
## Com o ímã ativo, game.gd move a moeda em direção ao jogador.

var collected := false
var _area: Area3D


func _ready() -> void:
	if get_child_count() == 0:
		add_to_group("coin")
		# mesh visual: moeda dourada deitada (cilindro fino girando)
		var mi := MeshInstance3D.new()
		var cyl := CylinderMesh.new()
		cyl.top_radius = 0.35
		cyl.bottom_radius = 0.35
		cyl.height = 0.1
		mi.mesh = cyl
		mi.rotation_degrees.x = 90
		var m := StandardMaterial3D.new()
		m.albedo_color = Color(1.0, 0.84, 0.2)
		m.metallic = 0.6
		m.roughness = 0.25
		m.emission_enabled = true
		m.emission = Color(0.9, 0.7, 0.1)
		m.emission_energy_multiplier = 0.5
		mi.material_override = m
		add_child(mi)
		_area = Area3D.new()
		_area.collision_layer = 1
		_area.collision_mask = 1
		_area.monitorable = false
		add_child(_area)
		var cs := CollisionShape3D.new()
		var bs := BoxShape3D.new()
		bs.size = Vector3(1.1, 1.4, 1.1)
		cs.shape = bs
		_area.add_child(cs)
		_area.body_entered.connect(_on_body_entered)


func _process(delta: float) -> void:
	if not visible:
		return
	rotation.y += delta * 4.0


## Hooks do pool (chamados por ObjPool.obtain/release).
func on_obtain() -> void:
	collected = false
	if _area:
		_area.collision_mask = 1


func on_release() -> void:
	if _area:
		_area.collision_mask = 0


func _on_body_entered(body: Node3D) -> void:
	if collected or not visible:
		return
	if body.is_in_group("player"):
		collected = true
		get_tree().call_group("game", "coin_collected", self)