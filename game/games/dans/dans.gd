extends MotionGame
## "Dans Partisi" – a disco rhythm game with full-body dance poses.
## Cards scroll to the "now" line in time with the music; the child must show the pose on the beat.

const NOW_X := DanceCardTrack.NOW_X
const BAR_CY := DanceCardTrack.BAR_Y + DanceCardTrack.BAR_H * 0.5
const FB_POS := Vector2(NOW_X, 742.0)
const AVATAR_RECT := Rect2(40, 128, 600, 600)

## Tests turn this off: the song clock then only follows the frame time.
var _use_audio := true
var _rec := DanceRecognizer.new()
var _stage: DanceStage
var _mascot: DanceMascot
var _track: DanceCardTrack
var _avatar: SkeletonAvatar
var _avatar_box: StyleBoxFlat
var _avatar_panel: Panel
var _player: AudioStreamPlayer
var _cards: Array[Dictionary] = []
var _cfg := {}
var _song := ""
var _bpm := 120.0
var _ibi := 0.5
var _offset := 0.0
var _pitch := 1.0
var _song_t := 0.0
var _audio_started := false
var _audio_real := 0.0
var _beat_no := -1
var _beat_pulse := 0.0
var _next_idx := 0
var _streak := 0
var _best_streak := 0
var _n_perfect := 0
var _n_good := 0
var _n_miss := 0
var _end_wait := -1.0
var _flash := 0.0
var _flash_col := Color.WHITE
var _idle_t := 0.0
var _started_level := false
var _end_tween: Tween

## Last judged results (for tests / debugging)
var log_results: Array[int] = []


func _game_ready() -> void:
	Audio.stop_music(0.4)
	_stage = DanceStage.new()
	add_child(_stage)
	_stage.build()
	_mascot = DanceMascot.new()
	_mascot.position = Vector3(1.55, 0.0, 0.3)
	_mascot.scale = Vector3.ONE * 3.0
	_stage.add_child(_mascot)
	_stage.cam.look_at(Vector3(0, 1.05, 0), Vector3.UP)
	# 2D layers: avatar panel, then cards (HUD is layer 10)
	var layer := CanvasLayer.new()
	layer.layer = 3
	add_child(layer)
	_avatar_panel = Panel.new()
	_avatar_box = StyleBoxFlat.new()
	_avatar_box.bg_color = Color(0.08, 0.04, 0.2, 0.55)
	_avatar_box.set_corner_radius_all(56)
	_avatar_box.corner_detail = 10
	_avatar_box.set_border_width_all(10)
	_avatar_box.border_color = Color(1, 1, 1, 0.55)
	_avatar_box.anti_aliasing = true
	_avatar_panel.add_theme_stylebox_override("panel", _avatar_box)
	_avatar_panel.position = AVATAR_RECT.position
	_avatar_panel.size = AVATAR_RECT.size
	_avatar_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	layer.add_child(_avatar_panel)
	_avatar = SkeletonAvatar.new()
	_avatar.body_color = UIStyle.PINK
	_avatar.limb_color = UIStyle.YELLOW
	_avatar.show_floor = true
	_avatar.position = Vector2(30, 24)
	_avatar.size = AVATAR_RECT.size - Vector2(60, 40)
	_avatar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_avatar_panel.add_child(_avatar)
	_track = DanceCardTrack.new()
	layer.add_child(_track)
	_player = AudioStreamPlayer.new()
	_player.bus = "Music"
	add_child(_player)
	jumped.connect(_rec.notify_jump)
	jumped.connect(func() -> void: Audio.play_sfx("jump", -14.0))


func _start_level(lv: int) -> void:
	_player.stop()
	_player.stream_paused = false
	_player.volume_db = -2.0
	if _end_tween != null:
		_end_tween.kill()
	_audio_started = false
	_audio_real = 0.0
	_cfg = DanceData.level_cfg(lv)
	_song = _cfg["song"]
	var sd := DanceData.song(_song)
	_bpm = float(sd["bpm"])
	_ibi = 60.0 / _bpm
	_offset = float(sd["offset"])
	_pitch = float(_cfg["pitch"])
	_cards = DanceData.make_cards(lv, age)
	_song_t = DanceData.beat_time(_song, float(DanceData.FIRST_CARD_BEAT) - DanceData.LEAD_BEATS)
	_next_idx = 0
	_streak = 0
	_best_streak = 0
	_n_perfect = 0
	_n_good = 0
	_n_miss = 0
	_end_wait = -1.0
	_beat_no = -1
	_beat_pulse = 0.0
	_flash = 0.0
	log_results.clear()
	score = 0
	_score_label_refresh()
	_rec.reset()
	_track.cards = _cards
	_track.reset()
	_track.song_t = _song_t
	_track.px_per_sec = DanceCardTrack.PX_PER_BEAT / _ibi
	_track.band_half = float(_cfg["window"]) * _track.px_per_sec
	_track.beat_len = _ibi
	_track.beat_offset = _offset
	if _use_audio:
		var st: AudioStream = load(sd["path"])
		if st is AudioStreamOggVorbis:
			(st as AudioStreamOggVorbis).loop = false
		_player.stream = st
	_player.pitch_scale = _pitch
	_mascot.show_move("")
	set_hud_text("")
	_started_level = true


func _score_label_refresh() -> void:
	add_score(0)


func _process(dt: float) -> void:
	_idle_t += dt
	super(dt)
	if _started_level:
		_rec.update(body, dt, lane, crouching)
		_update_visuals(dt)
		if _audio_started:
			_player.stream_paused = not running and not finished


func _game_process(dt: float) -> void:
	if not _audio_started:
		_audio_started = true
		_audio_real = 0.0
		if _use_audio and _player.stream != null:
			_player.play(maxf(0.0, _song_t))
	_advance_clock(dt)
	_judge()
	_check_end(dt)


func _advance_clock(dt: float) -> void:
	_song_t += dt * _pitch
	_audio_real += dt
	if _use_audio and _player.playing and _audio_real > 0.35:
		var pos := _player.get_playback_position() + (AudioServer.get_time_since_last_mix() - AudioServer.get_output_latency()) * _pitch
		var err := pos - _song_t
		if absf(err) < 0.6:
			_song_t += err * clampf(dt * 4.0, 0.0, 1.0)


## Song time (stream seconds) at which a recogniser timestamp happened.
func _to_song_time(rec_time: float) -> float:
	return _song_t - (_rec.time - rec_time) * _pitch


func _judge() -> void:
	while _next_idx < _cards.size() and int(_cards[_next_idx]["state"]) != 0:
		_next_idx += 1
	var t := _song_t
	for i in range(_next_idx, mini(_next_idx + 2, _cards.size())):
		var c := _cards[i]
		if int(c["state"]) != 0:
			continue
		var w: float = c["window"]
		var ct: float = c["time"]
		if t < ct - w:
			break
		var m: String = c["move"]
		if _rec.ready(m):
			var started := _to_song_time(_rec.since(m))
			var ok := true
			if m == "jump":
				ok = started >= ct - w - 0.05
			if ok:
				var slack := maxf(0.18, 0.4 * w)
				_resolve(i, 1 if started <= ct + slack else 2)
				continue
		if t > ct + w:
			_resolve(i, 3)


func _resolve(i: int, grade: int) -> void:
	var c := _cards[i]
	c["state"] = grade
	c["t_res"] = _song_t
	log_results.append(grade)
	var cy := BAR_CY
	match grade:
		1:
			_n_perfect += 1
			_streak += 1
			_best_streak = maxi(_best_streak, _streak)
			add_score(100 + mini(_streak, 10) * 10)
			_track.feedback("Harika!", UIStyle.YELLOW, FB_POS)
			_track.burst(Vector2(NOW_X, cy), UIStyle.YELLOW, 22)
			Audio.play_sfx("coin", -4.0, 0.1)
			_flash_col = Color("7dffb0")
			_flash = 1.0
			if _streak % 4 == 0:
				_stage.pop_confetti()
		2:
			_n_good += 1
			_streak += 1
			_best_streak = maxi(_best_streak, _streak)
			add_score(60 + mini(_streak, 10) * 5)
			_track.feedback("Güzel!", Color("7dffb0"), FB_POS, 84)
			_track.burst(Vector2(NOW_X, cy), Color("7dffb0"), 12)
			Audio.play_sfx("click", -2.0, 0.1)
			_flash_col = Color("a8f0ff")
			_flash = 0.7
		3:
			_n_miss += 1
			_streak = 0
			_track.feedback("Kaçtı", Color("a9b8ff"), FB_POS, 70)
			Audio.play_sfx("bump", -14.0)
			_flash_col = Color("8f9bff")
			_flash = 0.5
	_track.streak = _streak
	if grade != 3:
		_track.flash_ok = 1.0


func _check_end(dt: float) -> void:
	if finished or _cards.is_empty():
		return
	var last := _cards[_cards.size() - 1]
	if int(last["state"]) != 0 and _end_wait < 0.0:
		_end_wait = 1.2
	if _end_wait >= 0.0:
		_end_wait -= dt
		if _end_wait <= 0.0:
			_finish_level()


func accuracy() -> float:
	var n := maxi(1, _cards.size())
	return (float(_n_perfect) + 0.7 * float(_n_good)) / float(n)


func stars_for(acc: float) -> int:
	if acc >= 0.75:
		return 3
	if acc >= 0.42:
		return 2
	return 1


func _finish_level() -> void:
	_end_tween = create_tween()
	_end_tween.tween_property(_player, "volume_db", -40.0, 0.8)
	_end_tween.tween_callback(_player.stop)
	_stage.pop_confetti()
	level_complete(stars_for(accuracy()))


## Visuals ---------------------------------------------------------------------------------

func _update_visuals(dt: float) -> void:
	var t := _song_t
	var bn := int(floor((t - _offset) / _ibi))
	if bn != _beat_no:
		_beat_no = bn
		_beat_pulse = 1.0
	_beat_pulse = maxf(0.0, _beat_pulse - dt * 5.0)
	var phase := fposmod((t - _offset) / _ibi, 1.0)
	_stage.update_fx(dt, _beat_pulse, phase, _beat_no, t)
	_mascot.beat_pulse = _beat_pulse
	_mascot.beat_phase = phase
	_mascot.beat_no = _beat_no
	_track.song_t = t
	_track.beat_pulse = _beat_pulse
	# mascot shows the next move; the HUD names it
	var nxt := -1
	for i in range(_next_idx, mini(_next_idx + 3, _cards.size())):
		if int(_cards[i]["state"]) == 0:
			nxt = i
			break
	if nxt >= 0 and _cards[nxt]["time"] - t < 4.5 * _ibi:
		var mv: String = _cards[nxt]["move"]
		if mv != _mascot._move:
			_mascot.show_move(mv)
		set_hud_text(DanceData.MOVES[mv]["name"])
	elif nxt < 0:
		_mascot.show_move("")
		set_hud_text("")
	else:
		set_hud_text("")
	# avatar frame: glows on success
	_flash = maxf(0.0, _flash - dt * 2.2)
	_avatar_box.border_color = Color(1, 1, 1, 0.5).lerp(_flash_col, clampf(_flash, 0.0, 1.0))
	_avatar_box.set_border_width_all(10 + int(8.0 * _flash))
