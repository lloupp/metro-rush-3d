extends CharacterBody3D
## Player — CharacterBody3D com corrida automática, 3 pistas, pulo e rolagem.
## A colisão com obstáculos é feita por Áreas (obstacle.gd chamam game.gd).
## Power-ups (ímã, jetpack, hoverboard, 2x, tênis) são controlados por game.gd,
## que consulta/altera estas propriedades.

signal died

const LANE_W := 2.5          # distância entre pistas (-2.5, 0, +2.5)
const GRAVITY := -26.0       # gravidade (m/s²) — peso arcade
const JUMP_VEL := 10.2       # impulso de pulo (ápice ~2.0m: janela de pulo maior)
const FAST_FALL_VEL := -16.0 # queda rápida ao rolar no ar
const ROLL_TIME := 0.75      # duração da rolagem (s)
const LANE_LERP := 18.0      # suavização da troca de pista (mais responsivo)
const COYOTE_TIME := 0.12    # janela pós-saída do chão (polish)
const AIR_JUMPS := 1         # pulo extra de meio-ar (polish, estilo Mario)

var lane := 1                # 0=esq, 1=meio, 2=dir
var speed := 9.0             # velocidade atual no eixo -Z (set por spawner/game)
var dead := false
var rolling := false
var roll_timer := 0.0
var jetpack_active := false
var frozen := false          # tutorial: congela o boneco até fechar o overlay
var base_mesh_color := Color(1.0, 0.55, 0.15)

var _target_x := 0.0
var _vy := 0.0
var _jump_requested := false # pulo pedido no _process, aplicado no passo físico
var _coyote := 0.0          # tempo restante de coyote
var _air_jumps := 1         # extras de meio-ar restantes
var _jump_is_air := false    # pulo aplicado foi de meio-ar (usa o extra)
var _mesh_root: Node3D
var _body_mesh: MeshInstance3D
var _roll_shape: CollisionShape3D
var _stand_shape: CollisionShape3D
var _running_time := 0.0
var _legs: Array[Node3D] = []
var _board_node: Node3D # prancha do hoverboard (visível sob os pés)
var _jetpack_flame: Node3D # chamas do jetpack (só quando voando)

# Personagem Kenney animado (glb com animações embutidas) — fallback: malha procedural
const CHAR_MODELS := {
	"corredor": "res://assets/kenney/models/mini/character-male-a.glb",
	"vermelho": "res://assets/kenney/models/mini/character-male-b.glb",
	"eletrico": "res://assets/kenney/models/mini/character-female-a.glb",
	"dourado": "res://assets/kenney/models/mini/character-alien.glb",
	# Brainrot: mesmo GLB, identidade pela cor + nome (ver GameState.CHARACTERS)
	"tralalero": "res://assets/kenney/models/mini/character-male-a.glb",
	"bombardiro": "res://assets/kenney/models/mini/character-male-b.glb",
	"tung": "res://assets/kenney/models/mini/character-alien.glb",
	"ballerina": "res://assets/kenney/models/mini/character-female-a.glb",
	"chimpanzini": "res://assets/kenney/models/mini/character-female-c.glb",
}
var _char_model: Node3D = null
var _anim: AnimationPlayer = null
var _use_glb := false
var _current_anim := ""


func _ready() -> void:
	add_to_group("player")
	collision_layer = 1
	collision_mask = 1 # colide com o chão (StaticBody na camada 1)
	_build_mesh()
	_build_collision()
	_apply_character_color()


func _build_mesh() -> void:
	_mesh_root = Node3D.new()
	add_child(_mesh_root)
	# corpo
	_body_mesh = MeshInstance3D.new()
	var cap := CapsuleMesh.new()
	cap.radius = 0.35
	cap.height = 1.0
	_body_mesh.mesh = cap
	_body_mesh.position = Vector3(0, 0.95, 0)
	_mesh_root.add_child(_body_mesh)
	# cabeça
	var head := MeshInstance3D.new()
	var sph := SphereMesh.new()
	sph.radius = 0.28
	sph.height = 0.56
	head.mesh = sph
	head.position = Vector3(0, 1.72, 0)
	var hm := StandardMaterial3D.new()
	hm.albedo_color = base_mesh_color.lightened(0.25)
	head.material_override = hm
	_mesh_root.add_child(head)
	# boné com aba
	var cap_mesh := MeshInstance3D.new()
	var cyl := CylinderMesh.new()
	cyl.top_radius = 0.3
	cyl.bottom_radius = 0.3
	cyl.height = 0.14
	cap_mesh.mesh = cyl
	cap_mesh.position = Vector3(0, 1.92, 0)
	var cm := StandardMaterial3D.new()
	cm.albedo_color = Color(0.15, 0.15, 0.2)
	cap_mesh.material_override = cm
	_mesh_root.add_child(cap_mesh)
	var brim := MeshInstance3D.new()
	var bb := BoxMesh.new()
	bb.size = Vector3(0.5, 0.05, 0.3)
	brim.mesh = bb
	brim.position = Vector3(0, 1.87, -0.28)
	brim.material_override = cm
	_mesh_root.add_child(brim)
	# braços (animados no _process)
	for side in [-1, 1]:
		var arm := MeshInstance3D.new()
		var box := BoxMesh.new()
		box.size = Vector3(0.14, 0.55, 0.14)
		arm.mesh = box
		arm.position = Vector3(0.48 * side, 1.05, 0)
		var am := StandardMaterial3D.new()
		am.albedo_color = base_mesh_color.darkened(0.15)
		arm.material_override = am
		_mesh_root.add_child(arm)
		arm.set_meta("side", side)

	# pernas + tênis (animadas no _process, em fase oposta aos braços)
	for side in [-1, 1]:
		var leg := Node3D.new()
		leg.position = Vector3(0.2 * side, 0.62, 0)
		_mesh_root.add_child(leg)
		var thigh := MeshInstance3D.new()
		var lb := BoxMesh.new()
		lb.size = Vector3(0.16, 0.55, 0.16)
		thigh.mesh = lb
		thigh.position = Vector3(0, -0.27, 0)
		var lm := StandardMaterial3D.new()
		lm.albedo_color = Color(0.2, 0.22, 0.3)
		thigh.material_override = lm
		leg.add_child(thigh)
		# tênis com faixa clara
		var shoe := MeshInstance3D.new()
		var sb := BoxMesh.new()
		sb.size = Vector3(0.19, 0.12, 0.34)
		shoe.mesh = sb
		shoe.position = Vector3(0, -0.56, -0.05)
		var sm := StandardMaterial3D.new()
		sm.albedo_color = Color(0.95, 0.95, 0.95)
		shoe.material_override = sm
		leg.add_child(shoe)
		leg.set_meta("side", side)
		_legs.append(leg)


func _build_collision() -> void:
	# shape em pé (maior) e shape rolando (menor) — um ativo por vez
	_stand_shape = CollisionShape3D.new()
	var cap := CapsuleShape3D.new()
	cap.radius = 0.38
	cap.height = 1.7
	_stand_shape.shape = cap
	_stand_shape.position = Vector3(0, 0.9, 0)
	add_child(_stand_shape)
	_roll_shape = CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(0.7, 0.7, 0.7)
	_roll_shape.shape = box
	_roll_shape.position = Vector3(0, 0.4, 0)
	_roll_shape.disabled = true
	add_child(_roll_shape)


func _apply_character_color() -> void:
	if _body_mesh == null:
		return
	var mat := StandardMaterial3D.new()
	mat.albedo_color = base_mesh_color
	_body_mesh.material_override = mat


## Carrega o modelo animado do personagem (Kenney). Se falhar, mantém o procedural.
func set_character_model(id: String) -> void:
	var path: String = CHAR_MODELS.get(id, "")
	if path == "" or not ResourceLoader.exists(path):
		return
	if _char_model:
		_char_model.queue_free()
		_char_model = null
	# remove a malha procedural (fica só o fallback se o glb falhar)
	for c in _mesh_root.get_children():
		_mesh_root.remove_child(c)
		c.queue_free()
	_legs.clear()
	_body_mesh = null
	var ps := load(path) as PackedScene
	if ps == null:
		return
	_char_model = ps.instantiate() as Node3D
	if _char_model == null:
		return
	_char_model.scale = Vector3(2.3, 2.3, 2.3)
	# vira o boneco: corre de frente para -Z, costas para a câmera
	_char_model.rotation_degrees.y = 180.0
	_mesh_root.add_child(_char_model)
	_anim = _char_model.find_child("AnimationPlayer", true, false) as AnimationPlayer
	_use_glb = _anim != null
	if _use_glb:
		# glTF importa todas as animações com loop_mode=LOOP_NONE: "sprint"
		# tocaria 0.5s e congelaria no último frame. Força loop em todas.
		for anim_name in _anim.get_animation_list():
			var a := _anim.get_animation(anim_name)
			if a != null:
				a.loop_mode = Animation.LOOP_LINEAR
		_current_anim = ""
		_update_anim()
	if id == "corredor":
		_apply_outfit()


## Aplica a roupa do "corredor": paleta Ben 10/Peppa/Patrulha Canina +
## estampas (Peppa nas costas e frente da camisa, Omnitrix na bermuda,
## escudo da patrulha no boné) presas aos ossos do esqueleto.
func _apply_outfit() -> void:
	var tex := load("res://assets/outfit/player_colormap.png") as Texture2D
	if tex == null:
		return
	# re-textura todas as malhas do modelo com a paleta vestida
	for n in _find_meshes(_char_model):
		var m := StandardMaterial3D.new()
		m.albedo_texture = tex
		m.roughness = 0.9
		n.material_override = m
	# estampas (quads unshaded, coords do modelo: costas = -Z)
	# camisa: y 0.20..0.37, costas z=-0.14, frente z=+0.08
	_add_decal(Vector3(0, 0.30, -0.155), Vector2(0.17, 0.17), "res://assets/outfit/peppa_pig.png", true)
	_add_decal(Vector3(0, 0.30, 0.095), Vector2(0.17, 0.17), "res://assets/outfit/peppa_pig.png", false)
	# bermuda: y 0.10..0.20, costas z=-0.12
	_add_decal(Vector3(0.065, 0.15, -0.132), Vector2(0.075, 0.075), "res://assets/outfit/omnitrix.png", true)
	_add_decal(Vector3(-0.065, 0.15, -0.132), Vector2(0.075, 0.075), "res://assets/outfit/omnitrix.png", true)
	# boné: y 0.47..0.67, costas z=-0.17, frente z=+0.17
	_add_decal(Vector3(0, 0.565, -0.185), Vector2(0.12, 0.12), "res://assets/outfit/paw_badge.png", true)
	_add_decal(Vector3(0, 0.56, 0.182), Vector2(0.11, 0.11), "res://assets/outfit/paw_badge.png", false)


## Encontra todas as MeshInstance3D descendentes do nó.
func _find_meshes(root: Node) -> Array[MeshInstance3D]:
	var out: Array[MeshInstance3D] = []
	var stack: Array[Node] = [root]
	while not stack.is_empty():
		var n: Node = stack.pop_back()
		if n is MeshInstance3D:
			out.append(n)
		for c in n.get_children():
			stack.append(c)
	return out


## Anexa um quad de estampa ao modelo (coords do modelo, segue o root).
## face_back = quad virado para -Z (costas do modelo, visiveis na camera).
func _add_decal(pos: Vector3, size: Vector2, tex_path: String, face_back: bool) -> void:
	if _char_model == null:
		return
	var tex := load(tex_path) as Texture2D
	if tex == null:
		return
	var mi := MeshInstance3D.new()
	var qm := QuadMesh.new()
	qm.size = size
	mi.mesh = qm
	mi.position = pos
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.albedo_texture = tex
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	mi.material_override = m
	if face_back:
		mi.rotation_degrees.y = 180.0
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_char_model.add_child(mi)


func _find_skeleton(root: Node) -> Skeleton3D:
	if root is Skeleton3D:
		return root as Skeleton3D
	for c in root.get_children():
		var found := _find_skeleton(c)
		if found != null:
			return found
	return null


## Escolhe a animação conforme o estado (chamada no passo físico e na morte).
func _update_anim() -> void:
	if not _use_glb or _anim == null:
		return
	var want := "sprint"
	if dead:
		want = "die"
	elif jetpack_active:
		want = "jump"
	elif rolling:
		want = "crouch"
	elif not is_on_floor():
		want = "fall" if _vy < -0.5 else "jump"
	if want == _current_anim:
		if _anim.has_animation(want) and _anim.current_animation != want:
			_anim.play(want, 0.12)
		if _anim.has_animation(want):
			_anim.speed_scale = clampf(speed / 9.0, 0.85, 1.7)
		return
	if _anim.has_animation(want):
		_anim.play(want, 0.12)
		_current_anim = want
		_anim.speed_scale = clampf(speed / 9.0, 0.85, 1.7)


## Aplica a cor do personagem selecionado na loja.
func set_character_color(c: Color) -> void:
	base_mesh_color = c
	_apply_character_color()
	for child in _mesh_root.get_children():
		if child is MeshInstance3D and child != _body_mesh:
			# cabeça/braços/boné mantêm variação da cor base
			var m := child.material_override as StandardMaterial3D
			if m:
				m.albedo_color = c.lightened(0.25) if child.position.y > 1.5 else c.darkened(0.15)


## Liga/desliga o hoverboard (prancha brilhante sob os pés).
func set_board_visual(on: bool, board_color: Color) -> void:
	if on:
		if _board_node == null:
			_board_node = Node3D.new()
			_board_node.position = Vector3(0, 0.06, 0)
			var deck := MeshInstance3D.new()
			var db := BoxMesh.new()
			db.size = Vector3(0.7, 0.08, 1.7)
			deck.mesh = db
			var dm := StandardMaterial3D.new()
			dm.albedo_color = board_color
			dm.emission_enabled = true
			dm.emission = board_color
			dm.emission_energy_multiplier = 1.6
			dm.metallic = 0.4
			deck.material_override = dm
			_board_node.add_child(deck)
			# faixa de neon embaixo
			var glow := MeshInstance3D.new()
			var gb := BoxMesh.new()
			gb.size = Vector3(0.5, 0.03, 1.4)
			glow.mesh = gb
			var gm := StandardMaterial3D.new()
			gm.albedo_color = Color.WHITE
			gm.emission_enabled = true
			gm.emission = Color(0.3, 0.9, 1.0)
			gm.emission_energy_multiplier = 2.5
			glow.material_override = gm
			glow.position = Vector3(0, -0.05, 0)
			_board_node.add_child(glow)
			_mesh_root.add_child(_board_node)
	else:
		if _board_node:
			_board_node.queue_free()
			_board_node = null


func can_jump() -> bool:
	return not dead and not jetpack_active and (is_on_floor() or _vy > -1.0 or _coyote > 0.0 or _air_jumps > 0)


func lane_x(index: int) -> float:
	return float(index - 1) * LANE_W


func move_lane(dir: int) -> void:
	if dead:
		return
	lane = clampi(lane + dir, 0, 2)
	_target_x = lane_x(lane)


func jump() -> void:
	if dead or jetpack_active:
		return
	if is_on_floor() or _coyote > 0.0:
		# pulo normal / coyote (ainda no chão virtual)
		_jump_requested = true
		_jump_is_air = false
		rolling = false
		_set_roll_shape(false)
	elif _air_jumps > 0:
		# pulo de meio-ar (1x): cancela a queda
		_jump_requested = true
		_jump_is_air = true
		rolling = false
		_set_roll_shape(false)


func start_roll() -> void:
	if dead or jetpack_active:
		return
	if is_on_floor():
		rolling = true
		roll_timer = ROLL_TIME
		_set_roll_shape(true)
	else:
		_vy = FAST_FALL_VEL # rolar no ar = queda rápida


var _has_super_sneakers := false
var _sneaker_visual: Node3D = null

func set_sneakers(value: bool) -> void:
	_has_super_sneakers = value
	# com o GLB, _legs está vazio (modelo substitui o procedural):
	# tênis super = par de tênis emissivos presos aos pés do boneco.
	if value and _sneaker_visual == null:
		_sneaker_visual = Node3D.new()
		for side in [-1, 1]:
			var shoe := MeshInstance3D.new()
			var sb := BoxMesh.new()
			sb.size = Vector3(0.19, 0.12, 0.34)
			shoe.mesh = sb
			shoe.position = Vector3(0.2 * side, -0.56, -0.05)
			var sm := StandardMaterial3D.new()
			sm.albedo_color = Color(0.95, 0.95, 0.95)
			sm.emission_enabled = true
			sm.emission = Color(0.3, 1.0, 0.5)
			sm.emission_energy_multiplier = 1.6
			shoe.material_override = sm
			_sneaker_visual.add_child(shoe)
		_mesh_root.add_child(_sneaker_visual)
	if _sneaker_visual:
		_sneaker_visual.visible = value


func _set_roll_shape(is_rolling: bool) -> void:
	_stand_shape.disabled = is_rolling
	_roll_shape.disabled = not is_rolling


## Cria (ou recria) as chamas do jetpack sob os pés — chamado só quando voando.
func _ensure_flame() -> void:
	if _jetpack_flame and is_instance_valid(_jetpack_flame):
		return
	_jetpack_flame = Node3D.new()
	_jetpack_flame.position = Vector3(0, 0.0, 0)
	for side in [-1, 1]:
		var flame := MeshInstance3D.new()
		var fc := CylinderMesh.new()
		fc.top_radius = 0.06
		fc.bottom_radius = 0.16
		fc.height = 0.55
		flame.mesh = fc
		flame.position = Vector3(0.22 * side, -0.28, 0.0)
		var fm := StandardMaterial3D.new()
		fm.albedo_color = Color(1.0, 0.55, 0.1)
		fm.emission_enabled = true
		fm.emission = Color(1.0, 0.45, 0.05)
		fm.emission_energy_multiplier = 3.0
		flame.material_override = fm
		_jetpack_flame.add_child(flame)
	_mesh_root.add_child(_jetpack_flame)


func _physics_process(delta: float) -> void:
	if dead:
		return
	if frozen:
		# tutorial: fica parado (idle) até o jogador fechar o overlay
		if _use_glb and _anim != null and _current_anim != "idle":
			_current_anim = "idle"
			_anim.play("idle", 0.12)
		return
	_running_time += delta
	# ---- eixo Z: corrida automática ----
	velocity.z = -speed
	# ---- eixo X: troca de pista suavizada ----
	position.x = lerpf(position.x, _target_x, minf(1.0, LANE_LERP * delta))
	# inclinação visual na troca de pista (maior: feedback de "girou")
	_mesh_root.rotation.z = clampf((position.x - _target_x) * 0.45, -0.55, 0.55)
	# ---- eixo Y: gravidade/pulo/jetpack ----
	if jetpack_active:
		# sobe/desce até a altitude de voo (abaixo do teto da estação/túnel)
		var target_y := 3.0
		position.y = lerpf(position.y, target_y, minf(1.0, 3.0 * delta))
		_vy = 0.0
		velocity.y = 0.0
		_ensure_flame()
		if _jetpack_flame:
			_jetpack_flame.visible = true
	else:
		if _jetpack_flame and is_instance_valid(_jetpack_flame):
			_jetpack_flame.visible = false
		if _jump_requested:
			_jump_requested = false
			if _jump_is_air:
				_air_jumps = max(0, _air_jumps - 1)
			else:
				_air_jumps = AIR_JUMPS # pulo do chão rearma o extra
			_vy = 12.5 if _has_super_sneakers else JUMP_VEL
		if is_on_floor():
			_coyote = COYOTE_TIME
			_air_jumps = AIR_JUMPS
		elif _coyote > 0.0:
			_coyote = maxf(0.0, _coyote - delta)
		if not is_on_floor():
			_vy += GRAVITY * delta
		elif _vy <= 0.0:
			# grude no chão (evita is_on_floor() piscando e quebra a animação)
			_vy = -1.0
		velocity.y = _vy
	# rolagem: temporizador
	if rolling:
		roll_timer -= delta
		if roll_timer <= 0.0 and is_on_floor():
			rolling = false
			_set_roll_shape(false)
	move_and_slide()
	if not jetpack_active and position.y < -0.5:
		position.y = 0.0
	_update_anim()
	# animação de corrida: balanço dos braços + squash da rolagem
	_animate(delta)


func _animate(delta: float) -> void:
	var swing := sin(_running_time * speed * 1.4) * 0.6
	if is_on_floor() or jetpack_active:
		for child in _mesh_root.get_children():
			if child is MeshInstance3D and child.has_meta("side"):
				child.rotation.x = swing * child.get_meta("side")
		for leg in _legs:
			leg.rotation.x = -swing * leg.get_meta("side") * 0.9
	# no ar: braços para cima, pernas recolhidas
	if not is_on_floor() and not jetpack_active:
		for child in _mesh_root.get_children():
			if child is MeshInstance3D and child.has_meta("side"):
				child.rotation.x = lerpf(child.rotation.x, -1.2, minf(1.0, 10.0 * delta))
		for leg in _legs:
			leg.rotation.x = lerpf(leg.rotation.x, 0.5 * leg.get_meta("side"), minf(1.0, 10.0 * delta))
	# hoverboard: pequena ondulação na prancha
	if _board_node:
		_board_node.rotation.z = sin(_running_time * 6.0) * 0.06
	# squash & stretch: rolagem achata; no ar estica subindo e comprime caindo (ápice visível)
	var target_scale_y := 0.55 if rolling else (1.18 if (not is_on_floor() and not jetpack_active and _vy > 2.0) else (0.88 if (not is_on_floor() and not jetpack_active and _vy < -2.0) else 1.0))
	_mesh_root.scale.y = lerpf(_mesh_root.scale.y, target_scale_y, minf(1.0, 18.0 * delta))


## Mata o jogador (chamado por game.gd ao colidir).
func die() -> void:
	if dead:
		return
	dead = true
	velocity = Vector3.ZERO
	_update_anim()
	died.emit()


## Revive o jogador (usar chave no game over): volta ao estado de corrida.
func revive() -> void:
	dead = false
	velocity = Vector3.ZERO
	_vy = 0.0
	_jump_requested = false
	_coyote = COYOTE_TIME
	_air_jumps = AIR_JUMPS
	rolling = false
	roll_timer = 0.0
	_set_roll_shape(false)
	_current_anim = ""
	_update_anim()