class_name Chunk
extends Node3D
## Um pedaço de mundo reutilizável (40 m): chão com colisão, decoração do tema
## e fileiras de obstáculos/moedas geradas por padrão ponderado.
## O spawner (game.gd) move e recicla os chunks; populate() reconstrói o conteúdo.
##
## Passabilidade: cada fileira bloqueia no máximo 2 das 3 pistas e sempre
## deixa uma aberta — o jogador nunca fica sem saída.

const LENGTH := 40.0
const LANE_W := 2.5
const ROW_SPACING_BASE := 11.5
const ROW_SPACING_MIN := 7.0

# Paleta por tema: [cor do chão, cor do fog/ambiente de referência]
const GROUND_COLORS := [
	Color(0.32, 0.33, 0.38),  # urbano: asfalto
	Color(0.55, 0.50, 0.42),  # estação: piso claro
	Color(0.16, 0.17, 0.20),  # túnel: concreto escuro
]

var chunk_index := 0
## Sal por corrida: muda o layout de cada partida (0 = layout fixo, usado só em testes).
static var run_salt: int = 0

var _ground_body: StaticBody3D
var _deco_root: Node3D
var _content: Array[Node] = []
var _rng := RandomNumberGenerator.new()
var _prev_train_lanes: Array = [] # pistas com trem na fileira anterior

# Cache dos partes de malha do trilho Kenney (reusado por todos os chunks)
static var _track_parts: Array = []
static var _track_parts_loaded := false

# Catálogos Kenney (carregados uma vez)
static var _kenney_cache: Dictionary = {}


func _ready() -> void:
	# chão visual
	var ground := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = Vector3(9.0, 0.4, LENGTH)
	ground.mesh = bm
	ground.position = Vector3(0, -0.2, 0)
	var gm := StandardMaterial3D.new()
	gm.roughness = 0.95
	ground.material_override = gm
	ground.name = "GroundMesh"
	add_child(ground)
	# chão com colisão (o jogador pisa aqui)
	_ground_body = StaticBody3D.new()
	_ground_body.collision_layer = 1
	_ground_body.collision_mask = 0
	var cs := CollisionShape3D.new()
	var bs := BoxShape3D.new()
	bs.size = Vector3(9.0, 0.4, LENGTH)
	cs.shape = bs
	cs.position = Vector3(0, -0.2, 0)
	_ground_body.add_child(cs)
	add_child(_ground_body)
	# faixas das pistas (marcação visual)
	for x: float in [-1.25, 1.25]:
		var line := MeshInstance3D.new()
		var lm := BoxMesh.new()
		lm.size = Vector3(0.12, 0.02, LENGTH)
		line.mesh = lm
		line.position = Vector3(x, 0.01, 0)
		var lmat := StandardMaterial3D.new()
		lmat.albedo_color = Color(0.85, 0.8, 0.3)
		lmat.emission_enabled = true
		lmat.emission = Color(0.5, 0.45, 0.1)
		line.material_override = lmat
		add_child(line)
	_deco_root = Node3D.new()
	add_child(_deco_root)
	_build_tracks()


## Carrega um recurso Kenney com cache (retorna null se não existir).
static func _k(path: String) -> Variant:
	if _kenney_cache.has(path):
		return _kenney_cache[path]
	var res: Variant = null
	if ResourceLoader.exists(path):
		res = load(path)
	_kenney_cache[path] = res
	return res


## Instancia um modelo Kenney (cópia única por chamada; null se falhar).
static func _k_instance(path: String) -> Node3D:
	var ps := _k(path) as PackedScene
	if ps == null:
		return null
	return ps.instantiate() as Node3D


## Trilhos Kenney sob as 3 pistas via MultiMesh (1 draw call por malha).
func _build_tracks() -> void:
	if not _track_parts_loaded:
		_track_parts_loaded = true
		var ps := _k("res://assets/kenney/models/tracks/railroad-straight.glb") as PackedScene
		if ps:
			var scene := ps.instantiate()
			_collect_mesh_parts(scene, Transform3D.IDENTITY, _track_parts)
			scene.free()
	if _track_parts.is_empty():
		return
	for part in _track_parts:
		var mm := MultiMeshInstance3D.new()
		var mminstance := MultiMesh.new()
		mminstance.transform_format = MultiMesh.TRANSFORM_3D
		mminstance.mesh = part["mesh"]
		mminstance.instance_count = 30 # 3 pistas x 10 tiles de 4 m
		var idx := 0
		for lane_x: float in [-2.5, 0.0, 2.5]:
			for i in range(10):
				var t: Transform3D = part["xform"]
				t.origin += Vector3(lane_x, 0.94, -20.0 + i * 4.0)
				mminstance.set_instance_transform(idx, t)
				idx += 1
		mm.multimesh = mminstance
		add_child(mm)


## Coleta (mesh, transform) de todas as MeshInstance3D de um modelo.
static func _collect_mesh_parts(n: Node, parent_xform: Transform3D, out: Array) -> void:
	var my: Transform3D = parent_xform * n.transform
	if n is MeshInstance3D and n.mesh != null:
		out.append({"mesh": n.mesh, "xform": my})
	for c in n.get_children():
		_collect_mesh_parts(c, my, out)


## Reconstrói o conteúdo do chunk. Chamado ao criar e ao reciclar.
func populate(index: int, difficulty: float, theme: int) -> void:
	chunk_index = index
	_rng.seed = ((index * 2654435761) ^ 0x5BF03635) ^ ((run_salt * 40503) & 0x7fffffff)
	_clear_content()
	_apply_ground(theme)
	_spawn_deco(theme)
	_prev_train_lanes.clear()
	if index == 0:
		return # pista de partida limpa (40 m) — nada nasce sobre o jogador
	_spawn_rows(difficulty)
	_spawn_powerup_chance()


func _apply_ground(theme: int) -> void:
	var mesh := _ground_body.get_parent().get_node_or_null("GroundMesh") as MeshInstance3D
	if mesh == null:
		return
	var mat := mesh.material_override as StandardMaterial3D
	mat.albedo_color = GROUND_COLORS[theme]


## Devolve tudo ao pool e limpa a decoração anterior.
func _clear_content() -> void:
	for n in _content:
		ObjPool.release(n)
	_content.clear()
	for c in _deco_root.get_children():
		c.queue_free()


# ---------------- Fileiras de obstáculos ----------------
func _spawn_rows(difficulty: float) -> void:
	var spacing := lerpf(ROW_SPACING_BASE, ROW_SPACING_MIN, difficulty)
	var z := -LENGTH * 0.5 + 5.0
	while z < LENGTH * 0.5 - 4.0:
		_spawn_row(z, difficulty)
		z += spacing * _rng.randf_range(0.85, 1.3)


func _spawn_row(z: float, difficulty: float) -> void:
	# escolhe pistas bloqueadas (nunca as 3) e uma aberta
	var lanes := [0, 1, 2]
	_shuffle(lanes)
	var block_count := 1 if _rng.randf() < lerpf(0.8, 0.45, difficulty) else 2
	var blocked: Array = lanes.slice(0, block_count)
	var open_lane: int = lanes[block_count]
	# tipo da fileira: trem (difícil), viga (rolar), barreira (pular) ou carro voador
	var roll := _rng.randf()
	var p_train := lerpf(0.12, 0.45, difficulty)
	var p_beam := lerpf(0.20, 0.26, difficulty)
	var p_flycar := lerpf(0.15, 0.28, difficulty) if difficulty >= 0.02 else 0.0
	var kind := "barrier"
	if roll < p_train:
		kind = "train"
	elif roll < p_train + p_beam:
		kind = "beam"
	elif roll < p_train + p_beam + p_flycar:
		kind = "flycar"
	# trens: 65% vêm de encontro ao jogador (6-9 m/s no começo, até 14 no fim)
	var move_speed := 0.0
	if kind == "flycar":
		# carro voador: velocidade de encontro menor (9-13 m/s) p/ dar tempo de pular
		move_speed = _rng.randf_range(9.0, 13.0)
	elif kind == "train":
		if _rng.randf() < 0.65:
			move_speed = _rng.randf_range(6.0, lerpf(9.0, 14.0, difficulty))
		elif difficulty > 0.25 and _rng.randf() < lerpf(0.0, 0.45, difficulty):
			kind = "rooftrain"
	var train_lanes: Array = []
	for lane in blocked:
		# trem logo atrás de outro trem na mesma pista sobreporria o vagão
		var k := kind
		if (k == "train" or k == "rooftrain") and lane in _prev_train_lanes:
			k = "barrier"
		if k == "train" or k == "rooftrain":
			train_lanes.append(lane)
		_spawn_obstacle(k, lane, z, move_speed if (k == "train" or k == "flycar") else 0.0)
	_prev_train_lanes = train_lanes
	# moedas na pista aberta (linha) ou arco por cima de uma barreira/carro voador
	if _rng.randf() < 0.75:
		_coin_line(open_lane, z - 3.0, 5)
	if (kind == "barrier" or kind == "flycar") and _rng.randf() < 0.4:
		_coin_arc(blocked[0], z)
	# moedas em cima do trem-teto (recompensa por usar a rampa)
	if kind == "rooftrain" and not train_lanes.is_empty():
		_coin_line(train_lanes[0], z - 3.0, 4, 3.3)
	# às vezes mais moedas na segunda pista aberta
	if block_count == 1 and _rng.randf() < 0.3:
		_coin_line(lanes[block_count], z - 2.0, 4)


func _spawn_obstacle(kind: String, lane: int, z: float, move_speed: float = 0.0) -> Node3D:
	var o := ObjPool.obtain("obs_" + kind, self)
	if o == null:
		return null
	o.position = Vector3(LANE_W * float(lane - 1), 0, z)
	if move_speed > 0.0 and o.has_method("set_move_speed"):
		o.call("set_move_speed", move_speed)
	_content.append(o)
	return o


func _coin_line(lane: int, z0: float, count: int, y: float = 0.8) -> void:
	for i in count:
		var c := ObjPool.obtain("coin", self)
		if c == null:
			return
		c.position = Vector3(LANE_W * float(lane - 1), y, z0 - i * 1.7)
		_content.append(c)


## Arco de moedas na altura do pulo, por cima de um obstáculo.
func _coin_arc(lane: int, z: float) -> void:
	for i in 5:
		var t := float(i) / 4.0 - 0.5 # -0.5..0.5
		var c := ObjPool.obtain("coin", self)
		if c == null:
			return
		var y := 0.8 + (1.0 - (t * 2.0) * (t * 2.0)) * 1.4 # parábola até ~2.2
		c.position = Vector3(LANE_W * float(lane - 1), y, z + t * 5.0)
		_content.append(c)


func _spawn_powerup_chance() -> void:
	# garantido a cada 6 chunks; fora disso, 20% de chance
	if chunk_index < 2:
		return
	if chunk_index % 6 != 0 and _rng.randf() > 0.20:
		return
	var kinds := ["magnet", "jetpack", "hoverboard", "double", "sneakers", "brainrot"]
	var p := ObjPool.obtain("pup", self)
	if p == null:
		return
	if OS.get_environment("METRO_DEBUG") == "1":
		print("[DBG] PU spawnado: chunk %d" % chunk_index)
	p.setup(kinds[_rng.randi_range(0, kinds.size() - 1)])
	var lane := _rng.randi_range(0, 2)
	p.position = Vector3(LANE_W * float(lane - 1), 1.2, _rng.randf_range(-12.0, 12.0))
	_content.append(p)


func _shuffle(arr: Array) -> void:
	for i in range(arr.size() - 1, 0, -1):
		var j := _rng.randi_range(0, i)
		var tmp = arr[i]
		arr[i] = arr[j]
		arr[j] = tmp


# ---------------- Decoração por tema ----------------
func _spawn_deco(theme: int) -> void:
	match theme:
		0:
			_deco_urbano()
		1:
			_deco_estacao()
		2:
			_deco_tunel()
		3:
			_deco_brainrot()


func _box(parent: Node3D, size: Vector3, pos: Vector3, color: Color, emission := 0.0) -> void:
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = size
	mi.mesh = bm
	mi.position = pos
	var m := StandardMaterial3D.new()
	m.albedo_color = color
	m.roughness = 0.9
	if emission > 0.0:
		m.emission_enabled = true
		m.emission = color
		m.emission_energy_multiplier = emission
	mi.material_override = m
	parent.add_child(mi)


const KENNEY_CITY_BUILDINGS := [
	"res://assets/kenney/models/city/building-skyscraper-a.glb",
	"res://assets/kenney/models/city/building-skyscraper-b.glb",
	"res://assets/kenney/models/city/building-skyscraper-c.glb",
	"res://assets/kenney/models/city/building-skyscraper-d.glb",
	"res://assets/kenney/models/city/building-a.glb",
	"res://assets/kenney/models/city/building-b.glb",
	"res://assets/kenney/models/city/building-c.glb",
	"res://assets/kenney/models/city/low-detail-building-a.glb",
	"res://assets/kenney/models/city/low-detail-building-b.glb",
]
const KENNEY_LIGHT := "res://assets/kenney/models/props/light-curved.glb"
const KENNEY_TREE := "res://assets/kenney/models/city-suburban/tree-large.glb"


## Brainrot Land: neon rosa/roxo + skyline (reusa o urbano, sem prédios escuros).
func _deco_brainrot() -> void:
	_deco_lamps()
	# faixas de neon nas bordas (rosa e roxo, alternando)
	for side: int in [-1, 1]:
		var nc := Color(1.0, 0.35, 0.85) if side < 0 else Color(0.65, 0.35, 1.0)
		_box(_deco_root, Vector3(0.15, 0.15, LENGTH), Vector3(side * 4.6, 0.2, 0), nc, 2.2)
	# pilares de neon a cada 8 m
	for z in range(-16, 17, 8):
		for side: int in [-1, 1]:
			_box(_deco_root, Vector3(0.2, 4.0, 0.2), Vector3(side * 4.6, 2.0, z), Color(0.9, 0.9, 0.95), 1.0)
	# ícones do brainrot: banana (Chimpanzini) e xícara de café (Ballerina)
	for path in ["res://assets/kenney/models/food/banana.glb",
			"res://assets/kenney/models/food/cup-coffee.glb",
			"res://assets/kenney/models/food/fish.glb"]:
		var m := _k_instance(path)
		if m:
			m.scale = Vector3(3.0, 3.0, 3.0)
			m.position = Vector3(_rng.randf_range(-6.0, -5.0) if _rng.randf() < 0.5 else _rng.randf_range(5.0, 6.0),
				0.0, _rng.randf_range(-14.0, 14.0))
			m.rotation_degrees.y = _rng.randf_range(0.0, 360.0)
			_deco_root.add_child(m)


func _deco_urbano() -> void:
	# skyline Kenney dos dois lados (fallback: prédios procedurais)
	var used_kenney := false
	for z in [-15.0, -5.0, 5.0, 15.0]:
		for side: int in [-1, 1]:
			var path: String = KENNEY_CITY_BUILDINGS[_rng.randi_range(0, KENNEY_CITY_BUILDINGS.size() - 1)]
			var model := _k_instance(path)
			if model:
				var s := _rng.randf_range(3.0, 6.5)
				model.scale = Vector3(s, s * _rng.randf_range(0.8, 1.4), s)
				model.position = Vector3(side * _rng.randf_range(9.0, 12.0), 0.0,
					z + _rng.randf_range(-2.0, 2.0))
				model.rotation_degrees.y = float(_rng.randi_range(0, 3)) * 90.0
				_deco_root.add_child(model)
				used_kenney = true
	if not used_kenney:
		_deco_buildings_fallback()
	_deco_lamps()


## Prédios caixas com janelas emissivas (usado se Kenney não carregar).
func _deco_buildings_fallback() -> void:
	var palette := [Color(0.45, 0.5, 0.6), Color(0.6, 0.55, 0.5), Color(0.4, 0.45, 0.55), Color(0.55, 0.5, 0.45)]
	for z in range(-16, 17, 8):
		for side: int in [-1, 1]:
			var h := _rng.randf_range(6.0, 20.0)
			var w := _rng.randf_range(4.0, 7.0)
			var x := side * _rng.randf_range(8.0, 11.0)
			_box(_deco_root, Vector3(w, h, 6.0), Vector3(x, h * 0.5, z + _rng.randf_range(-1.5, 1.5)),
				palette[_rng.randi_range(0, palette.size() - 1)])
			if _rng.randf() < 0.7:
				for wy in range(2, int(h) - 1, 3):
					_box(_deco_root, Vector3(w * 0.8, 0.5, 6.1), Vector3(x, wy, z),
						Color(0.9, 0.85, 0.55), 0.7)


## Postes de luz Kenney (ou caixas procedurais) nas bordas da via.
func _deco_lamps() -> void:
	for z: float in [-12.0, 4.0, 16.0]:
		for side: int in [-1, 1]:
			var lamp := _k_instance(KENNEY_LIGHT)
			if lamp:
				lamp.scale = Vector3(6.5, 6.5, 6.5)
				lamp.position = Vector3(5.2 * side, 0.0, z)
				lamp.rotation_degrees.y = 180.0 if side > 0 else 0.0
				_deco_root.add_child(lamp)
			else:
				_box(_deco_root, Vector3(0.2, 5.0, 0.2), Vector3(4.6 * side, 2.5, z), Color(0.3, 0.3, 0.35))
				_box(_deco_root, Vector3(1.2, 0.15, 0.3), Vector3(4.1 * side, 4.9, z), Color(1.0, 0.95, 0.7), 1.2)


func _deco_estacao() -> void:
	# plataformas laterais + pilares + bancos
	for side: int in [-1, 1]:
		_box(_deco_root, Vector3(2.6, 1.0, LENGTH), Vector3(side * 5.6, 0.5, 0), Color(0.62, 0.58, 0.52))
		_box(_deco_root, Vector3(2.6, 0.06, LENGTH), Vector3(side * 5.6, 1.03, 0), Color(0.5, 0.47, 0.42))
		# faixa amarela de segurança na borda da plataforma
		_box(_deco_root, Vector3(0.22, 0.07, LENGTH), Vector3(side * 4.42, 1.04, 0), Color(0.8, 0.68, 0.22))
		for z in range(-16, 17, 8):
			var pillar := MeshInstance3D.new()
			var cyl := CylinderMesh.new()
			cyl.top_radius = 0.3
			cyl.bottom_radius = 0.34
			cyl.height = 7.0
			pillar.mesh = cyl
			pillar.position = Vector3(side * 4.6, 3.5, z)
			var m := StandardMaterial3D.new()
			m.albedo_color = Color(0.42, 0.44, 0.48)
			m.metallic = 0.3
			pillar.material_override = m
			_deco_root.add_child(pillar)
			# banco
			if _rng.randf() < 0.5:
				_box(_deco_root, Vector3(1.6, 0.15, 0.5), Vector3(side * 5.6, 1.5, z + 2.0), Color(0.5, 0.35, 0.2))
		# árvores Kenney atrás das plataformas
		if _rng.randf() < 0.6:
			var tree := _k_instance(KENNEY_TREE)
			if tree:
				var s := _rng.randf_range(4.0, 6.0)
				tree.scale = Vector3(s, s, s)
				tree.position = Vector3(side * _rng.randf_range(7.5, 9.0), 0.0,
					_rng.randf_range(-16.0, 16.0))
				_deco_root.add_child(tree)
		# flores, grama e pedras do Nature Kit nas bordas da plataforma
		for _i in 3:
			var kind := _rng.randi_range(0, 2)
			var path := "res://assets/kenney/models/nature/flower_purpleA.glb" if kind == 0 else \
				("res://assets/kenney/models/nature/grass_large.glb" if kind == 1 else "res://assets/kenney/models/nature/rock_smallA.glb")
			var d := _k_instance(path)
			if d:
				d.scale = Vector3(2.0, 2.0, 2.0)
				d.position = Vector3(side * _rng.randf_range(5.2, 6.2), 0.0, _rng.randf_range(-16.0, 16.0))
				_deco_root.add_child(d)
	# cobertura da estação: telhado contínuo + vigas + luminárias embutidas
	_box(_deco_root, Vector3(10.8, 0.22, LENGTH), Vector3(0, 7.55, 0), Color(0.3, 0.32, 0.38))
	_box(_deco_root, Vector3(10.8, 0.5, 0.25), Vector3(0, 7.75, -19.8), Color(0.24, 0.26, 0.31))
	_box(_deco_root, Vector3(10.8, 0.5, 0.25), Vector3(0, 7.75, 19.8), Color(0.24, 0.26, 0.31))
	for z: float in [-12.0, 0.0, 12.0]:
		_box(_deco_root, Vector3(10.6, 0.26, 0.42), Vector3(0, 7.32, z), Color(0.2, 0.22, 0.27))
		_box(_deco_root, Vector3(3.2, 0.1, 0.34), Vector3(0, 7.15, z), Color(1.0, 0.95, 0.78), 1.1)
	# skyline Kenney ao fundo para dar profundidade à estação
	for z in [-14.0, -2.0, 10.0]:
		for side: int in [-1, 1]:
			var path2: String = KENNEY_CITY_BUILDINGS[_rng.randi_range(0, KENNEY_CITY_BUILDINGS.size() - 1)]
			var b := _k_instance(path2)
			if b:
				var bs := _rng.randf_range(3.5, 5.5)
				b.scale = Vector3(bs, bs * _rng.randf_range(0.9, 1.5), bs)
				b.position = Vector3(side * _rng.randf_range(11.5, 15.0), 0.0, z + _rng.randf_range(-2.0, 2.0))
				b.rotation_degrees.y = float(_rng.randi_range(0, 3)) * 90.0
				_deco_root.add_child(b)


func _deco_tunel() -> void:
	# paredes + arcos + faixas de neon
	var neon := [Color(0.2, 0.9, 1.0), Color(1.0, 0.3, 0.8), Color(0.5, 1.0, 0.4)]
	for z in range(-18, 19, 6):
		for side: int in [-1, 1]:
			_box(_deco_root, Vector3(1.0, 6.0, 1.2), Vector3(side * 5.4, 3.0, z), Color(0.25, 0.26, 0.3))
		_box(_deco_root, Vector3(11.8, 0.8, 1.2), Vector3(0, 5.8, z), Color(0.22, 0.23, 0.27))
	# neon contínuo nas paredes
	for side: int in [-1, 1]:
		var nc: Color = neon[_rng.randi_range(0, neon.size() - 1)]
		_box(_deco_root, Vector3(0.15, 0.15, LENGTH), Vector3(side * 4.85, 2.6, 0), nc, 2.0)
	# trilhos brilhantes no chão
	for x: float in [-2.5, 0.0, 2.5]:
		_box(_deco_root, Vector3(0.1, 0.05, LENGTH), Vector3(x, 0.03, 0), Color(0.4, 0.42, 0.48), 0.3)