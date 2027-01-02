extends Node3D
## Cena principal (Game) — mundo infinito, câmera, power-ups, input,
## HUD, pausa, tutorial e game over.
##
## Fluxo: _ready() monta mundo + HUD + player; _process() roda a corrida,
## recicla chunks atrás/à frente, decrementa power-ups e atualiza o HUD.
## Colisões chegam por grupos: obstacle/coin/powerup chamam
## get_tree().call_group("game", "...").

const CHUNK_COUNT := 8          # chunks vivos (8 x 40 m = 320 m de mundo)
const CHUNK_LEN := 40.0
const BASE_SPEED := 9.0         # m/s iniciais
const MAX_SPEED := 22.0         # teto de velocidade
const SPEED_RAMP := 0.007       # +m/s por metro (teto em ~1.9 km)
const DIFFICULTY_RANGE := 2500.0 # distância para dificuldade máxima
const LEVEL_EVERY := 400.0      # metros por nível de dificuldade exibido

# Cores de névoa/fundo por tema (transição suave entre elas)
const THEME_FOG := [
	Color(0.55, 0.66, 0.78),   # 0: metrô urbano (céu nublado)
	Color(0.78, 0.72, 0.60),   # 1: estação (luz quente)
	Color(0.07, 0.08, 0.11),   # 2: túnel (escuro)
	Color(0.85, 0.35, 0.75),   # 3: brainrot (neon rosa/roxo)
]
const THEME_DENSITY := [0.009, 0.011, 0.030, 0.012]
const THEME_AMBIENT := [0.75, 0.85, 0.65, 0.9]

# Modo demo (METRO_DEMO=1): autopilot desvia sozinho — usado p/ testes e vídeos.
var demo_mode := false
var _auto_timer := 0.0
var _dbg := false
var _dbg_powerups_spawned := 0
var _next_speed_sample := 0.0

var player: CharacterBody3D
var chunks: Array[Chunk] = []
var hud: CanvasLayer
var cam: Camera3D
var env: Environment
var _world_env: WorldEnvironment

var distance := 0.0
var run_coins := 0
var score := 0.0
var level := 1
var running := false
var game_over := false
var chunk_counter := 0

# power-ups ativos: kind -> segundos restantes
var powerups := {}
var invincible := 0.0

# overlays
var _tutorial_overlay: Control
var _pause_overlay: Control
var _gameover_overlay: Control
var _touch_start := Vector2.ZERO
var _touching := false

# transição de tema
var _fog_target := THEME_FOG[0]
var _density_target := THEME_DENSITY[0]
var _last_theme := 0
const CITY_NAMES := ["CENTRO", "ESTAÇÃÃO CENTRAL", "TÚNEL NOTURNO", "🧠 BRAINROT LAND"]
const SKYBOXES := {
	0: "res://assets/kenney/skyboxes/skybox-day.png",
	1: "res://assets/kenney/skyboxes/skybox-morning.png",
	2: "res://assets/kenney/skyboxes/skybox-night.png",
	3: "res://assets/kenney/skyboxes/skybox-morning.png",
}

# feedback: screen shake, flash, partículas, popups "+N"
var _shake := 0.0
var _flash_alpha := 0.0
var _flash_color := Color.WHITE
var _flash_rect: ColorRect
var _spark: CPUParticles3D
var _popup_layer: CanvasLayer
var _dust: CPUParticles3D
var _popups: Array = [] # [{"label": Label, "life": float, "pos": Vector2}]
var _used_revive := false
var _last_tap_ms := -10000


func _ready() -> void:
	add_to_group("game")
	demo_mode = OS.get_environment("METRO_DEMO") == "1"
	_dbg = OS.get_environment("METRO_DEBUG") == "1"
	ObjPool.clear_all() # reload: o pool guarda nós da cena anterior
	randomize()
	Chunk.run_salt = randi()
	_build_world()
	_build_player()
	_build_chunks()
	_build_hud()
	AudioManager.play_music()
	# tutorial de primeira execução
	if not GameState.tutorial_done:
		player.frozen = true
		_show_tutorial()
	else:
		running = true


# ---------------- construção ----------------
func _build_world() -> void:
	# luz principal (sem sombras: performance mobile)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-55, -30, 0)
	sun.light_energy = 1.1
	add_child(sun)
	# ambiente: cor de fundo + névoa (esconde o fim do mundo)
	_world_env = WorldEnvironment.new()
	env = Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = THEME_FOG[0]
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.75, 0.78, 0.85)
	env.ambient_light_energy = 0.8
	env.fog_enabled = true
	env.fog_light_color = THEME_FOG[0]
	env.fog_density = THEME_DENSITY[0]
	_world_env.environment = env
	add_child(_world_env)
	# luz de preenchimento (sem sombras: mobile)
	var fill := DirectionalLight3D.new()
	fill.rotation_degrees = Vector3(-25.0, 150.0, 0.0)
	fill.light_energy = 0.35
	fill.light_color = Color(0.8, 0.85, 1.0)
	add_child(fill)
	# céu Kenney por tema + glow leve para emissivos brilharem
	var pm := PanoramaSkyMaterial.new()
	var sky_tex: Texture2D = load(SKYBOXES[0])
	if sky_tex:
		pm.panorama = sky_tex
	var sky := Sky.new()
	sky.sky_material = pm
	env.sky = sky
	env.background_mode = Environment.BG_SKY
	env.glow_enabled = true
	env.glow_intensity = 0.45
	env.glow_bloom = 0.08
	# câmera
	cam = Camera3D.new()
	cam.fov = 70.0
	cam.position = Vector3(0, 4.2, 7.0)
	add_child(cam)
	# partículas de coleta (reutilizadas: reposiciona + restart)
	_spark = CPUParticles3D.new()
	_spark.amount = 24
	_spark.lifetime = 0.45
	_spark.one_shot = true
	_spark.explosiveness = 1.0
	_spark.spread = 70.0
	_spark.initial_velocity_min = 2.0
	_spark.initial_velocity_max = 5.0
	_spark.gravity = Vector3(0, -6.0, 0)
	_spark.scale_amount_min = 0.04
	_spark.scale_amount_max = 0.1
	_spark.color = Color(1.0, 0.9, 0.4)
	_spark.emitting = false
	add_child(_spark)
	# vento: poeira atrás do boneco (só quando correndo)
	_dust = CPUParticles3D.new()
	_dust.amount = 24
	_dust.lifetime = 0.5
	_dust.one_shot = false
	_dust.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
	_dust.emission_sphere_radius = 0.4
	_dust.spread = 25.0
	_dust.initial_velocity_min = 1.0
	_dust.initial_velocity_max = 3.0
	_dust.gravity = Vector3.ZERO
	_dust.scale_amount_min = 0.03
	_dust.scale_amount_max = 0.08
	_dust.color = Color(0.8, 0.75, 0.65, 0.6)
	_dust.emitting = false
	add_child(_dust)
	# camada de popups "+N" e flash de tela
	_popup_layer = CanvasLayer.new()
	_popup_layer.layer = 20
	add_child(_popup_layer)
	_flash_rect = ColorRect.new()
	_flash_rect.color = Color(1, 1, 1, 0)
	_flash_rect.set_anchors_preset(Control.PRESET_FULL_RECT)
	_flash_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_popup_layer.add_child(_flash_rect)


func _build_player() -> void:
	player = CharacterBody3D.new()
	player.set_script(load("res://scripts/player.gd"))
	add_child(player)
	player.position = Vector3(0, 0.1, 0)
	# cor do personagem selecionado na loja
	var char_id: String = GameState.selected_character
	player.call("set_character_color", GameState.CHARACTERS[char_id]["cor"])
	if player.has_method("set_character_model"):
		player.call("set_character_model", char_id)


func _build_chunks() -> void:
	# registra builders do pool ANTES de obter qualquer nó
	ObjPool.register("obs_barrier", _build_obstacle.bind("barrier"))
	ObjPool.register("obs_beam", _build_obstacle.bind("beam"))
	ObjPool.register("obs_train", _build_obstacle.bind("train"))
	ObjPool.register("obs_rooftrain", _build_obstacle.bind("rooftrain"))
	ObjPool.register("obs_flycar", _build_obstacle.bind("flycar"))
	ObjPool.register("coin", _build_coin)
	ObjPool.register("pup", _build_powerup)
	for i in CHUNK_COUNT:
		var c := Chunk.new()
		c.position = Vector3(0, 0, -i * CHUNK_LEN)
		add_child(c)
		chunks.append(c)
		c.populate(i, 0.0, _theme_for(i))


func _build_obstacle(kind: String) -> Node3D:
	var o := Node3D.new()
	o.set_script(load("res://scripts/obstacle.gd"))
	o.call("setup", kind)
	return o


func _build_coin() -> Node3D:
	var c := Node3D.new()
	c.set_script(load("res://scripts/coin.gd"))
	return c


func _build_powerup() -> Node3D:
	var p := Node3D.new()
	p.set_script(load("res://scripts/powerup.gd"))
	return p


func _build_hud() -> void:
	hud = CanvasLayer.new()
	hud.set_script(load("res://scripts/hud.gd"))
	add_child(hud)
	hud.connect("pause_pressed", _toggle_pause.bind(true))
	if hud.has_signal("board_pressed"):
		hud.connect("board_pressed", _try_activate_board)
	# sobe de nível durante a corrida: popup + som + flash
	if not GameState.level_up.is_connected(_on_level_up):
		GameState.level_up.connect(_on_level_up)


func _theme_for(index: int) -> int:
	# tema novo a cada 4 chunks (160 m), com transição suave por lerp
	return (index / 4) % 4


# ---------------- loop principal ----------------
func _process(delta: float) -> void:
	# transição suave de tema (fundo + névoa)
	env.background_color = env.background_color.lerp(_fog_target, delta * 1.5)
	env.fog_light_color = env.fog_light_color.lerp(_fog_target, delta * 1.5)
	env.fog_density = lerpf(env.fog_density, _density_target, delta * 1.5)
	if not running or game_over:
		_follow_camera(delta)
		return
	# --- corrida ---
	# partida viva: 11 m/s nos primeiros 100 m, fundindo à rampa normal
	var _normal := minf(BASE_SPEED + distance * SPEED_RAMP, MAX_SPEED)
	var speed := lerpf(11.0, _normal, clampf(distance / 100.0, 0.0, 1.0)) if distance < 100.0 else _normal
	level = 1 + int(distance / LEVEL_EVERY)
	if _dbg and distance >= _next_speed_sample:
		_next_speed_sample += 250.0
		print("[DBG] dist=%.0fm speed=%.1f m/s" % [distance, speed])
	player.speed = speed
	distance += speed * delta
	# multiplicador: 2x power-up x brainrot (x3) x bônus de nível do jogador
	var mult := (2 if powerups.has("double") else 1) * (3 if powerups.has("brainrot") else 1) * GameState.level_score_bonus()
	score += speed * delta * mult
	# FOV abre suavemente com a velocidade (sensação de rapidez)
	var t_speed := clampf((speed - BASE_SPEED) / (MAX_SPEED - BASE_SPEED), 0.0, 1.0)
	cam.fov = lerpf(cam.fov, 70.0 + 18.0 * t_speed, minf(1.0, 3.0 * delta)) # +18 (era +10)
	# modo demo: autopilot joga sozinho
	if demo_mode:
		_auto_timer -= delta
		if _auto_timer <= 0.0:
			_auto_timer = 0.06
			_autopilot()
	# power-ups: decrementa e expira
	_tick_powerups(delta)
	# ímã: puxa moedas próximas
	if powerups.has("magnet"):
		_magnet_pull(delta)
	# reciclagem de chunks: o mais atrás vai para a frente
	_recycle_chunks()
	# câmera + HUD
	_follow_camera(delta)
	_tick_feedback(delta)
	_check_near_miss()
	hud.update(score, run_coins, distance, powerups, level, speed)
	if _dust:
		_dust.global_position = player.position + Vector3(0, 0.4, 1.6)
		_dust.emitting = running and not player.dead and speed > 10.0
	if invincible > 0.0:
		invincible -= delta


# ---------------- autopilot (modo demo) ----------------
## Autopilot (modo demo): olha as 3 pistas, mede a distância até a borda do
## próximo obstáculo de cada uma e decide: pular barreira, rolar sob viga ou
## trocar para a pista mais segura. Uma decisão a cada ~60 ms.
func _autopilot() -> void:
	if player.dead or powerups.has("jetpack") or powerups.has("hoverboard"):
		return
	var lookahead: float = player.speed * 2.4
	var my_lane: int = player.lane # pista comprometida (não o x em transição)
	var lane_edge := [INF, INF, INF] # distância efetiva até a borda do 1º obstáculo de cada pista
	var lane_kind := ["", "", ""]
	var lane_ms := [0.0, 0.0, 0.0] # move_speed do obstáculo mais próximo de cada pista
	for o in get_tree().get_nodes_in_group("obstacle"):
		if not o.visible:
			continue
		var gp: Vector3 = o.global_position
		var half_len := 6.0 if (o.kind == "train" or o.kind == "rooftrain") else (2.1 if o.kind == "flycar" else 0.4)
		var edge: float = (player.position.z - gp.z) - half_len # >0: ainda à frente
		if edge < -2.0 or edge > lookahead:
			continue # já passou (ou muito longe): não mascara o próximo
		var lane := clampi(int(round(gp.x / Chunk.LANE_W)) + 1, 0, 2)
		# distância efetiva: quanto o jogador ainda anda até colidir (o
		# obstáculo também se move em direção a ele)
		var eff: float = edge * player.speed / (player.speed + maxf(float(o.move_speed), 0.0))
		if eff < float(lane_edge[lane]):
			lane_edge[lane] = eff
			lane_kind[lane] = o.kind
			lane_ms[lane] = float(o.move_speed)
	var my_edge: float = float(lane_edge[my_lane])
	var my_kind: String = lane_kind[my_lane]
	if my_edge < lookahead:
		if my_kind == "beam":
			# rola para passar por baixo (rolar dura 0.75 s)
			if my_edge < 0.55 * player.speed and my_edge > -0.6:
				player.start_roll()
			return
		if my_kind == "barrier" or my_kind == "flycar":
			# pula: o ápice deve coincidir com o obstáculo (t < 0.36 s)
			# my_edge já é a distância que o jogador anda até colidir;
			# pula com o ápice coincidindo com o carro
			var t: float = my_edge / player.speed
			if t < 0.36 and t > 0.04 and player.can_jump():
				player.jump()
			return
		# trem (parado, em movimento ou trem-teto): escolhe a pista mais segura
		var target := my_lane
		var best := _lane_score(my_lane, my_lane, lane_edge, true)
		for lane in [0, 1, 2]:
			if lane == my_lane:
				continue
			var sc := _lane_score(lane, my_lane, lane_edge, false)
			if sc > best:
				best = sc
				target = lane
		if target != my_lane:
			var step := 1 if target > my_lane else -1
			var mid: int = my_lane + step
			# só entra na pista intermediária se não houver algo colado nela
			if float(lane_edge[mid]) > player.speed * 0.8:
				player.move_lane(step)
		return
	# caminho livre: busca power-up (só troca para pista segura)
	_seek_powerup(lookahead, my_lane, lane_edge)


## Pontua uma pista para o autopilot: pista livre vale mais; quanto mais longe
## o primeiro obstáculo, melhor; prefere a pista atual e vizinhas.
func _lane_score(lane: int, my_lane: int, lane_edge: Array, is_current: bool) -> float:
	var edge: float = float(lane_edge[lane])
	var sc: float
	if edge >= INF * 0.5:
		sc = 10000.0
	elif edge > player.speed * 2.0:
		sc = 4000.0 + edge
	else:
		sc = edge * 100.0
	if is_current:
		sc += 2500.0
	else:
		sc -= absf(float(lane - my_lane)) * 700.0
	return sc


func _seek_powerup(lookahead: float, my_lane: int, lane_edge: Array) -> void:
	var best: Node = null
	var best_dist := INF
	for p in get_tree().get_nodes_in_group("powerup"):
		if not p.visible:
			continue
		var rel: float = p.global_position.z - player.position.z
		if rel > 1.0 or rel < -lookahead:
			continue
		if -rel < best_dist:
			best = p
			best_dist = -rel
	if best == null:
		return
	var target := clampi(int(round(best.global_position.x / Chunk.LANE_W)) + 1, 0, 2)
	if target == my_lane:
		return
	var step := 1 if target > my_lane else -1
	var mid: int = my_lane + step
	# só troca se as pistas do caminho estiverem livres por perto
	if float(lane_edge[mid]) < player.speed * 1.6 or float(lane_edge[target]) < player.speed * 1.2:
		return
	player.move_lane(step)


## "QUASE!": passou por um obstáculo a <1 m (pulo/rolagem) sem morrer.
func _check_near_miss() -> void:
	for o in get_tree().get_nodes_in_group("obstacle"):
		if not o.visible or o.get("dead_area") or o.get("_passed_checked"):
			continue
		if player.position.z < o.global_position.z - 2.0: # já passou
			o.set("_passed_checked", true)
			var lat := absf(player.position.x - o.global_position.x)
			var cleared: bool = player.position.y > 1.2 if o.kind in ["barrier", "flycar"] else player.rolling
			if lat < 1.0 and cleared and not game_over:
				hud.toast("QUASE!")


func _follow_camera(delta: float) -> void:
	var target := player.position + Vector3(0, 4.2, 7.0)
	cam.position = cam.position.lerp(target, 1.0 - exp(-8.0 * delta))
	cam.look_at(player.position + Vector3(0, 1.2, -6.0), Vector3.UP)
	# screen shake: tremor curto que decai (impacto/batida)
	if _shake > 0.0:
		cam.position += Vector3(randf_range(-1.0, 1.0), randf_range(-1.0, 1.0), 0.0) * _shake * 0.25
		_shake = maxf(0.0, _shake - delta * 2.2)


# ---------------- feedback visual ----------------
func _tick_feedback(delta: float) -> void:
	# flash de tela (power-up/nível): decai rápido
	if _flash_alpha > 0.0:
		_flash_alpha = maxf(0.0, _flash_alpha - delta * 1.6)
		if _flash_rect:
			_flash_rect.color = Color(_flash_color.r, _flash_color.g, _flash_color.b, _flash_alpha)
	# popups "+N" subindo e desvanecendo
	var i := _popups.size() - 1
	while i >= 0:
		var p: Dictionary = _popups[i]
		p["life"] -= delta
		if p["life"] <= 0.0:
			p["label"].queue_free()
			_popups.remove_at(i)
		else:
			p["pos"].y -= 70.0 * delta
			p["label"].position = p["pos"]
			p["label"].modulate.a = clampf(p["life"] / 0.35, 0.0, 1.0)
		i -= 1


func _flash(amount: float, color: Color) -> void:
	_flash_alpha = maxf(_flash_alpha, amount)
	_flash_color = color


func _coin_burst(pos: Vector3) -> void:
	if _spark == null:
		return
	_spark.global_position = pos
	_spark.restart()


func _coin_popup(world_pos: Vector3, text: String, color: Color) -> void:
	if _popup_layer == null:
		return
	var l := Label.new()
	l.text = text
	l.add_theme_font_size_override("font_size", 32)
	l.add_theme_color_override("font_color", color)
	l.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.75))
	l.add_theme_constant_override("outline_size", 6)
	var p := cam.unproject_position(world_pos)
	l.position = p - Vector2(30, 40)
	_popup_layer.add_child(l)
	_popups.append({"label": l, "life": 0.7, "pos": p - Vector2(30, 40)})
	# limite: no máx. 8 popups vivos
	while _popups.size() > 8:
		var old: Dictionary = _popups.pop_front()
		old["label"].queue_free()


func _on_level_up(new_level: int, _reward: Dictionary) -> void:
	AudioManager.play_sfx("levelup")
	if hud:
		hud.levelup_popup(new_level)
	_flash(0.25, Color(1.0, 0.85, 0.2))


func _recycle_chunks() -> void:
	# encontra o chunk mais atrás do jogador (maior z)
	var oldest: Chunk = null
	for c in chunks:
		if oldest == null or c.position.z > oldest.position.z:
			oldest = c
	if player.position.z > oldest.position.z - CHUNK_LEN * 0.5 - 3.0:
		return # ainda não passou o suficiente
	chunk_counter += 1
	var diff := clampf(distance / DIFFICULTY_RANGE, 0.0, 1.0)
	var theme := _theme_for(chunk_counter)
	oldest.position.z -= CHUNK_COUNT * CHUNK_LEN
	oldest.populate(chunk_counter, diff, theme)
	_apply_theme_target(theme)
	if theme != _last_theme:
		_last_theme = theme
		if hud:
			hud.toast("🏙  " + CITY_NAMES[theme])


func _apply_theme_target(theme: int) -> void:
	_fog_target = THEME_FOG[theme]
	_density_target = THEME_DENSITY[theme]
	# céu troca com o tema (dia/manhã/noite)
	var pm := env.sky.sky_material as PanoramaSkyMaterial
	if pm and SKYBOXES.has(theme):
		var tex: Texture2D = load(SKYBOXES[theme])
		if tex:
			pm.panorama = tex


func _tick_powerups(delta: float) -> void:
	var to_remove := []
	for kind in powerups:
		powerups[kind] -= delta
		if powerups[kind] <= 0.0:
			to_remove.append(kind)
	for kind in to_remove:
		powerups.erase(kind)
		if kind == "jetpack":
			player.jetpack_active = false
		if kind == "sneakers":
			player.set_sneakers(false)
		if kind == "hoverboard":
			player.set_board_visual(false, Color.WHITE)


func _magnet_pull(delta: float) -> void:
	for coin in get_tree().get_nodes_in_group("coin"):
		if not coin.visible:
			continue
		# global_position: coin é filho do chunk (position local), player é global
		var to_player: Vector3 = player.position + Vector3(0, 0.8, 0) - coin.global_position
		if to_player.length() < 14.0:
			coin.global_position += to_player.normalized() * 30.0 * delta


# ---------------- colisões (chamadas por grupos) ----------------
func obstacle_hit(kind: String, _node: Node) -> void:
	if game_over or not running:
		return
	# transição de pista: só morre se estiver de fato na pista do obstáculo
	# (evita morte "fantasma" quando a cápsula roça a borda da área)
	if _node != null and absf(player.position.x - _node.global_position.x) > 0.8:
		return
	if invincible > 0.0 or powerups.has("jetpack"):
		return
	# viga: rolando por baixo = passou (feedback "QUASE!")
	if kind == "beam" and player.rolling:
		hud.toast("QUASE!")
		AudioManager.play_sfx("jump")
		return
	if powerups.has("hoverboard"):
		# hoverboard absorve uma batida (quebra e continua)
		powerups.erase("hoverboard")
		invincible = 1.2
		player.set_board_visual(false, Color.WHITE)
		_shake = 0.35
		AudioManager.play_sfx("board")
		AudioManager.vibrate(60)
		hud.toast("O hoverboard te salvou!")
		return
	_die()


func coin_collected(node: Node) -> void:
	run_coins += 1
	GameState.notify_progress("moedas", 1)
	var gain := 10 * (2 if powerups.has("double") else 1)
	score += gain
	GameState.add_xp(1) # 1 moeda = 1 XP
	AudioManager.play_sfx("coin")
	_coin_burst(node.global_position)
	_coin_popup(node.global_position, "+%d" % gain, Color(1.0, 0.85, 0.25))
	ObjPool.release(node)


func powerup_collected(kind: String, node: Node) -> void:
	if _dbg:
		print("[DBG] PU coletado: %s em %.0fm" % [kind, distance])
	AudioManager.play_sfx("powerup")
	AudioManager.vibrate(30)
	GameState.notify_progress("powerups", 1)
	hud.toast(PowerUp.label_for(kind).to_upper() + "!")
	_flash(0.18, Color(1, 1, 1))
	_coin_burst(node.global_position)
	match kind:
		"magnet":
			powerups["magnet"] = GameState.powerup_duration("ima", 6.0)
		"jetpack":
			powerups["jetpack"] = 5.0
			player.jetpack_active = true
		"hoverboard":
			powerups["hoverboard"] = GameState.hoverboard_duration()
			player.set_board_visual(true, GameState.HOVERBOARDS[GameState.selected_hoverboard]["cor"])
		"double":
			powerups["double"] = GameState.powerup_duration("multi", 8.0)
		"sneakers":
			powerups["sneakers"] = GameState.powerup_duration("tenis", 6.0)
			player.set_sneakers(true)
		"brainrot":
			# Brainrot: x3 de pontos por 8s (multiplica com o 2x e o bônus de nível)
			powerups["brainrot"] = 8.0
	ObjPool.release(node)


func _die() -> void:
	game_over = true
	running = false
	_shake = 0.6
	player.die()
	AudioManager.play_sfx("crash")
	AudioManager.play_sfx("gameover")
	AudioManager.vibrate(120)
	GameState.notify_progress("distancia", distance)
	# registro final (recordes/moedas/XP) acontece no placar; se o jogador
	# revive antes do placar aparecer, _show_gameover sai sem registrar
	get_tree().create_timer(0.7).timeout.connect(_show_gameover)
	if demo_mode:
		# no modo demo recomeça sozinho após mostrar o placar
		get_tree().create_timer(4.0).timeout.connect(_restart)


# ---------------- input: swipe + teclado ----------------
func _unhandled_input(event: InputEvent) -> void:
	if _tutorial_overlay and _tutorial_overlay.visible:
		return # tutorial consome o primeiro toque
	if game_over:
		return
	if event is InputEventScreenTouch:
		if event.pressed:
			_touching = true
			_touch_start = event.position
		else:
			_touching = false
			_handle_swipe(event.position - _touch_start)
	elif event is InputEventKey and event.pressed:
		match event.keycode:
			KEY_LEFT, KEY_A:
				player.move_lane(-1)
			KEY_RIGHT, KEY_D:
				player.move_lane(1)
			KEY_UP, KEY_W, KEY_SPACE:
				_do_jump()
			KEY_DOWN, KEY_S:
				player.start_roll()
				AudioManager.play_sfx("roll")
			KEY_ESCAPE:
				_toggle_pause(not get_tree().paused)
			KEY_B, KEY_H:
				_try_activate_board()


func _handle_swipe(delta: Vector2) -> void:
	if delta.length() < 40.0:
		# toque simples: duplo toque liga o hoverboard
		var now := Time.get_ticks_msec()
		if now - _last_tap_ms < 320:
			_try_activate_board()
			_last_tap_ms = -10000
		else:
			_last_tap_ms = now
		return
	if absf(delta.x) > absf(delta.y):
		player.move_lane(1 if delta.x > 0 else -1)
	elif delta.y < 0:
		_do_jump()
	else:
		player.start_roll()
		AudioManager.play_sfx("roll")


func _do_jump() -> void:
	if player.dead or player.jetpack_active:
		return
	player.jump()
	AudioManager.play_sfx("jump")
	GameState.notify_progress("pulos", 1)


## Ativa hoverboard do inventário (botão no HUD, tecla B/H ou duplo toque).
func _try_activate_board() -> void:
	if game_over or not running or player.dead:
		return
	if powerups.has("hoverboard") or powerups.has("jetpack"):
		return
	if GameState.boards <= 0:
		if hud:
			hud.toast("Sem hoverboards — compre na loja!")
		return
	GameState.boards -= 1
	GameState.save_game()
	var board_data: Dictionary = GameState.HOVERBOARDS[GameState.selected_hoverboard]
	powerups["hoverboard"] = GameState.hoverboard_duration()
	player.set_board_visual(true, board_data["cor"])
	AudioManager.play_sfx("board")
	AudioManager.vibrate(40)
	_flash(0.15, Color(0.3, 0.9, 1.0))
	hud.toast("🛹  HOVERBOARD!")


# ---------------- overlays ----------------
func _make_overlay(bg_alpha: float) -> Control:
	var layer := CanvasLayer.new()
	layer.layer = 50
	add_child(layer)
	var o := Control.new()
	o.set_anchors_preset(Control.PRESET_FULL_RECT)
	var dim := ColorRect.new()
	dim.color = Color(0, 0, 0, bg_alpha)
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	o.add_child(dim)
	layer.add_child(o)
	o.process_mode = Node.PROCESS_MODE_ALWAYS
	return o


func _show_tutorial() -> void:
	_tutorial_overlay = _make_overlay(0.72)
	var box := _center_box(_tutorial_overlay)
	var title := _label("COMO JOGAR", 44, Color(1, 0.85, 0.2))
	box.add_child(title)
	for line in ["← →  deslize para trocar de pista", "↑  deslize para cima: pular", "↓  deslize para baixo: rolar", "Colete moedas e power-ups!"]:
		box.add_child(_label(line, 26))
	var btn := _big_button("ENTENDI!")
	btn.pressed.connect(_close_tutorial)
	box.add_child(btn)
	AudioManager.play_sfx("click")
	if demo_mode:
		# no vídeo demo o tutorial fecha sozinho após 3 s
		get_tree().create_timer(3.0).timeout.connect(_close_tutorial)


func _close_tutorial() -> void:
	if _tutorial_overlay == null or not is_instance_valid(_tutorial_overlay):
		return
	_tutorial_overlay.queue_free()
	_tutorial_overlay = null
	GameState.tutorial_done = true
	GameState.save_game()
	player.frozen = false
	running = true


func _toggle_pause(pressed_pause: bool) -> void:
	if game_over:
		return
	get_tree().paused = pressed_pause
	if pressed_pause:
		AudioManager.play_sfx("click")
		if _pause_overlay:
			_pause_overlay.visible = true
			return
		_pause_overlay = _make_overlay(0.6)
		var box := _center_box(_pause_overlay)
		box.add_child(_label("PAUSADO", 48))
		var b_resume := _big_button("CONTINUAR")
		b_resume.pressed.connect(func(): _toggle_pause(false))
		box.add_child(b_resume)
		var b_restart := _big_button("RECOMEÇAR")
		b_restart.pressed.connect(_restart)
		box.add_child(b_restart)
		var b_menu := _big_button("MENU")
		b_menu.pressed.connect(func(): _loading_and_change("res://scenes/main_menu.tscn"))
		box.add_child(b_menu)
	else:
		if _pause_overlay:
			_pause_overlay.queue_free()
			_pause_overlay = null
		AudioManager.play_sfx("click")


func _restart() -> void:
	get_tree().paused = false
	_loading_and_change("")


## Mostra uma tela "CARREGANDO..." enquanto a próxima cena carrega (evita tela vazia).
func _loading_and_change(scene_path: String) -> void:
	var layer := CanvasLayer.new()
	layer.layer = 100
	var bg := ColorRect.new()
	bg.color = Color(0.07, 0.08, 0.12, 1.0)
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	layer.add_child(bg)
	var lb := Label.new()
	lb.text = "CARREGANDO..."
	lb.add_theme_font_size_override("font_size", 34)
	lb.add_theme_color_override("font_color", Color(1.0, 0.85, 0.25))
	lb.set_anchors_preset(Control.PRESET_FULL_RECT)
	lb.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	lb.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	layer.add_child(lb)
	get_tree().root.add_child(layer)
	get_tree().create_timer(0.3).timeout.connect(func():
		if is_instance_valid(layer):
			layer.queue_free())
	await get_tree().process_frame
	await get_tree().process_frame
	if scene_path == "":
		get_tree().reload_current_scene()
	else:
		get_tree().change_scene_to_file(scene_path)


func _show_gameover() -> void:
	if not game_over:
		return # reviveu antes do placar aparecer
	# registra progresso/recordes/ranking + XP pela distância
	GameState.register_run(distance, int(score), run_coins)
	GameState.add_xp(int(distance / 20.0))
	GameState.add_coins(run_coins)
	_gameover_overlay = _make_overlay(0.75)
	var box := _center_box(_gameover_overlay)
	box.add_child(_label("FIM DE CORRIDA", 46, Color(1, 0.4, 0.35)))
	var final_score := int(score)
	var is_record := final_score >= GameState.high_score and final_score > 0
	if is_record:
		box.add_child(_label("NOVO RECORDE!", 30, Color(1, 0.85, 0.2)))
	box.add_child(_label("Pontos: %d" % final_score, 30))
	box.add_child(_label("Distância: %d m" % int(distance), 26))
	box.add_child(_label("Moedas: %d" % run_coins, 26))
	box.add_child(_label("Recorde: %d" % GameState.high_score, 24, Color(0.8, 0.8, 0.9)))
	# revive com chave: continua no mesmo ponto, invencível 2.5s
	if GameState.keys > 0:
		var b_revive := _big_button("🔑  CONTINUAR ( %d )" % GameState.keys, Color(0.9, 0.65, 0.1))
		b_revive.pressed.connect(_revive)
		box.add_child(b_revive)
	var b_again := _big_button("JOGAR DE NOVO")
	b_again.pressed.connect(_restart)
	box.add_child(b_again)
	var b_menu := _big_button("MENU")
	b_menu.pressed.connect(func(): _loading_and_change("res://scenes/main_menu.tscn"))
	box.add_child(b_menu)
	# top 5 local no placar
	if not GameState.top_scores.is_empty():
		box.add_child(_label("TOP 5", 24, Color(0.9, 0.85, 0.6)))
		for i in GameState.top_scores.size():
			var e: Dictionary = GameState.top_scores[i]
			box.add_child(_label("%dº  %d pts  •  %d m" % [i + 1, int(e["score"]), int(e["dist"])], 20, Color(0.8, 0.82, 0.9)))


## Revive com 1 chave: mesmo ponto, invencível por 2.5s.
func _revive() -> void:
	if not GameState.use_key():
		return
	_used_revive = true
	if _gameover_overlay and is_instance_valid(_gameover_overlay):
		_gameover_overlay.queue_free()
	_gameover_overlay = null
	game_over = false
	running = true
	invincible = 2.5
	_shake = 0.3
	player.revive()
	AudioManager.play_sfx("revive")
	_flash(0.35, Color(1, 1, 1))
	hud.toast("🔑  DE VOLTA!")


# ---------------- helpers de UI ----------------
func _center_box(parent: Control) -> VBoxContainer:
	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	parent.add_child(center)
	var box := VBoxContainer.new()
	box.alignment = BoxContainer.ALIGNMENT_CENTER
	box.add_theme_constant_override("separation", 18)
	box.custom_minimum_size = Vector2(500, 0)
	center.add_child(box)
	return box


func _label(text: String, size: int, color := Color.WHITE) -> Label:
	var l := Label.new()
	l.text = text
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", color)
	l.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.7))
	l.add_theme_constant_override("outline_size", 6)
	return l


func _big_button(text: String, color := Color(0.15, 0.55, 0.95)) -> Button:
	var b := Button.new()
	b.text = text
	b.custom_minimum_size = Vector2(400, 92)
	b.add_theme_font_size_override("font_size", 30)
	var sb := StyleBoxFlat.new()
	sb.bg_color = color
	sb.set_corner_radius_all(18)
	b.add_theme_stylebox_override("normal", sb)
	var sb_hover := sb.duplicate()
	sb_hover.bg_color = Color(0.2, 0.65, 1.0)
	b.add_theme_stylebox_override("hover", sb_hover)
	var sb_press := sb.duplicate()
	sb_press.bg_color = Color(0.1, 0.4, 0.75)
	b.add_theme_stylebox_override("pressed", sb_press)
	return b