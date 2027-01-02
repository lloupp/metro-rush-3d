extends CanvasLayer
## HUD da corrida: pontuação, moedas, distância, power-ups ativos e botão de pausa.
## Construído por código (sem cena dedicada) para manter o projeto enxuto.

signal pause_pressed
signal board_pressed

var score_label: Label
var coins_label: Label
var dist_label: Label
var meta_label: Label
var pause_btn: Button
var toast_label: Label
var board_btn: Button

var _powerup_box: VBoxContainer
var _toast_timer := 0.0
var _pup_rows: Dictionary = {} # kind -> {"icon": Label, "bar": ProgressBar}
var _xp_label: Label
var _xp_bar: ProgressBar

const KENNEY_FONT := "res://assets/kenney/ui/fonts/Kenney Future.ttf"
const KENNEY_BAR := "res://assets/kenney/ui/buttons/blue/slide_horizontal_color.png"

const POWERUP_COLORS := {
	"magnet": Color(0.95, 0.35, 0.4),
	"jetpack": Color(0.4, 0.75, 1.0),
	"hoverboard": Color(0.7, 0.45, 1.0),
	"double": Color(1.0, 0.85, 0.2),
	"sneakers": Color(0.4, 1.0, 0.55),
	"brainrot": Color(1.0, 0.35, 0.85),
}


static var _kenney_font: FontFile = null


func _ready() -> void:
	layer = 10
	_build()


func _build() -> void:
	var margin := MarginContainer.new()
	margin.set_anchors_preset(Control.PRESET_FULL_RECT)
	margin.add_theme_constant_override("margin_left", 12)
	margin.add_theme_constant_override("margin_top", 14)
	margin.add_theme_constant_override("margin_right", 12)
	margin.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(margin)

	var top := HBoxContainer.new()
	top.mouse_filter = Control.MOUSE_FILTER_IGNORE
	margin.add_child(top)

	# coluna esquerda: pontuação + moedas
	var left := VBoxContainer.new()
	left.mouse_filter = Control.MOUSE_FILTER_IGNORE
	top.add_child(left)
	score_label = _make_label("0", 44)
	left.add_child(score_label)
	coins_label = _make_label("● 0", 26, Color(1.0, 0.85, 0.25))
	left.add_child(coins_label)
	# barra de nível/XP do jogador (persistente no save)
	_xp_label = _make_label("NÍVEL %d" % GameState.player_level, 20, Color(0.55, 0.95, 1.0))
	left.add_child(_xp_label)
	_xp_bar = ProgressBar.new()
	_xp_bar.custom_minimum_size = Vector2(200, 14)
	_xp_bar.show_percentage = false
	_xp_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_xp_bar.min_value = 0.0
	_xp_bar.max_value = float(GameState.xp_needed())
	_xp_bar.value = float(GameState.player_xp)
	left.add_child(_xp_bar)
	_powerup_box = VBoxContainer.new()
	_powerup_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	left.add_child(_powerup_box)

	var spacer := Control.new()
	spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	spacer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	top.add_child(spacer)

	# distância + pausa à direita
	var right := VBoxContainer.new()
	right.mouse_filter = Control.MOUSE_FILTER_IGNORE
	right.alignment = BoxContainer.ALIGNMENT_END
	top.add_child(right)
	dist_label = _make_label("0 m", 28, Color(0.85, 0.9, 1.0))
	dist_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	right.add_child(dist_label)
	# nível de dificuldade + velocidade atual (progressão visível)
	meta_label = _make_label("NÍVEL 1 · 9 m/s", 22, Color(0.65, 0.95, 1.0))
	meta_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	right.add_child(meta_label)
	pause_btn = Button.new()
	pause_btn.text = "❚❚"
	pause_btn.add_theme_font_size_override("font_size", 26)
	pause_btn.custom_minimum_size = Vector2(88, 72)
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0, 0, 0, 0.35)
	sb.set_corner_radius_all(14)
	pause_btn.add_theme_stylebox_override("normal", sb)
	pause_btn.add_theme_stylebox_override("hover", sb)
	pause_btn.add_theme_stylebox_override("pressed", sb)
	pause_btn.pressed.connect(func(): pause_pressed.emit())
	right.add_child(pause_btn)

	# toast central (mensagens de power-up)
	toast_label = _make_label("", 34, Color(1, 1, 1))
	toast_label.set_anchors_preset(Control.PRESET_TOP_WIDE)
	toast_label.offset_left = 0
	toast_label.offset_right = 0
	toast_label.offset_top = 205
	toast_label.offset_bottom = 295
	toast_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	toast_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	toast_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	toast_label.visible = false
	add_child(toast_label)

	# botão de hoverboard (canto inferior direito, tamanho de toque)
	board_btn = Button.new()
	board_btn.text = "🛹 %d" % GameState.boards
	board_btn.custom_minimum_size = Vector2(140, 110)
	board_btn.add_theme_font_size_override("font_size", 40)
	var bs := StyleBoxFlat.new()
	bs.bg_color = Color(0, 0, 0, 0.35)
	bs.set_corner_radius_all(24)
	board_btn.add_theme_stylebox_override("normal", bs)
	board_btn.add_theme_stylebox_override("pressed", bs)
	board_btn.pressed.connect(func(): board_pressed.emit())
	board_btn.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
	board_btn.position = Vector2(-170, -150)
	board_btn.visible = GameState.boards > 0
	add_child(board_btn)


## Popup grande de subida de nível (chamado por game.gd).
func levelup_popup(level: int) -> void:
	toast_label.text = "⭐ NÍVEL %d! ⭐" % level
	toast_label.add_theme_color_override("font_color", Color(1.0, 0.85, 0.2))
	toast_label.visible = true
	_toast_timer = 2.2


func _make_label(text: String, size: int, color := Color.WHITE) -> Label:
	var l := Label.new()
	if _kenney_font == null:
		_kenney_font = load(KENNEY_FONT)
	if _kenney_font:
		l.add_theme_font_override("font", _kenney_font)
	l.text = text
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", color)
	l.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.65))
	l.add_theme_constant_override("outline_size", 7)
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return l


func update(score: float, coins: int, distance: float, powerups: Dictionary,
		level: int = 1, speed: float = 9.0) -> void:
	score_label.text = str(int(score))
	coins_label.text = "● %d" % coins
	dist_label.text = "%d m" % int(distance)
	meta_label.text = "NÍVEL %d · %.0f m/s" % [level, speed]
	# barra de XP do jogador
	_xp_label.text = "NÍVEL %d  (%d/%d XP)" % [GameState.player_level, GameState.player_xp, GameState.xp_needed()]
	_xp_bar.max_value = float(GameState.xp_needed())
	_xp_bar.value = float(GameState.player_xp)
	# botão de hoverboard acompanha o inventário
	board_btn.text = "🛹 %d" % GameState.boards
	board_btn.visible = GameState.boards > 0 and not powerups.has("hoverboard")
	# power-ups ativos: linha com barra de tempo restante (criadas sob demanda)
	for kind: String in _pup_rows:
		if not powerups.has(kind):
			_pup_rows[kind]["icon"].visible = false
			_pup_rows[kind]["bar"].visible = false
	for kind in powerups:
		var row: Dictionary = _pup_rows.get(kind, {})
		if row.is_empty():
			var line := HBoxContainer.new()
			line.mouse_filter = Control.MOUSE_FILTER_IGNORE
			var icon := _make_label(_powerup_glyph(kind), 22, POWERUP_COLORS.get(kind, Color.WHITE))
			line.add_child(icon)
			var bar := ProgressBar.new()
			bar.custom_minimum_size = Vector2(150, 10)
			bar.show_percentage = false
			bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
			bar.max_value = 1.0
			bar.min_value = 0.0
			var tex := load(KENNEY_BAR) as Texture2D
			if tex:
				var sbt := StyleBoxTexture.new()
				sbt.texture = tex
				bar.add_theme_stylebox_override("background", sbt)
			line.add_child(bar)
			_powerup_box.add_child(line)
			row = {"icon": icon, "bar": bar, "line": line}
			_pup_rows[kind] = row
		row["icon"].visible = true
		row["bar"].visible = true
		# aviso de expiração: pisca o ícone no último segundo
		row["icon"].modulate.a = 0.4 if float(powerups[kind]) < 1.0 else 1.0
		# a barra acompanha a duração real do power-up coletado
		if float(powerups[kind]) > float(row.get("max", 0.0)):
			row["max"] = float(powerups[kind])
		row["bar"].max_value = float(row["max"])
		row["bar"].value = float(powerups[kind])
		# aviso de expiração: pisca a barra nos últimos 1 s
		var blink := float(powerups[kind]) <= 1.0 and float(row["max"]) > 1.0 and fmod(Time.get_ticks_msec() / 1000.0, 0.5) < 0.25
		row["icon"].visible = not blink
		row["bar"].visible = not blink


static func _powerup_glyph(kind: String) -> String:
	match kind:
		"magnet":
			return "🧲 ÍMÃ"
		"jetpack":
			return "🚀 JATO"
		"hoverboard":
			return "🛹 BOARD"
		"double":
			return "✖2 PONTOS"
		"sneakers":
			return "👟 TÊNIS"
		"brainrot":
			return "🧠 BRAINROT"
	return PowerUp.label_for(kind).to_upper()


## "QUASE!" no HUD (passou perto sem morrer). Mantém o toast 1,4 s.
func quasi() -> void:
	toast("QUASE!")
	toast_label.add_theme_color_override("font_color", Color(1.0, 0.85, 0.2))


func toast(text: String) -> void:
	toast_label.text = text
	toast_label.visible = true
	_toast_timer = 1.4


func _process(delta: float) -> void:
	if _toast_timer > 0.0:
		_toast_timer -= delta
		toast_label.modulate.a = clampf(_toast_timer / 0.4, 0.0, 1.0)
		if _toast_timer <= 0.0:
			toast_label.visible = false