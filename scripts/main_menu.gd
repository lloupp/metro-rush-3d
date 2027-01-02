extends Control
## Menu principal — título, moedas/recorde, botões grandes e overlay de
## configurações (volume de música/SFX, vibração). UI construída por código.

var coins_label: Label
var record_label: Label
var _settings_overlay: Control
var _settings_layer: CanvasLayer
var _xp_label: Label
var _xp_bar: ProgressBar
var _keys_label: Label
var _rank_box: VBoxContainer
var _mission_box: VBoxContainer
var _update_btn: Button
var _badge: Label

const KENNEY_FONT := "res://assets/kenney/ui/fonts/Kenney Future.ttf"
const UPDATE_ICON := "res://assets/kenney/ui/icons/icon_repeat_light.png"


func _ready() -> void:
	var th := Theme.new()
	var f: FontFile = load(KENNEY_FONT)
	if f:
		th.default_font = f
	theme = th
	# cor de fundo (o jogo 3D não está aqui; usa um gradiente simples)
	var bg := ColorRect.new()
	bg.color = Color(0.10, 0.12, 0.20)
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(bg)
	_build_ui()
	# bônus diário de login (ganho no autoload antes do menu existir)
	if not GameState.daily_pending.is_empty():
		var d: Dictionary = GameState.daily_pending
		GameState.daily_pending = {}
		_toast("🎁 BÔNUS DIÁRIO: +%d ●  +%d 🔑" % [int(d.get("coins", 0)), int(d.get("keys", 0))], Color(0.4, 1.0, 0.6))
		AudioManager.play_sfx("buy")


func _build_ui() -> void:
	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(center)
	var box := VBoxContainer.new()
	box.alignment = BoxContainer.ALIGNMENT_CENTER
	box.add_theme_constant_override("separation", 20)
	box.custom_minimum_size = Vector2(440, 0)
	center.add_child(box)

	# título
	var title := _label("METRO RUSH", 72, Color(1.0, 0.85, 0.2))
	box.add_child(title)
	var sub := _label("corrida infinita 3D", 26, Color(0.75, 0.8, 0.95))
	box.add_child(sub)
	box.add_child(_spacer(10))

	coins_label = _label("● 0", 32, Color(1.0, 0.85, 0.25))
	box.add_child(coins_label)
	record_label = _label("Recorde: 0", 24, Color(0.8, 0.8, 0.9))
	box.add_child(record_label)
	# perfil: nível + barra de XP + chaves
	_xp_label = _label("NÍVEL 1", 22, Color(0.55, 0.95, 1.0))
	box.add_child(_xp_label)
	_xp_bar = ProgressBar.new()
	_xp_bar.custom_minimum_size = Vector2(420, 16)
	_xp_bar.show_percentage = false
	_xp_bar.min_value = 0.0
	box.add_child(_xp_bar)
	_keys_label = _label("🔑 0", 22, Color(0.95, 0.8, 0.4))
	box.add_child(_keys_label)
	box.add_child(_spacer(8))
	# missões do dia (resumo com barras)
	_mission_box = VBoxContainer.new()
	_mission_box.add_theme_constant_override("separation", 6)
	box.add_child(_mission_box)
	box.add_child(_spacer(4))
	# ranking local top 5
	_rank_box = VBoxContainer.new()
	_rank_box.alignment = BoxContainer.ALIGNMENT_CENTER
	box.add_child(_rank_box)
	box.add_child(_spacer(10))

	var b_play := _big_button("▶  JOGAR", Color(0.2, 0.75, 0.35))
	b_play.pressed.connect(_on_play)
	box.add_child(b_play)

	var b_shop := _big_button("LOJA", Color(0.15, 0.55, 0.95))
	b_shop.pressed.connect(_on_shop)
	box.add_child(b_shop)

	var b_settings := _big_button("CONFIGURAÇÕES", Color(0.45, 0.45, 0.55))
	b_settings.pressed.connect(_on_settings)
	box.add_child(b_settings)

	# caixa misteriosa (500 moedas)
	var b_mystery := _big_button("🎁  MISTÉRIO  ● %d" % GameState.MYSTERY_PRICE, Color(0.75, 0.35, 0.85))
	b_mystery.pressed.connect(_on_mystery)
	box.add_child(b_mystery)

	# rodapé: botão de atualização (UpdateManager é opcional)
	var footer := HBoxContainer.new()
	footer.alignment = BoxContainer.ALIGNMENT_CENTER
	footer.add_theme_constant_override("separation", 12)
	box.add_child(footer)
	_update_btn = Button.new()
	_update_btn.text = "⟳ ATUALIZAR"
	_update_btn.custom_minimum_size = Vector2(260, 64)
	_update_btn.add_theme_font_size_override("font_size", 24)
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.2, 0.45, 0.55)
	sb.set_corner_radius_all(16)
	_update_btn.add_theme_stylebox_override("normal", sb)
	_update_btn.pressed.connect(_on_update)
	footer.add_child(_update_btn)
	_badge = _label("NOVA VERSÃO!", 20, Color(1.0, 0.5, 0.3))
	_badge.visible = false
	footer.add_child(_badge)

	GameState.coins_changed.connect(func(_c): _refresh())
	if has_node("/root/UpdateManager"):
		var um := get_node("/root/UpdateManager")
		if um.has_signal("update_available") and not um.update_available.is_connected(_on_update_available):
			um.update_available.connect(_on_update_available)
	_refresh()
	AudioManager.play_music()
	# modo demo: entra na corrida sozinho após mostrar o menu
	if OS.get_environment("METRO_DEMO") == "1":
		get_tree().create_timer(4.0).timeout.connect(_on_play)


func _refresh() -> void:
	coins_label.text = "● %d" % GameState.coins
	record_label.text = "Recorde: %d   •   Melhor distância: %d m" % [
		GameState.high_score, int(GameState.best_distance)]
	_xp_label.text = "NÍVEL %d  (%d/%d XP)" % [GameState.player_level, GameState.player_xp, GameState.xp_needed()]
	_xp_bar.max_value = float(GameState.xp_needed())
	_xp_bar.value = float(GameState.player_xp)
	_keys_label.text = "🔑 %d   •   🛹 %d" % [GameState.keys, GameState.boards]
	# missões do dia
	for c in _mission_box.get_children():
		c.queue_free()
	for m: Dictionary in GameState.missions:
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 10)
		row.custom_minimum_size = Vector2(460, 0)
		_mission_box.add_child(row)
		var lb := _label("• " + str(m.get("desc", "")), 18, Color(0.78, 0.8, 0.88))
		lb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		lb.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
		row.add_child(lb)
		var pb := ProgressBar.new()
		pb.custom_minimum_size = Vector2(110, 14)
		pb.show_percentage = false
		pb.min_value = 0.0
		pb.max_value = float(m.get("target", 1))
		pb.value = float(m.get("progress", 0.0))
		row.add_child(pb)
	# ranking top 5
	for c in _rank_box.get_children():
		c.queue_free()
	if not GameState.top_scores.is_empty():
		_rank_box.add_child(_label("— TOP 5 —", 20, Color(0.9, 0.85, 0.6)))
		for i in GameState.top_scores.size():
			var e: Dictionary = GameState.top_scores[i]
			_rank_box.add_child(_label("%dº  %d pts  •  %d m" % [i + 1, int(e.get("score", 0)), int(e.get("dist", 0.0))], 18, Color(0.75, 0.78, 0.85)))


func _on_mystery() -> void:
	var result := GameState.open_mystery()
	if result.is_empty():
		_toast("Moedas insuficientes! (custo %d ●)" % GameState.MYSTERY_PRICE, Color(1, 0.5, 0.4))
		return
	AudioManager.play_sfx("mystery")
	if result.has("coins"):
		_toast("🎁 MISTÉRIO: +%d ●!" % int(result["coins"]), Color(1.0, 0.85, 0.25))
	elif result.has("keys"):
		_toast("🎁 MISTÉRIO: +1 🔑!", Color(0.95, 0.8, 0.4))
	elif result.has("board"):
		var bname: String = GameState.HOVERBOARDS.get(result["board"], {}).get("nome", "Hoverboard")
		_toast("🎁 MISTÉRIO: %s!" % bname, Color(0.7, 0.5, 1.0))
	_refresh()


func _on_update() -> void:
	AudioManager.play_sfx("click")
	if has_node("/root/UpdateManager"):
		get_node("/root/UpdateManager").call("open_update_ui")
	else:
		_toast("Atualizador indisponível nesta versão.", Color(0.8, 0.8, 0.85))


func _on_update_available(_version) -> void:
	_badge.visible = true


func _toast(text: String, color := Color.WHITE) -> void:
	var l := _label(text, 26, color)
	l.set_anchors_preset(Control.PRESET_CENTER_TOP)
	l.position = Vector2(60, 140)
	var layer := CanvasLayer.new()
	layer.layer = 60
	add_child(layer)
	layer.add_child(l)
	# some sozinho após 2.5s
	get_tree().create_timer(2.5).timeout.connect(func():
		if is_instance_valid(l):
			l.queue_free())


func _go_to(scene_path: String) -> void:
	# overlay "CARREGANDO..." — a cena segura enquanto o Godot carrega a próxima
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
	get_tree().change_scene_to_file(scene_path)


func _on_play() -> void:
	AudioManager.play_sfx("click")
	_go_to("res://scenes/game.tscn")


func _on_shop() -> void:
	AudioManager.play_sfx("click")
	_go_to("res://scenes/shop.tscn")


# ---------------- configurações ----------------
func _on_settings() -> void:
	AudioManager.play_sfx("click")
	if _settings_layer:
		return
	_settings_layer = CanvasLayer.new()
	_settings_layer.layer = 50
	add_child(_settings_layer)
	_settings_overlay = Control.new()
	_settings_overlay.set_anchors_preset(Control.PRESET_FULL_RECT)
	var dim := ColorRect.new()
	dim.color = Color(0, 0, 0, 0.7)
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	_settings_overlay.add_child(dim)
	_settings_layer.add_child(_settings_overlay)

	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	_settings_overlay.add_child(center)
	var box := VBoxContainer.new()
	box.alignment = BoxContainer.ALIGNMENT_CENTER
	box.add_theme_constant_override("separation", 16)
	box.custom_minimum_size = Vector2(520, 0)
	center.add_child(box)

	box.add_child(_label("CONFIGURAÇÕES", 44))
	box.add_child(_slider_row("Música", GameState.music_volume, func(v: float):
		GameState.music_volume = v
		AudioManager.apply_volumes()
		GameState.save_game()))
	box.add_child(_slider_row("Efeitos sonoros", GameState.sfx_volume, func(v: float):
		GameState.sfx_volume = v
		AudioManager.apply_volumes()
		GameState.save_game()))

	# vibração
	var vib_row := HBoxContainer.new()
	vib_row.alignment = BoxContainer.ALIGNMENT_CENTER
	box.add_child(vib_row)
	vib_row.add_child(_label("Vibração", 26))
	var vib := CheckBox.new()
	vib.button_pressed = GameState.vibration_on
	vib.toggled.connect(func(on: bool):
		GameState.vibration_on = on
		GameState.save_game())
	vib_row.add_child(vib)

	var b_close := _big_button("VOLTAR")
	b_close.pressed.connect(func():
		AudioManager.play_sfx("click")
		_settings_layer.queue_free()
		_settings_layer = null)
	box.add_child(b_close)


func _slider_row(title: String, value: float, changed: Callable) -> HBoxContainer:
	var row := HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_theme_constant_override("separation", 14)
	var l := _label(title, 26)
	l.custom_minimum_size = Vector2(200, 0)
	row.add_child(l)
	var slider := HSlider.new()
	slider.min_value = 0.0
	slider.max_value = 1.0
	slider.step = 0.05
	slider.value = value
	slider.custom_minimum_size = Vector2(240, 40)
	slider.drag_ended.connect(func(_v): changed.call(slider.value))
	slider.value_changed.connect(func(v: float): changed.call(v))
	row.add_child(slider)
	return row


# ---------------- helpers de UI ----------------
func _label(text: String, size: int, color := Color.WHITE) -> Label:
	var l := Label.new()
	l.text = text
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", color)
	l.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.7))
	l.add_theme_constant_override("outline_size", 6)
	return l


func _spacer(px: int) -> Control:
	var c := Control.new()
	c.custom_minimum_size = Vector2(0, px)
	return c


func _big_button(text: String, color := Color(0.15, 0.55, 0.95)) -> Button:
	var b := Button.new()
	b.text = text
	b.custom_minimum_size = Vector2(400, 96)
	b.add_theme_font_size_override("font_size", 32)
	var sb := StyleBoxFlat.new()
	sb.bg_color = color
	sb.set_corner_radius_all(18)
	b.add_theme_stylebox_override("normal", sb)
	var sb_hover := sb.duplicate()
	sb_hover.bg_color = color.lightened(0.15)
	b.add_theme_stylebox_override("hover", sb_hover)
	var sb_press := sb.duplicate()
	sb_press.bg_color = color.darkened(0.25)
	b.add_theme_stylebox_override("pressed", sb_press)
	return b