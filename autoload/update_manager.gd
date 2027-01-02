extends Node
## Atualização in-app do Metro Rush 3D.
## Verifica a versão mais nova publicada no GitHub, baixa o APK com barra de progresso
## e chama o plugin Android nativo (UpdateInstaller) para abrir o instalador.
## Fallback (sem plugin / desktop): abre o link do APK no navegador.

signal update_available(version_name: String)
signal check_finished(has_update: bool)

## ATENÇÃO: mantenha VERSION_CODE igual ao "version/code" de export_presets.cfg.
const VERSION_CODE: int = 8
const VERSION_NAME: String = "1.3.1"

const DEFAULT_MANIFEST_URL: String = "https://github.com/lloupp/metro-rush-3d/releases/latest/download/version.json"
const APK_URL_FALLBACK: String = "https://github.com/lloupp/metro-rush-3d/releases/latest/download/metro-rush.apk"

## URLs configuráveis (principalmente para testes locais).
var manifest_url: String = DEFAULT_MANIFEST_URL
var apk_url_fallback: String = APK_URL_FALLBACK
## Se false, para após o download (usado em testes).
var auto_install: bool = true
const APK_LOCAL_PATH: String = "user://update.apk"
const APK_TMP_PATH: String = "user://update.apk.part"
const FONT_PATH: String = "res://assets/kenney/ui/fonts/Kenney Future.ttf"

var has_update: bool = false
var latest_version_name: String = ""
var latest_version_code: int = 0
var latest_notes: String = ""
var latest_apk_url: String = APK_URL_FALLBACK
var latest_sha256: String = ""
var latest_size: int = 0

var _checking: bool = false
var _downloading: bool = false
var _download_progress: float = 0.0
var _last_error: String = ""

var _check_req: HTTPRequest
var _download_req: HTTPRequest

var _ui: CanvasLayer
var _panel: PanelContainer
var _title_label: Label
var _status_label: Label
var _notes_label: Label
var _progress_bar: ProgressBar
var _primary_btn: Button
var _secondary_btn: Button
var _ui_state: String = "idle"


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_check_req = HTTPRequest.new()
	_check_req.timeout = 15.0
	_check_req.use_threads = true
	add_child(_check_req)
	_check_req.request_completed.connect(_on_check_completed)
	_download_req = HTTPRequest.new()
	_download_req.timeout = 0.0
	_download_req.use_threads = true
	add_child(_download_req)
	_download_req.request_completed.connect(_on_download_completed)
	if OS.get_name() == "Android" and not OS.has_feature("editor"):
		call_deferred("check_for_updates", false)


func get_version_string() -> String:
	return "v%s (%d)" % [VERSION_NAME, VERSION_CODE]


## Checa se existe versão mais nova. Se interactive=true, mostra o diálogo de resultado.
func check_for_updates(interactive: bool = true) -> void:
	if interactive:
		_ensure_ui()
		_show_ui()
		_set_state("checking")
	if _checking:
		return
	_checking = true
	_last_error = ""
	var err := _check_req.request(manifest_url)
	if err != OK:
		_checking = false
		_last_error = "Falha ao iniciar a verificação (erro %d)." % err
		if interactive:
			_set_state("error")
		check_finished.emit(false)


func _on_check_completed(result: int, response_code: int, _headers: PackedStringArray, body: PackedByteArray) -> void:
	_checking = false
	_parse_result(result, response_code, body)
	if has_update:
		update_available.emit(latest_version_name)
	if _ui_state == "checking" or (_ui != null and _ui.visible):
		if _ui_state == "checking":
			if has_update:
				_set_state("available")
			else:
				_set_state("uptodate" if _last_error.is_empty() else "error")
	check_finished.emit(has_update)


func _parse_result(result: int, response_code: int, body: PackedByteArray) -> void:
	if result != HTTPRequest.RESULT_SUCCESS:
		_last_error = "Sem conexão ou servidor de atualização indisponível (código %d)." % result
		has_update = false
		return
	if response_code != 200:
		_last_error = "Servidor respondeu HTTP %d." % response_code
		has_update = false
		return
	var parsed = JSON.parse_string(body.get_string_from_utf8())
	if typeof(parsed) != TYPE_DICTIONARY:
		_last_error = "Resposta inválida do servidor."
		has_update = false
		return
	var info: Dictionary = parsed
	latest_version_code = int(info.get("version_code", 0))
	latest_version_name = str(info.get("version_name", ""))
	latest_notes = str(info.get("notes", ""))
	latest_apk_url = str(info.get("apk_url", apk_url_fallback))
	latest_sha256 = str(info.get("sha256", ""))
	latest_size = int(info.get("size", 0))
	has_update = latest_version_code > VERSION_CODE
	if not has_update:
		_last_error = ""


## Interface -----------------------------------------------------------------

func open_update_ui() -> void:
	_ensure_ui()
	_show_ui()
	if has_update:
		_set_state("available")
	else:
		check_for_updates(true)


func _ensure_ui() -> void:
	if _ui != null:
		return
	_ui = CanvasLayer.new()
	_ui.layer = 90
	add_child(_ui)
	var dim := ColorRect.new()
	dim.color = Color(0.0, 0.0, 0.0, 0.62)
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	_ui.add_child(dim)
	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	_ui.add_child(center)
	_panel = PanelContainer.new()
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.105, 0.13, 0.2, 0.98)
	sb.border_color = Color(1.0, 0.78, 0.2, 1.0)
	sb.set_border_width_all(4)
	sb.set_corner_radius_all(18)
	sb.set_content_margin_all(24)
	_panel.add_theme_stylebox_override("panel", sb)
	_panel.custom_minimum_size = Vector2(560, 0)
	center.add_child(_panel)
	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 14)
	_panel.add_child(vb)
	_title_label = _make_label("ATUALIZAR", 40, Color(1.0, 0.82, 0.25))
	_title_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	vb.add_child(_title_label)
	_status_label = _make_label("", 24, Color.WHITE)
	_status_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_status_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_status_label.custom_minimum_size = Vector2(500, 0)
	vb.add_child(_status_label)
	_notes_label = _make_label("", 20, Color(0.85, 0.9, 1.0))
	_notes_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_notes_label.custom_minimum_size = Vector2(500, 0)
	vb.add_child(_notes_label)
	_progress_bar = ProgressBar.new()
	_progress_bar.min_value = 0.0
	_progress_bar.max_value = 1.0
	_progress_bar.step = 0.001
	_progress_bar.show_percentage = false
	_progress_bar.custom_minimum_size = Vector2(500, 26)
	_progress_bar.visible = false
	vb.add_child(_progress_bar)
	var hb := HBoxContainer.new()
	hb.alignment = BoxContainer.ALIGNMENT_CENTER
	hb.add_theme_constant_override("separation", 16)
	vb.add_child(hb)
	_primary_btn = _make_button("ATUALIZAR AGORA", Color(0.16, 0.62, 0.28))
	_primary_btn.pressed.connect(_on_primary_pressed)
	hb.add_child(_primary_btn)
	_secondary_btn = _make_button("FECHAR", Color(0.32, 0.35, 0.45))
	_secondary_btn.pressed.connect(_hide_ui)
	hb.add_child(_secondary_btn)
	_ui.visible = false


func _make_label(text: String, size: int, color: Color) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", color)
	l.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.85))
	l.add_theme_constant_override("outline_size", 6)
	if ResourceLoader.exists(FONT_PATH):
		var f = load(FONT_PATH)
		if f != null:
			l.add_theme_font_override("font", f)
	return l


func _make_button(text: String, color: Color) -> Button:
	var b := Button.new()
	b.text = text
	b.custom_minimum_size = Vector2(240, 72)
	b.add_theme_font_size_override("font_size", 24)
	if ResourceLoader.exists(FONT_PATH):
		var f = load(FONT_PATH)
		if f != null:
			b.add_theme_font_override("font", f)
	for st in ["normal", "hover", "pressed", "disabled", "focus"]:
		var sb := StyleBoxFlat.new()
		var c := color
		if st == "hover":
			c = color.lightened(0.15)
		elif st == "pressed":
			c = color.darkened(0.18)
		elif st == "disabled":
			c = Color(0.3, 0.3, 0.3)
		sb.bg_color = c
		sb.set_corner_radius_all(14)
		sb.set_content_margin_all(10)
		if st == "focus":
			sb.border_color = Color(1, 1, 1, 0.5)
			sb.set_border_width_all(2)
		b.add_theme_stylebox_override(st, sb)
	b.add_theme_color_override("font_color", Color.WHITE)
	return b


func _show_ui() -> void:
	if _ui != null:
		_ui.visible = true


func _hide_ui() -> void:
	if _ui != null and not _downloading:
		_ui.visible = false


func _set_state(state: String) -> void:
	_ui_state = state
	if _ui == null:
		return
	_progress_bar.visible = false
	_primary_btn.disabled = false
	_secondary_btn.disabled = false
	_primary_btn.visible = true
	match state:
		"checking":
			_title_label.text = "ATUALIZAR"
			_status_label.text = "Verificando atualizações..."
			_notes_label.text = "Sua versão: %s" % get_version_string()
			_primary_btn.visible = false
			_secondary_btn.text = "FECHAR"
		"uptodate":
			_title_label.text = "TUDO ATUALIZADO"
			_status_label.text = "Você já está na versão mais recente!"
			_notes_label.text = "Versão instalada: %s" % get_version_string()
			_primary_btn.visible = false
			_secondary_btn.text = "OK"
		"available":
			_title_label.text = "NOVA VERSÃO DISPONÍVEL"
			_status_label.text = "Versão %s pronta para baixar\n(sua versão: %s)" % [latest_version_name, VERSION_NAME]
			_notes_label.text = latest_notes
			_primary_btn.text = "ATUALIZAR AGORA"
			_secondary_btn.text = "DEPOIS"
		"downloading":
			_title_label.text = "BAIXANDO ATUALIZAÇÃO"
			_status_label.text = "Baixando versão %s..." % latest_version_name
			_notes_label.text = ""
			_progress_bar.visible = true
			_progress_bar.value = _download_progress
			_primary_btn.visible = false
			_secondary_btn.disabled = true
			_secondary_btn.text = "AGUARDE"
		"ready":
			_title_label.text = "INSTALAR ATUALIZAÇÃO"
			_status_label.text = "Download concluído!"
			_notes_label.text = "Toque em INSTALAR e confirme no instalador do Android."
			_primary_btn.text = "INSTALAR"
			_secondary_btn.text = "FECHAR"
		"permission":
			_title_label.text = "PERMISSÃO NECESSÁRIA"
			_status_label.text = "Permita instalar apps desconhecidos para o Metro Rush."
			_notes_label.text = "Depois de ativar a permissão, volte e toque em INSTALAR."
			_primary_btn.text = "INSTALAR"
			_secondary_btn.text = "FECHAR"
		"installer":
			_title_label.text = "INSTALADOR ABERTO"
			_status_label.text = "Confirme a instalação na tela do Android."
			_notes_label.text = "Se o instalador não abriu, toque em TENTAR DE NOVO."
			_primary_btn.text = "TENTAR DE NOVO"
			_secondary_btn.text = "FECHAR"
		"browser":
			_title_label.text = "DOWNLOAD ABERTO"
			_status_label.text = "O download foi aberto no navegador."
			_notes_label.text = "Baixe o APK e toque para instalar."
			_primary_btn.visible = false
			_secondary_btn.text = "OK"
		"error":
			_title_label.text = "NÃO FOI POSSÍVEL ATUALIZAR"
			_status_label.text = "Não foi possível verificar agora."
			_notes_label.text = _last_error + "\nVerifique sua internet e tente de novo."
			_primary_btn.text = "TENTAR DE NOVO"
			_secondary_btn.text = "FECHAR"
		_:
			_primary_btn.visible = false


func _on_primary_pressed() -> void:
	match _ui_state:
		"available":
			_start_download()
		"ready", "permission", "installer":
			_install_downloaded()
		"error":
			check_for_updates(true)
		_:
			pass


## Download ------------------------------------------------------------------

func _start_download() -> void:
	if _downloading:
		return
	_downloading = true
	_download_progress = 0.0
	_last_error = ""
	_set_state("downloading")
	var url := latest_apk_url if latest_apk_url != "" else APK_URL_FALLBACK
	_download_req.download_file = APK_TMP_PATH
	var err := _download_req.request(url)
	if err != OK:
		_downloading = false
		_last_error = "Falha ao iniciar o download (erro %d)." % err
		_set_state("error")


func _process(_delta: float) -> void:
	if _downloading and _download_req != null:
		var done := _download_req.get_downloaded_bytes()
		var total := _download_req.get_body_size()
		if total <= 0:
			total = latest_size
		if total > 0:
			_download_progress = clampf(float(done) / float(total), 0.0, 1.0)
		if _progress_bar != null and _progress_bar.visible:
			_progress_bar.value = _download_progress
			_status_label.text = "Baixando versão %s... %d%%\n%.1f / %.1f MB" % [
				latest_version_name, int(_download_progress * 100.0),
				done / 1048576.0, maxf(total, float(done)) / 1048576.0]


func _on_download_completed(result: int, response_code: int, _headers: PackedStringArray, _body: PackedByteArray) -> void:
	_downloading = false
	if result != HTTPRequest.RESULT_SUCCESS or response_code != 200:
		_last_error = "Download falhou (resultado %d, HTTP %d)." % [result, response_code]
		_set_state("error")
		return
	if not FileAccess.file_exists(APK_TMP_PATH):
		_last_error = "Arquivo baixado não encontrado."
		_set_state("error")
		return
	if latest_sha256 != "":
		var got := _sha256_file(APK_TMP_PATH)
		if got != latest_sha256:
			_last_error = "O APK baixado está corrompido (hash diferente)."
			DirAccess.remove_absolute(ProjectSettings.globalize_path(APK_TMP_PATH))
			_set_state("error")
			return
	var abs_tmp := ProjectSettings.globalize_path(APK_TMP_PATH)
	var abs_dst := ProjectSettings.globalize_path(APK_LOCAL_PATH)
	if FileAccess.file_exists(APK_LOCAL_PATH):
		DirAccess.remove_absolute(abs_dst)
	var err := DirAccess.rename_absolute(abs_tmp, abs_dst)
	if err != OK:
		_last_error = "Não foi possível salvar o APK (erro %d)." % err
		_set_state("error")
		return
	_download_progress = 1.0
	_set_state("ready")
	if auto_install:
		_install_downloaded()


func _sha256_file(path: String) -> String:
	var f := FileAccess.open(path, FileAccess.READ)
	if f == null:
		return ""
	var ctx := HashingContext.new()
	ctx.start(HashingContext.HASH_SHA256)
	while not f.eof_reached():
		var chunk := f.get_buffer(65536)
		if chunk.size() > 0:
			ctx.update(chunk)
	f.close()
	return ctx.finish().hex_encode()


## Instalação ----------------------------------------------------------------

func _get_installer():
	if OS.get_name() != "Android":
		return null
	if Engine.has_singleton("UpdateInstaller"):
		return Engine.get_singleton("UpdateInstaller")
	return null


func _install_downloaded() -> void:
	var abs_path := ProjectSettings.globalize_path(APK_LOCAL_PATH)
	if not FileAccess.file_exists(APK_LOCAL_PATH):
		_set_state("available")
		return
	var installer = _get_installer()
	if installer == null:
		# Sem plugin nativo (ex.: desktop ou build sem plugin): abre o link no navegador.
		OS.shell_open(latest_apk_url if latest_apk_url != "" else apk_url_fallback)
		_set_state("browser")
		return
	var can_install: bool = bool(installer.canInstall())
	if not can_install:
		installer.openInstallPermissionSettings()
		_set_state("permission")
		return
	var ok: bool = bool(installer.installApk(abs_path))
	if ok:
		_set_state("installer")
	else:
		_fallback_browser()


func _fallback_browser() -> void:
	OS.shell_open(latest_apk_url if latest_apk_url != "" else apk_url_fallback)
	_set_state("browser")
