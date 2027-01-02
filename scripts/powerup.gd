extends Node3D
## Power-up flutuante — esfera brilhante com anel.
## kind: "magnet" | "jetpack" | "hoverboard" | "double" | "sneakers"
class_name PowerUp

var kind := "magnet"
var _area: Area3D
var _core: MeshInstance3D
var _torus: MeshInstance3D

const COLORS := {
	"magnet": Color(0.9, 0.2, 0.3),
	"jetpack": Color(0.3, 0.7, 1.0),
	"hoverboard": Color(0.6, 0.3, 0.95),
	"double": Color(1.0, 0.85, 0.1),
	"sneakers": Color(0.3, 0.95, 0.5),
	"brainrot": Color(1.0, 0.35, 0.85),
}
const LABELS := {
	"magnet": "ímã",
	"jetpack": "jetpack",
	"hoverboard": "hoverboard",
	"double": "2x pontos",
	"sneakers": "tênis",
	"brainrot": "brainrot 🧠",
}


func setup(p_kind: String) -> void:
	kind = p_kind
	add_to_group("powerup") # buscado pelo autopilot do modo demo
	if _area == null:
		_area = Area3D.new()
		_area.collision_layer = 1
		_area.collision_mask = 1
		_area.monitorable = false
		add_child(_area)
		# shape de coleta (maior que o visual, tolere bem no touch)
		var cs := CollisionShape3D.new()
		var bs := BoxShape3D.new()
		bs.size = Vector3(1.6, 2.0, 1.6)
		cs.shape = bs
		_area.add_child(cs)
		_area.body_entered.connect(_on_body_entered)
	_build_visual()
	_apply_color()


func _process(delta: float) -> void:
	if not visible:
		return
	rotation.y += delta * 2.0


func _build_visual() -> void:
	if _core != null:
		return
	_core = MeshInstance3D.new()
	var sph := SphereMesh.new()
	sph.radius = 0.42
	sph.height = 0.84
	_core.mesh = sph
	add_child(_core)
	# anel
	var torus := MeshInstance3D.new()
	var tm := TorusMesh.new()
	tm.inner_radius = 0.55
	tm.outer_radius = 0.7
	torus.mesh = tm
	torus.rotation_degrees.x = 90
	add_child(torus)
	_torus = torus


## (Re)aplica a cor conforme o tipo — obrigatório ao reusar do pool.
func _apply_color() -> void:
	var color: Color = COLORS.get(kind, Color.WHITE)
	var m := StandardMaterial3D.new()
	m.albedo_color = color
	m.emission_enabled = true
	m.emission = color
	m.emission_energy_multiplier = 1.2
	_core.material_override = m
	if _torus:
		_torus.material_override = m


## Hooks do pool.
func on_obtain() -> void:
	if _area:
		_area.collision_mask = 1


func on_release() -> void:
	if _area:
		_area.collision_mask = 0


static func label_for(k: String) -> String:
	return LABELS.get(k, k)


func _on_body_entered(body: Node3D) -> void:
	if not visible:
		return
	if body.is_in_group("player"):
		get_tree().call_group("game", "powerup_collected", kind, self)