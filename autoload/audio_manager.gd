extends Node
## AudioManager — música em loop + SFX com pool de players.
## Volumes controlados por GameState (menu/configurações).

const SFX_DIR := "res://assets/sfx/"
const MUSIC_STREAM := "res://assets/music/loop.wav"
const SFX_NAMES := ["coin", "jump", "roll", "crash", "powerup", "click", "gameover", "board", "buy", "levelup", "revive", "mystery", "near"]

var _music: AudioStreamPlayer
var _players: Array[AudioStreamPlayer] = []
var _streams := {}
var _next := 0


func _ready() -> void:
	_music = AudioStreamPlayer.new()
	add_child(_music)
	var stream: AudioStreamWAV = null
	if ResourceLoader.exists(MUSIC_STREAM):
		stream = load(MUSIC_STREAM) as AudioStreamWAV
	if stream:
		stream.loop_mode = AudioStreamWAV.LOOP_FORWARD
		_music.stream = stream
	for i in 10:
		var p := AudioStreamPlayer.new()
		add_child(p)
		_players.append(p)
	# pré-carrega SFX
	for sfx_name: String in SFX_NAMES:
		var path := SFX_DIR + sfx_name + ".wav"
		_streams[sfx_name] = load(path) if ResourceLoader.exists(path) else null
	GameState.mission_completed.connect(_on_mission_completed)


func _on_mission_completed(_mission: Dictionary, _reward: int) -> void:
	play_sfx("buy")


func play_sfx(name: String) -> void:
	if not _streams.has(name) or _streams[name] == null:
		return
	var p := _players[_next]
	_next = (_next + 1) % _players.size()
	p.stream = _streams[name]
	p.play()


func play_music() -> void:
	apply_volumes()
	if _music.stream and not _music.playing:
		_music.play()


func stop_music() -> void:
	if _music:
		_music.stop()


func apply_volumes() -> void:
	if _music == null:
		return
	var mv := GameState.music_volume
	_music.volume_db = -80.0 if mv <= 0.0 else linear_to_db(mv)
	var sv := GameState.sfx_volume
	for p in _players:
		p.volume_db = -80.0 if sv <= 0.0 else linear_to_db(sv)


## Vibração (Android/iOS). Silencioso em desktop.
func vibrate(milliseconds: int) -> void:
	if GameState.vibration_on and OS.get_name() in ["Android", "iOS"]:
		Input.vibrate_handheld(milliseconds)