extends Control
## Loja — abas: Personagens | Hoverboards | Upgrades | Missões diárias.
## Compras gastam moedas de GameState; tudo persiste via save.cfg.

var _tab_container: TabContainer
var _coins_label: Label
var _info_label: Label

const KENNEY_FONT := "res://assets/kenney/ui/fonts/Kenney Future.ttf"
var _char_list: ScrollContainer
var _board_list: ScrollContainer
var _upg_list: ScrollContainer
var _mission_list: ScrollContainer


func _ready() -> void:
	var th := Theme.new()
	var f: FontFile = load(KENNEY_FONT)
	if f:
		th.default_font = f
	theme = th
	var bg := ColorRect.new()
	bg.color = Color(0.10, 0.12, 0.20)
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(bg)
	_build_ui()
	GameState.coins_changed.connect(func(_c): _rebuild_all())
	AudioManager.play_music()


func _build_ui() -> void:
	var margin := MarginContainer.new()
	margin.set_anchors_preset(Control.PRESET_FULL_RECT)
	margin.add_theme_constant_override("margin_left", 16)
	margin.add_theme_constant_override("margin_top", 20)
	margin.add_theme_constant_override("margin_right", 16)
	margin.add_theme_constant_override("margin_bottom", 20)
	add_child(margin)

	var root := VBoxContainer.new()
	root.add_theme_constant_override("separation", 12)
	margin.add_child(root)

	# topo: moedas + voltar
	var top := HBoxContainer.new()
	root.add_child(top)
	_coins_label = Label.new()
	_coins_label.text = "● %d" % GameState.coins
	_coins_label.add_theme_font_size_override("font_size", 36)
	_coins_label.add_theme_color_override("font_color", Color(1.0, 0.85, 0.25))
	_coins_label.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.7))
	_coins_label.add_theme_constant_override("outline_size", 6)
	_coins_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top.add_child(_coins_label)
	_info_label = Label.new()
	_info_label.add_theme_font_size_override("font_size", 22)
	_info_label.add_theme_color_override("font_color", Color(0.85, 0.75, 0.95))
	_info_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	top.add_child(_info_label)
	var b_back := Button.new()
	b_back.text = "VOLTAR"
	b_back.custom_minimum_size = Vector2(180, 72)
	b_back.add_theme_font_size_override("font_size", 24)
	b_back.pressed.connect(func():
		AudioManager.play_sfx("click")
		get_tree().change_scene_to_file("res://scenes/main_menu.tscn"))
	top.add_child(b_back)

	# abas
	_tab_container = TabContainer.new()
	_tab_container.tab_min_width = 120
	_tab_container.size_flags_vertical = Control.SIZE_EXPAND_FILL
	root.add_child(_tab_container)

	_char_list = _scroll_list()
	_tab_container.add_child(_char_list)
	_board_list = _scroll_list()
	_tab_container.add_child(_board_list)
	_upg_list = _scroll_list()
	_tab_container.add_child(_upg_list)
	_mission_list = _scroll_list()
	_tab_container.add_child(_mission_list)

	GameState.mission_completed.connect(func(_m, _r): _rebuild_missions())
	_rebuild_all()


func _scroll_list() -> ScrollContainer:
	var sc := ScrollContainer.new()
	sc.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	var v := VBoxContainer.new()
	v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	v.add_theme_constant_override("separation", 12)
	sc.add_child(v)
	return sc


func _list_root(sc: ScrollContainer) -> VBoxContainer:
	return sc.get_child(0) as VBoxContainer


# ---------------- reconstrução das abas ----------------
func _rebuild_all() -> void:
	_coins_label.text = "● %d" % GameState.coins
	_info_label.text = "Nível %d  •  🔑 %d  •  🛹 %d" % [GameState.player_level, GameState.keys, GameState.boards]
	_rebuild_characters()
	_rebuild_hoverboards()
	_rebuild_upgrades()
	_rebuild_missions()


func _rebuild_characters() -> void:
	var root := _list_root(_char_list)
	for c in root.get_children():
		c.queue_free()
	for id: String in GameState.CHARACTERS:
		var data: Dictionary = GameState.CHARACTERS[id]
		var owned := id in GameState.unlocked_characters
		var selected := id == GameState.selected_character
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 16)
		root.add_child(row)
		# ícone: quadrado com a cor do personagem
		var icon := ColorRect.new()
		icon.custom_minimum_size = Vector2(72, 72)
		icon.color = data["cor"]
		row.add_child(icon)
		var name := Label.new()
		name.text = "%s%s" % [data["nome"], "  (em uso)" if selected else ""]
		name.add_theme_font_size_override("font_size", 28)
		name.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(name)
		var btn := Button.new()
		btn.custom_minimum_size = Vector2(200, 72)
		btn.add_theme_font_size_override("font_size", 24)
		if selected:
			btn.text = "USANDO"
			btn.disabled = true
		elif owned:
			btn.text = "SELECIONAR"
			btn.pressed.connect(func():
				AudioManager.play_sfx("click")
				GameState.select_character(id)
				_rebuild_characters())
		else:
			var req: int = GameState.char_level_req(id)
			if GameState.player_level < req:
				btn.text = "🔒 NÍVEL %d" % req
				btn.disabled = true
			else:
				btn.text = "COMPRAR  ● %d" % int(data["preco"])
				btn.pressed.connect(func(): _try_buy_char(id))
		row.add_child(btn)


func _try_buy_char(id: String) -> void:
	var price: int = int(GameState.CHARACTERS[id]["preco"])
	if GameState.coins < price:
		_toast("Moedas insuficientes!")
		return
	if GameState.buy_character(id):
		AudioManager.play_sfx("buy")
		_rebuild_all()
	else:
		_toast("Compra falhou!")


func _rebuild_hoverboards() -> void:
	var root := _list_root(_board_list)
	for c in root.get_children():
		c.queue_free()
	for id: String in GameState.HOVERBOARDS:
		var data: Dictionary = GameState.HOVERBOARDS[id]
		var owned := id in GameState.unlocked_hoverboards
		var selected := id == GameState.selected_hoverboard
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 16)
		root.add_child(row)
		var icon := ColorRect.new()
		icon.custom_minimum_size = Vector2(72, 72)
		icon.color = data["cor"]
		row.add_child(icon)
		var bonus: float = data.get("bonus", 0.0)
		var name := Label.new()
		name.text = "%s  (+%.0fs)  %s" % [data["nome"], bonus, "(em uso)" if selected else ""]
		name.add_theme_font_size_override("font_size", 26)
		if data.get("nivel", 1) > 1:
			name.text += "  [requer nível %d]" % int(data["nivel"])
		name.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(name)
		var btn := Button.new()
		btn.custom_minimum_size = Vector2(200, 72)
		btn.add_theme_font_size_override("font_size", 24)
		if selected:
			btn.text = "USANDO"
			btn.disabled = true
		elif owned:
			btn.text = "SELECIONAR"
			btn.pressed.connect(func():
				AudioManager.play_sfx("click")
				GameState.select_hoverboard(id)
				_rebuild_hoverboards())
		else:
			var req: int = GameState.board_level_req(id)
			if GameState.player_level < req:
				btn.text = "🔒 NÍVEL %d" % req
				btn.disabled = true
			else:
				btn.text = "COMPRAR  ● %d  (+1 no inventário)" % int(data["preco"])
				btn.pressed.connect(func(): _try_buy_board(id))
		row.add_child(btn)


func _try_buy_board(id: String) -> void:
	var price: int = int(GameState.HOVERBOARDS[id]["preco"])
	if GameState.coins < price:
		_toast("Moedas insuficientes!")
		return
	if GameState.buy_hoverboard(id):
		AudioManager.play_sfx("buy")
		_rebuild_all()


func _rebuild_upgrades() -> void:
	var root := _list_root(_upg_list)
	for c in root.get_children():
		c.queue_free()
	for key: String in GameState.UPGRADES:
		var data: Dictionary = GameState.UPGRADES[key]
		var lvl: int = int(GameState.upgrades[key])
		var cost := GameState.upgrade_cost(key)
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 16)
		root.add_child(row)
		var col := VBoxContainer.new()
		col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(col)
		var name := Label.new()
		name.text = "%s — nível %d/3" % [data["nome"], lvl]
		name.add_theme_font_size_override("font_size", 26)
		col.add_child(name)
		var desc := Label.new()
		desc.text = data["desc"]
		desc.add_theme_font_size_override("font_size", 20)
		desc.add_theme_color_override("font_color", Color(0.75, 0.78, 0.85))
		col.add_child(desc)
		var btn := Button.new()
		btn.custom_minimum_size = Vector2(240, 72)
		btn.add_theme_font_size_override("font_size", 24)
		if cost < 0:
			btn.text = "MÁXIMO"
			btn.disabled = true
		else:
			btn.text = "MELHORAR  ● %d" % cost
			btn.pressed.connect(func(): _try_upgrade(key))
		row.add_child(btn)


func _try_upgrade(key: String) -> void:
	var cost := GameState.upgrade_cost(key)
	if GameState.coins < cost:
		_toast("Moedas insuficientes!")
		return
	if GameState.buy_upgrade(key):
		AudioManager.play_sfx("buy")
		_rebuild_all()


func _rebuild_missions() -> void:
	var root := _list_root(_mission_list)
	for c in root.get_children():
		c.queue_free()
	for m: Dictionary in GameState.missions:
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 16)
		root.add_child(row)
		var col := VBoxContainer.new()
		col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(col)
		var desc := Label.new()
		desc.text = m["desc"]
		desc.add_theme_font_size_override("font_size", 26)
		col.add_child(desc)
		var prog := ProgressBar.new()
		prog.custom_minimum_size = Vector2(0, 26)
		prog.min_value = 0.0
		prog.max_value = float(m["target"])
		prog.value = float(m["progress"])
		prog.show_percentage = false
		col.add_child(prog)
		var status := Label.new()
		status.text = "✓ Concluída!  (+%d ●)" % int(m["reward"]) if m["done"] \
			else "%.0f / %s   recompensa: ● %d" % [float(m["progress"]), m["target"], int(m["reward"])]
		status.add_theme_font_size_override("font_size", 20)
		status.add_theme_color_override("font_color",
			Color(0.4, 1.0, 0.55) if m["done"] else Color(0.8, 0.82, 0.9))
		col.add_child(status)


# ---------------- toast de aviso ----------------
var _toast_label: Label
var _toast_timer := 0.0

func _process(delta: float) -> void:
	if _toast_timer > 0.0:
		_toast_timer -= delta
		if _toast_label:
			_toast_label.modulate.a = clampf(_toast_timer / 0.4, 0.0, 1.0)
		if _toast_timer <= 0.0 and _toast_label:
			_toast_label.visible = false


func _toast(text: String) -> void:
	if _toast_label == null or not is_instance_valid(_toast_label):
		_toast_label = Label.new()
		_toast_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		_toast_label.set_anchors_preset(Control.PRESET_CENTER_TOP)
		_toast_label.position = Vector2(360, 120)
		_toast_label.add_theme_font_size_override("font_size", 30)
		_toast_label.add_theme_color_override("font_color", Color(1, 0.5, 0.4))
		_toast_label.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.8))
		_toast_label.add_theme_constant_override("outline_size", 7)
		add_child(_toast_label)
	_toast_label.text = text
	_toast_label.visible = true
	_toast_timer = 1.6
	AudioManager.play_sfx("click")