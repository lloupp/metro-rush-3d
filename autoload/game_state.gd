extends Node
## GameState — estado global persistente (autoload).
## Moedas, recordes, desbloqueios, missões diárias e configurações.
## Salvo em user://save.cfg via ConfigFile.

signal coins_changed(amount: int)
signal mission_completed(mission: Dictionary, reward: int)
signal level_up(new_level: int, reward: Dictionary)
signal daily_bonus(info: Dictionary)

const SAVE_PATH := "user://save.cfg"

# ---------------- Catálogos ----------------
const CHARACTERS := {
	"corredor": {"nome": "Zé do Trilho", "cor": Color(1.0, 0.55, 0.15), "preco": 0},
	"vermelho": {"nome": "Vermelho", "cor": Color(0.9, 0.2, 0.25), "preco": 500},
	"eletrico": {"nome": "Elétrico", "cor": Color(0.2, 0.75, 1.0), "preco": 1200, "nivel": 2},
	"dourado": {"nome": "Dourado", "cor": Color(1.0, 0.85, 0.25), "preco": 2500, "nivel": 4},
	# Brainrot (jan/fev 2025, TikTok): nomes absurdos, cores marcantes
	"tralalero": {"nome": "Tralalero Tralala 🦈", "cor": Color(0.25, 0.55, 1.0), "preco": 1500, "nivel": 3},
	"bombardiro": {"nome": "Bombardiro Crocodilo 🐊", "cor": Color(0.35, 0.75, 0.25), "preco": 2000, "nivel": 4},
	"tung": {"nome": "Tung Tung Tung Sahur 🥁", "cor": Color(0.65, 0.45, 0.25), "preco": 1800, "nivel": 3},
	"ballerina": {"nome": "Ballerina Cappuccina ☕", "cor": Color(1.0, 0.55, 0.75), "preco": 1600, "nivel": 3},
	"chimpanzini": {"nome": "Chimpanzini Bananini 🍌", "cor": Color(1.0, 0.85, 0.1), "preco": 1200, "nivel": 2},
}
const HOVERBOARDS := {
	"basico": {"nome": "Básico", "cor": Color(0.4, 0.9, 0.5), "preco": 0, "bonus": 0.0},
	"neon": {"nome": "Neon", "cor": Color(1.0, 0.3, 0.9), "preco": 400, "bonus": 2.0},
	"cromo": {"nome": "Cromo", "cor": Color(0.8, 0.85, 0.95), "preco": 900, "bonus": 4.0, "nivel": 3},
}
const MYSTERY_PRICE := 500
const UPGRADES := {
	"ima": {"nome": "Duração do Ímã", "desc": "+2s de duração por nível"},
	"multi": {"nome": "Duração do 2x Pontos", "desc": "+2.5s de duração por nível"},
	"tenis": {"nome": "Duração do Super Tênis", "desc": "+2s de duração por nível"},
}
const UPGRADE_COSTS := [200, 500, 1000]

const MISSION_POOL := [
	{"id": "dist300", "desc": "Corra 300 m em uma partida", "type": "distancia", "target": 300.0, "reward": 100},
	{"id": "dist600", "desc": "Corra 600 m em uma partida", "type": "distancia", "target": 600.0, "reward": 180},
	{"id": "moedas40", "desc": "Colete 40 moedas", "type": "moedas", "target": 40, "reward": 120},
	{"id": "moedas80", "desc": "Colete 80 moedas", "type": "moedas", "target": 80, "reward": 200},
	{"id": "powerups3", "desc": "Use 3 power-ups", "type": "powerups", "target": 3, "reward": 120},
	{"id": "pulos20", "desc": "De 20 saltos", "type": "pulos", "target": 20, "reward": 90},
]

# ---------------- Estado persistente ----------------
var coins: int = 0
var high_score: int = 0
var best_distance: float = 0.0
var total_runs: int = 0
var unlocked_characters: Array = ["corredor"]
var selected_character: String = "corredor"
var unlocked_hoverboards: Array = ["basico"]
var selected_hoverboard: String = "basico"
var upgrades: Dictionary = {"ima": 1, "multi": 1, "tenis": 1}

# Chaves (reviver), inventário de boards, ranking local top 5
var keys: int = 0
var boards: int = 0
var top_scores: Array = [] # [{"score": int, "dist": float, "coins": int, "char": String}]

# Sistema de níveis por XP (1 moeda = 1 XP; bônus por pontos no fim da partida)
var player_level: int = 1
var player_xp: int = 0

# ---------------- Configurações ----------------
var music_volume: float = 0.8
var sfx_volume: float = 0.8
var vibration_on: bool = true
var tutorial_done: bool = false

# ---------------- Missões diárias ----------------
# Cada missão: {id, desc, type, target, reward, progress, done}
var missions: Array = []
var missions_date: String = ""
var last_login: String = ""
var daily_pending: Dictionary = {} # lido pelo menu ao abrir (sinal dispara antes do menu existir)


func _ready() -> void:
	load_game()
	_refresh_missions_if_needed()
	_check_daily_bonus()


# ---------------- Persistência ----------------
func save_game() -> void:
	var cf := ConfigFile.new()
	cf.set_value("progresso", "coins", coins)
	cf.set_value("progresso", "high_score", high_score)
	cf.set_value("progresso", "best_distance", best_distance)
	cf.set_value("progresso", "total_runs", total_runs)
	cf.set_value("progresso", "unlocked_characters", unlocked_characters)
	cf.set_value("progresso", "selected_character", selected_character)
	cf.set_value("progresso", "unlocked_hoverboards", unlocked_hoverboards)
	cf.set_value("progresso", "selected_hoverboard", selected_hoverboard)
	cf.set_value("progresso", "upgrades", upgrades)
	cf.set_value("progresso", "keys", keys)
	cf.set_value("progresso", "boards", boards)
	cf.set_value("progresso", "top_scores", top_scores)
	cf.set_value("progresso", "player_level", player_level)
	cf.set_value("progresso", "player_xp", player_xp)
	cf.set_value("progresso", "last_login", last_login)
	cf.set_value("config", "music_volume", music_volume)
	cf.set_value("config", "sfx_volume", sfx_volume)
	cf.set_value("config", "vibration_on", vibration_on)
	cf.set_value("config", "tutorial_done", tutorial_done)
	cf.set_value("missoes", "date", missions_date)
	cf.set_value("missoes", "data", missions)
	cf.save(SAVE_PATH)


func load_game() -> void:
	var cf := ConfigFile.new()
	if cf.load(SAVE_PATH) != OK:
		return
	coins = cf.get_value("progresso", "coins", 0)
	high_score = cf.get_value("progresso", "high_score", 0)
	best_distance = cf.get_value("progresso", "best_distance", 0.0)
	total_runs = cf.get_value("progresso", "total_runs", 0)
	unlocked_characters = cf.get_value("progresso", "unlocked_characters", ["corredor"])
	selected_character = cf.get_value("progresso", "selected_character", "corredor")
	unlocked_hoverboards = cf.get_value("progresso", "unlocked_hoverboards", ["basico"])
	selected_hoverboard = cf.get_value("progresso", "selected_hoverboard", "basico")
	var upg: Dictionary = cf.get_value("progresso", "upgrades", {})
	for key in upgrades:
		upgrades[key] = int(upg.get(key, 1))
	keys = cf.get_value("progresso", "keys", 0)
	boards = cf.get_value("progresso", "boards", 0)
	var ts: Array = cf.get_value("progresso", "top_scores", [])
	top_scores.clear()
	for s in ts:
		if s is Dictionary:
			top_scores.append(s)
	player_level = maxi(1, cf.get_value("progresso", "player_level", 1))
	player_xp = maxi(0, cf.get_value("progresso", "player_xp", 0))
	last_login = cf.get_value("progresso", "last_login", "")
	music_volume = cf.get_value("config", "music_volume", 0.8)
	sfx_volume = cf.get_value("config", "sfx_volume", 0.8)
	vibration_on = cf.get_value("config", "vibration_on", true)
	tutorial_done = cf.get_value("config", "tutorial_done", false)
	missions_date = cf.get_value("missoes", "date", "")
	var data: Array = cf.get_value("missoes", "data", [])
	missions.clear()
	for m in data:
		if m is Dictionary:
			missions.append(m)


# ---------------- Missões diárias ----------------
func _refresh_missions_if_needed() -> void:
	var today := Time.get_date_string_from_system()
	if missions_date == today and not missions.is_empty():
		return
	missions_date = today
	var rng := RandomNumberGenerator.new()
	rng.seed = today.hash()
	var pool := MISSION_POOL.duplicate(true)
	# embaralhamento determinístico (Fisher-Yates com rng do dia)
	for i in range(pool.size() - 1, 0, -1):
		var j := rng.randi_range(0, i)
		var tmp = pool[i]
		pool[i] = pool[j]
		pool[j] = tmp
	missions.clear()
	for i in 3:
		var m: Dictionary = pool[i].duplicate(true)
		m["progress"] = 0.0
		m["done"] = false
		missions.append(m)
	save_game()


## Atualiza o progresso das missões do tipo informado.
## "distancia" usa o MAIOR valor da partida; os demais acumulam.
## Retorna o total de moedas de recompensa concedidas (0 se nenhuma).
func notify_progress(type: String, amount: float) -> int:
	var reward_total := 0
	for m in missions:
		if m["done"]:
			continue
		if m["type"] != type:
			continue
		if type == "distancia":
			m["progress"] = maxf(float(m["progress"]), amount)
		else:
			m["progress"] = float(m["progress"]) + amount
		if float(m["progress"]) >= float(m["target"]):
			m["done"] = true
			m["progress"] = m["target"]
			coins += int(m["reward"])
			reward_total += int(m["reward"])
			mission_completed.emit(m, int(m["reward"]))
	if reward_total > 0:
		coins_changed.emit(coins)
		save_game()
	return reward_total


# ---------------- Compras ----------------
func buy_character(id: String) -> bool:
	if id in unlocked_characters:
		return false
	var price: int = int(CHARACTERS[id]["preco"])
	if coins < price or player_level < char_level_req(id):
		return false
	coins -= price
	unlocked_characters.append(id)
	selected_character = id
	coins_changed.emit(coins)
	save_game()
	return true


func select_character(id: String) -> void:
	if id in unlocked_characters:
		selected_character = id
		save_game()


func board_level_req(id: String) -> int:
	return int(HOVERBOARDS[id].get("nivel", 1))

func char_level_req(id: String) -> int:
	return int(CHARACTERS[id].get("nivel", 1))

func buy_hoverboard(id: String) -> bool:
	if id in unlocked_hoverboards:
		return false
	var price: int = int(HOVERBOARDS[id]["preco"])
	if coins < price or player_level < board_level_req(id):
		return false
	coins -= price
	unlocked_hoverboards.append(id)
	boards += 1 # comprar também adiciona uma unidade ao inventário
	selected_hoverboard = id
	coins_changed.emit(coins)
	save_game()
	return true


func select_hoverboard(id: String) -> void:
	if id in unlocked_hoverboards:
		selected_hoverboard = id
		save_game()


func upgrade_cost(key: String) -> int:
	var lvl: int = int(upgrades[key])
	if lvl >= 3:
		return -1
	return UPGRADE_COSTS[lvl - 1]


func buy_upgrade(key: String) -> bool:
	var cost := upgrade_cost(key)
	if cost < 0 or coins < cost:
		return false
	coins -= cost
	upgrades[key] = int(upgrades[key]) + 1
	coins_changed.emit(coins)
	save_game()
	return true


func add_coins(amount: int) -> void:
	coins += amount
	coins_changed.emit(coins)
	save_game()


## Chamado ao fim de cada partida.
func register_run(distance: float, score: int, run_coins: int = 0) -> void:
	total_runs += 1
	if score > high_score:
		high_score = score
	best_distance = maxf(best_distance, distance)
	# ranking local: top 5 por pontuação
	top_scores.append({"score": score, "dist": distance, "coins": run_coins, "char": selected_character})
	top_scores.sort_custom(func(a, b): return int(a["score"]) > int(b["score"]))
	while top_scores.size() > 5:
		top_scores.pop_back()
	save_game()

# ---------------- Sistema de níveis (XP por moedas/pontos) ----------------
## XP necessário para sair do nível informado.
func xp_needed(level: int = -1) -> int:
	if level < 0:
		level = player_level
	return 100 + (level - 1) * 60

## Adiciona XP (retorna quantos níveis subiram). Recompensa moedas + chave.
func add_xp(amount: int) -> int:
	if amount <= 0:
		return 0
	player_xp += amount
	var levels_gained := 0
	while player_xp >= xp_needed():
		player_xp -= xp_needed()
		player_level += 1
		levels_gained += 1
		var reward := {"coins": 80 + player_level * 20, "keys": 0}
		if player_level % 3 == 0:
			reward["keys"] = 1
		coins += int(reward["coins"])
		keys += int(reward["keys"])
		level_up.emit(player_level, reward)
	if levels_gained > 0:
		coins_changed.emit(coins)
		save_game() # persiste só ao subir de nível (evita escrever o cfg a cada moeda)
	return levels_gained

## Bônus de score por nível do jogador (+2% por nível, teto +50%).
func level_score_bonus() -> float:
	return 1.0 + minf(0.5, float(player_level - 1) * 0.02)

# ---------------- Caixa misteriosa ----------------
## Gasta 500 moedas e devolve o prêmios: {"coins": n} | {"keys": n} | {"board": id}.
func open_mystery() -> Dictionary:
	if coins < MYSTERY_PRICE:
		return {}
	coins -= MYSTERY_PRICE
	var rng := RandomNumberGenerator.new()
	rng.randomize()
	var roll := rng.randf()
	var result: Dictionary = {}
	if roll < 0.5:
		var c := rng.randi_range(3, 9) * 100 # 300..900
		result = {"coins": c}
		coins += c
	elif roll < 0.8:
		result = {"keys": 1}
		keys += 1
	else:
		var options := unlocked_hoverboards.duplicate()
		var id: String = options[rng.randi_range(0, options.size() - 1)]
		result = {"board": id}
		boards += 1
	coins_changed.emit(coins)
	save_game()
	return result

# ---------------- Recompensa diária ----------------
## Chama no load: se o dia mudou desde o último login, dá moedas + 1 chave.
func _check_daily_bonus() -> void:
	var today := Time.get_date_string_from_system()
	if last_login == today:
		return
	last_login = today
	var bonus := {"coins": 150 + 50 * (player_level - 1), "keys": 1}
	coins += int(bonus["coins"])
	keys += int(bonus["keys"])
	coins_changed.emit(coins)
	save_game()
	daily_pending = bonus
	daily_bonus.emit(bonus)

# ---------------- Chaves ----------------
func use_key() -> bool:
	if keys <= 0:
		return false
	keys -= 1
	save_game()
	return true


# ---------------- Durações de power-ups ----------------
func hoverboard_duration() -> float:
	# única fonte de duração: inventário e power-up coletado usam o mesmo valor
	return 30.0 + float(HOVERBOARDS[selected_hoverboard].get("bonus", 0.0))


func powerup_duration(key: String, base: float) -> float:
	var lvl: int = int(upgrades.get(key, 1))
	return base + float(lvl - 1) * 2.0