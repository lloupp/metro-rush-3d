extends Node3D
## Obstáculo estático com Area3D de colisão.
## kind: "barrier" (pula por cima), "beam" (rola por baixo), "train" (morre).
## A forma da Área acompanha o mesh, então pular/rolar funciona fisicamente.

signal triggered(kind: String)

var kind := "barrier"
var _t := 0.0
var _area: Area3D
var _mesh_root: Node3D
var game_ref: Node = null # preenchido pelo spawner (game.gd)
var move_speed := 0.0     # >0: trem em movimento (anda em direção ao jogador)
var area_top := 0.0       # topo da área de morte (rel. ao nó)
var area_bottom := 0.0   # base da área de morte (rel. ao nó)
var area_depth := 0.4    # profundidade da área em Z
var _passed_checked := false # near-miss já avaliado


func setup(p_kind: String) -> void:
	kind = p_kind
	if get_child_count() > 0:
		# reutilização do pool: mesh/área já existem
		return
	_build()


## Velocidade de deslocamento (trens móveis). Chamado pelo chunk ao posicionar.
func set_move_speed(v: float) -> void:
	move_speed = v


func _process(delta: float) -> void:
	if not visible:
		return
	_t += delta
	if move_speed != 0.0:
		position.z += move_speed * delta
		# leve balanço do trem em movimento
		if _mesh_root:
			_mesh_root.rotation.z = sin(_t * 2.0) * 0.01
	if kind == "flycar" and _mesh_root:
		# flutuação suave do carro voador
		_mesh_root.position.y = sin(_t * 3.0) * 0.06
		_mesh_root.rotation.x = sin(_t * 2.2) * 0.02
	if not dead_area:
		var pl := get_tree().get_first_node_in_group("player")
		if pl and absf(pl.global_position.x - global_position.x) <= 0.3 and absf(pl.global_position.z - global_position.z) < area_depth * 0.5 + 0.45 and pl.global_position.y + 0.9 > area_bottom and pl.global_position.y + 0.9 < area_top:
			dead_area = true
			get_tree().call_group("game", "obstacle_hit", kind, self)


## Faróis acesos na ponta +Z do trem (a que olha para o jogador).
func _train_headlights(length: float) -> void:
	for side in [-1, 1]:
		_add_box(Vector3(0.35, 0.35, 0.12), Vector3(0.7 * side, 1.0, length * 0.5 + 0.05), Color(1.0, 0.95, 0.7), true)
	_add_box(Vector3(0.5, 0.18, 0.12), Vector3(0, 1.75, length * 0.5 + 0.05), Color(1.0, 0.9, 0.5), true)


## Carro voador Kenney: flutua a ~1 m, vem de encontro (move_speed +Z).
## Pular por cima é a saída (ápice do pulo 1.63 > topo da área 1.45).
func _build_flycar() -> void:
	var car: Node3D = null
	for path in ["res://assets/kenney/models/cars/race-future.glb",
			"res://assets/kenney/models/cars/race.glb",
			"res://assets/kenney/models/cars/sedan-sports.glb"]:
		if ResourceLoader.exists(path):
			var ps := load(path) as PackedScene
			if ps:
				car = ps.instantiate() as Node3D
				break
	if car == null:
		# fallback procedural: caixa aerodinâmica flutuante
		_add_box(Vector3(2.0, 0.6, 4.4), Vector3(0, 1.15, 0), Color(0.9, 0.25, 0.15))
		_add_box(Vector3(1.6, 0.3, 1.6), Vector3(0, 1.5, -0.6), Color(0.2, 0.3, 0.5))
	else:
		# frente do modelo é +Z (para o jogador); flutua com centro em y~1.05
		car.scale = Vector3(1.7, 1.0, 1.8)
		car.position = Vector3(0, 1.0, 0)
		_mesh_root.add_child(car)
	# propulsores brilhantes embaixo (ciano/laranja)
	for side in [-1, 1]:
		_add_box(Vector3(0.18, 0.18, 0.3), Vector3(0.45 * side, 0.42, 1.1), Color(0.2, 0.9, 1.0), true)
		_add_box(Vector3(0.18, 0.18, 0.3), Vector3(0.45 * side, 0.42, -1.1), Color(1.0, 0.55, 0.1), true)
	_add_box(Vector3(0.3, 0.12, 0.4), Vector3(0, 0.4, 0), Color(1.0, 0.85, 0.3), true)
	# área menor (topo 1.2 < ápice 2.0): janela de pulo bem mais ampla
	_add_area_box(Vector3(2.2, 0.7, 4.2), Vector3(0, 0.85, 0)) # 0.50..1.20


## Chamado pelo pool ao reativar o nó.
func on_obtain() -> void:
	dead_area = false
	move_speed = 0.0
	if _area:
		_area.collision_mask = 1


## Chamado pelo pool ao guardar o nó (desliga a detecção).
func on_release() -> void:
	if _area:
		_area.collision_mask = 0


func _build() -> void:
	add_to_group("obstacle") # usado pelo autopilot do modo demo
	_t = 0.0
	_mesh_root = Node3D.new()
	add_child(_mesh_root)
	_area = Area3D.new()
	_area.collision_layer = 1
	_area.collision_mask = 1
	_area.monitorable = false
	add_child(_area)
	_area.body_entered.connect(_on_body_entered)
	match kind:
		"barrier":
			_build_barrier()
		"beam":
			_build_beam()
		"train":
			_build_train()
		"rooftrain":
			_build_rooftrain()
		"ramp":
			_build_ramp()
		"flycar":
			_build_flycar()


func _mat(color: Color, emission := false) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = color
	m.roughness = 0.8
	if emission:
		m.emission_enabled = true
		m.emission = color
		m.emission_energy_multiplier = 0.6
	return m


func _add_box(size: Vector3, pos: Vector3, color: Color, emission := false, parent: Node3D = null) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = size
	mi.mesh = bm
	mi.position = pos
	mi.material_override = _mat(color, emission)
	(parent if parent else _mesh_root).add_child(mi)
	return mi


func _add_area_box(size: Vector3, pos: Vector3) -> void:
	area_top = pos.y + size.y * 0.5
	area_bottom = pos.y - size.y * 0.5
	area_depth = size.z
	var cs := CollisionShape3D.new()
	var bs := BoxShape3D.new()
	bs.size = size
	cs.shape = bs
	cs.position = pos
	_area.add_child(cs)


func _build_barrier() -> void:
	# barreira listrada vermelho/branco — pula por cima
	_add_box(Vector3(2.0, 0.18, 0.3), Vector3(0, 0.75, 0), Color(0.9, 0.2, 0.2))
	_add_box(Vector3(2.0, 0.18, 0.3), Vector3(0, 0.39, 0), Color(0.95, 0.95, 0.95))
	for side in [-1, 1]:
		_add_box(Vector3(0.12, 0.85, 0.12), Vector3(0.9 * side, 0.42, 0), Color(0.4, 0.4, 0.45))
	_add_area_box(Vector3(2.0, 0.95, 0.4), Vector3(0, 0.48, 0))


func _build_beam() -> void:
	# viga suspensa — rola por baixo
	_add_box(Vector3(2.4, 0.5, 0.5), Vector3(0, 1.7, 0), Color(0.95, 0.75, 0.1))
	_add_box(Vector3(2.4, 0.12, 0.55), Vector3(0, 1.38, 0), Color(0.2, 0.2, 0.25))
	for side in [-1, 1]:
		_add_box(Vector3(0.1, 1.2, 0.1), Vector3(1.15 * side, 0.6, 0), Color(0.4, 0.4, 0.45))
	# área só na altura da cabeça (em pé colide, rolando passa)
	_add_area_box(Vector3(2.4, 1.1, 0.6), Vector3(0, 1.75, 0))


const KENNEY_TRAIN_MODELS := [
	"res://assets/kenney/models/trains/train-electric-subway-a.glb",
	"res://assets/kenney/models/trains/train-electric-subway-b.glb",
	"res://assets/kenney/models/trains/train-electric-subway-c.glb",
]
const KENNEY_ROOFTRAIN_MODEL := "res://assets/kenney/models/trains/train-electric-city-a.glb"


## Instancia `n` vagões Kenney ao longo de `length` em Z. Retorna quantos criou.
func _try_train_cars(n: int, scale_v: Vector3, length: float, models: Array) -> int:
	var made := 0
	for i in n:
		var path: String = models[_rng_pick(models.size())]
		var ps := load(path) as PackedScene
		if ps == null:
			continue
		var car := ps.instantiate() as Node3D
		car.scale = scale_v
		car.position = Vector3(0, 0, -length / 2.0 + (i + 0.5) * (length / n))
		_mesh_root.add_child(car)
		made += 1
	return made


var _car_rng := RandomNumberGenerator.new()
var _car_seeded := false

func _rng_pick(size: int) -> int:
	if not _car_seeded:
		_car_rng.randomize()
		_car_seeded = true
	return _car_rng.randi_range(0, size - 1)


func _build_train() -> void:
	# trem longo: precisa de troca de pista (Kenney com fallback procedural)
	var length := 12.0
	if _try_train_cars(3, Vector3(1.65, 1.9, 2.3), length, KENNEY_TRAIN_MODELS) == 0:
		_train_boxes_fallback(length)
	_train_headlights(length)
	_add_area_box(Vector3(2.3, 3.0, length), Vector3(0, 1.5, 0))


## Trem em caixas (usado se os modelos Kenney não carregarem).
func _train_boxes_fallback(length: float) -> void:
	_add_box(Vector3(2.2, 3.0, length), Vector3(0, 1.5, 0), Color(0.75, 0.25, 0.2))
	_add_box(Vector3(2.3, 0.5, length - 1.0), Vector3(0, 2.6, 0), Color(0.9, 0.9, 0.92)) # teto
	for side in [-1, 1]:
		_add_box(Vector3(2.32, 0.3, length - 0.4), Vector3(0, 1.05, 0), Color(0.95, 0.9, 0.8), false)
		_add_box(Vector3(2.32, 0.12, length - 0.4), Vector3(0, 0.82, 0), Color(1.0, 0.75, 0.1), true)
	for i in range(5):
		var z := -length / 2.0 + 2.0 + i * 3.2
		_add_box(Vector3(2.35, 0.7, 1.6), Vector3(0, 1.9, z), Color(0.5, 0.8, 0.95), true)
	_add_box(Vector3(1.6, 0.4, 0.2), Vector3(0, 0.7, -length / 2.0 - 0.05), Color(1.0, 0.95, 0.6), true)
	_add_box(Vector3(2.2, 0.5, 0.25), Vector3(0, 0.25, -length / 2.0 - 0.1), Color(0.25, 0.25, 0.3))


## Trem baixo com teto alcançável por rampa na frente (estilo Subway Surfers).
func _build_rooftrain() -> void:
	var length := 12.0
	var roof_y := 2.44 # topo do modelo Kenney (corpo 2.4 de altura)
	# corpo: Kenney (2 vagões) ou caixas fallback
	if _try_train_cars(2, Vector3(2.0, 1.45, 2.4), length, [KENNEY_ROOFTRAIN_MODEL]) == 0:
		_add_box(Vector3(2.2, 2.4, length), Vector3(0, 1.2, 0), Color(0.2, 0.55, 0.75))
		for side in [-1, 1]:
			_add_box(Vector3(2.32, 0.22, length - 0.4), Vector3(0, 0.75, 0), Color(1.0, 0.75, 0.1), true)
	# guarda-corpo do teto (leitura: dá para andar aqui)
	for side in [-1, 1]:
		_add_box(Vector3(0.08, 0.35, length), Vector3(1.05 * side, roof_y + 0.28, 0), Color(0.9, 0.9, 0.95))
	# plataforma do teto (o jogador pisa aqui: colide com o chão, camada 1)
	var roof := StaticBody3D.new()
	roof.collision_layer = 1
	roof.collision_mask = 0
	var rs := CollisionShape3D.new()
	var rb := BoxShape3D.new()
	rb.size = Vector3(2.2, 0.18, length)
	rs.shape = rb
	rs.position = Vector3(0, roof_y - 0.09, 0)
	roof.add_child(rs)
	add_child(roof)
	# rampa na frente (+z, voltada ao jogador): sobe do chão ao teto
	_build_ramp(Vector3(0, 0, length / 2.0 + 3.0), 5.6, roof_y)
	# área de morte só no corpo (topo 2.3 < piso do teto 2.44)
	_add_area_box(Vector3(2.3, 2.3, length), Vector3(0, 1.15, 0))


## Rampa lisa (sem área de morte) — sobe o jogador.
## `at` posição base, `len` comprimento, `h` altura do topo.
func _build_ramp(at := Vector3.ZERO, rlen := 5.6, h := 2.71) -> void:
	var ang := atan2(h, rlen) # ângulo da inclinação
	var slope_len := sqrt(rlen * rlen + h * h)
	var ramp := StaticBody3D.new()
	ramp.collision_layer = 1
	ramp.collision_mask = 0
	ramp.position = at
	var cs := CollisionShape3D.new()
	var bs := BoxShape3D.new()
	bs.size = Vector3(2.2, 0.25, slope_len)
	cs.shape = bs
	cs.position = Vector3(0, h * 0.5, 0)
	cs.rotation_degrees.x = rad_to_deg(ang)
	ramp.add_child(cs)
	add_child(ramp)
	# visual: cunha inclinada listrada (amarelo/preto)
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = Vector3(2.2, 0.18, slope_len)
	mi.mesh = bm
	mi.position = Vector3(0, h * 0.5, 0)
	mi.rotation_degrees.x = rad_to_deg(ang)
	var m := StandardMaterial3D.new()
	m.albedo_color = Color(0.95, 0.75, 0.1)
	m.roughness = 0.7
	mi.material_override = m
	_mesh_root.add_child(mi)
	for side in [-1, 1]:
		var stripe := MeshInstance3D.new()
		var sb := BoxMesh.new()
		sb.size = Vector3(0.15, 0.2, slope_len)
		stripe.mesh = sb
		stripe.position = Vector3(1.02 * side, h * 0.5, 0)
		stripe.rotation_degrees.x = rad_to_deg(ang)
		var sm := StandardMaterial3D.new()
		sm.albedo_color = Color(0.15, 0.15, 0.18)
		stripe.material_override = sm
		_mesh_root.add_child(stripe)


func _on_body_entered(body: Node3D) -> void:
	if dead_area:
		return
	if body.is_in_group("player") and absf(body.global_position.x - global_position.x) <= 0.3:
		# gate ±0,3m: morte fantasma durante a troca de pista não dispara
		dead_area = true
		get_tree().call_group("game", "obstacle_hit", kind, self)


var dead_area := false # evita duplo disparo no mesmo frame