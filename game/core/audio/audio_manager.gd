extends Node
## Autoload "Audio": music with cross-fades and pooled sound effects.
##
##   Audio.play_music("res://assets/audio/music/menu.ogg")
##   Audio.play_sfx("coin")            # looks up res://assets/audio/sfx/coin.(ogg|wav|mp3)
##   Audio.play_sfx("res://games/x/boom.wav", -3.0)

const SFX_DIR := "res://assets/audio/sfx/"
const POOL := 16

var _music_a := AudioStreamPlayer.new()
var _music_b := AudioStreamPlayer.new()
var _current_music := ""
var _pool: Array[AudioStreamPlayer] = []
var _cache := {}
var _next := 0


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	for bus in ["Music", "SFX"]:
		if AudioServer.get_bus_index(bus) == -1:
			AudioServer.add_bus()
			var i := AudioServer.bus_count - 1
			AudioServer.set_bus_name(i, bus)
			AudioServer.set_bus_send(i, "Master")
	for p: AudioStreamPlayer in [_music_a, _music_b]:
		p.bus = "Music"
		p.volume_db = -80.0
		add_child(p)
	for i in POOL:
		var s := AudioStreamPlayer.new()
		s.bus = "SFX"
		add_child(s)
		_pool.append(s)
	apply_volumes()
	var cfg := get_node_or_null("/root/Config")
	if cfg:
		cfg.changed.connect(apply_volumes)


func apply_volumes() -> void:
	var cfg := get_node_or_null("/root/Config")
	var mv: float = cfg.music_volume if cfg else 0.8
	var sv: float = cfg.sfx_volume if cfg else 1.0
	AudioServer.set_bus_volume_db(AudioServer.get_bus_index("Music"), linear_to_db(maxf(mv, 0.0001)))
	AudioServer.set_bus_volume_db(AudioServer.get_bus_index("SFX"), linear_to_db(maxf(sv, 0.0001)))


func _load(path: String) -> AudioStream:
	if _cache.has(path):
		return _cache[path]
	var s: AudioStream = null
	if ResourceLoader.exists(path):
		s = load(path)
	_cache[path] = s
	return s


func _resolve_sfx(name: String) -> AudioStream:
	if name.begins_with("res://"):
		return _load(name)
	for ext in ["ogg", "wav", "mp3"]:
		var p: String = SFX_DIR + name + "." + ext
		if ResourceLoader.exists(p):
			return _load(p)
	return null


func play_sfx(name: String, volume_db := 0.0, pitch_variation := 0.06) -> void:
	var s := _resolve_sfx(name)
	if s == null:
		return
	var p := _pool[_next]
	_next = (_next + 1) % POOL
	p.stream = s
	p.volume_db = volume_db
	p.pitch_scale = 1.0 + randf_range(-pitch_variation, pitch_variation)
	p.play()


func play_music(path: String, fade := 1.0, volume_db := -4.0) -> void:
	if path == _current_music and (_music_a.playing or _music_b.playing):
		return
	_current_music = path
	var s := _load(path)
	var old := _music_a if _music_a.playing else _music_b
	var new := _music_b if old == _music_a else _music_a
	if s == null:
		stop_music(fade)
		return
	if s is AudioStreamOggVorbis:
		(s as AudioStreamOggVorbis).loop = true
	elif s is AudioStreamMP3:
		(s as AudioStreamMP3).loop = true
	elif s is AudioStreamWAV:
		(s as AudioStreamWAV).loop_mode = AudioStreamWAV.LOOP_FORWARD
	new.stream = s
	new.volume_db = -40.0
	new.play()
	var tw := create_tween().set_parallel(true)
	tw.tween_property(new, "volume_db", volume_db, fade)
	if old.playing:
		tw.tween_property(old, "volume_db", -60.0, fade)
		tw.chain().tween_callback(old.stop)


func stop_music(fade := 1.0) -> void:
	_current_music = ""
	var tw := create_tween().set_parallel(true)
	for p: AudioStreamPlayer in [_music_a, _music_b]:
		if p.playing:
			tw.tween_property(p, "volume_db", -60.0, fade)
	tw.chain().tween_callback(func() -> void:
		_music_a.stop()
		_music_b.stop())


## Briefly lowers the music (e.g. while a voice line or a big effect plays).
func duck_music(amount_db := -10.0, duration := 1.0) -> void:
	var bus := AudioServer.get_bus_index("Music")
	var base := AudioServer.get_bus_volume_db(bus)
	AudioServer.set_bus_volume_db(bus, base + amount_db)
	get_tree().create_timer(duration, true).timeout.connect(apply_volumes)
