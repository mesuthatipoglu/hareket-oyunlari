extends Node
## Game test (no camera, no display):
##   godot --headless --path game res://games/dans/tests/test_dans.tscn [-- --quick]
## 1. beat data  2. card/beat-grid sync  3. audio clock follows the real playback position
## 4. scripted virtual children dance whole levels  5. a level also completes without any input.

const TEST_ID := "_dans_test"

var failures := 0
var quick := false


func check(cond: bool, msg: String) -> void:
	if cond:
		print("  ok   ", msg)
	else:
		failures += 1
		print("  FAIL ", msg)


func _ready() -> void:
	quick = OS.get_cmdline_user_args().has("--quick")
	Kinect.set_process(false)
	print("== 1. Beat data")
	_test_beat_data()
	print("== 2. Level / card layout")
	_test_levels()
	print("== 3. Audio clock")
	await _test_audio_clock()
	print("== 4. Scripted dancing")
	var levels := [1, 4] if quick else [1, 4, 7, 10]
	for lv: int in levels:
		await _dance_level(lv)
	print("== 5. No input still finishes with a star")
	await _idle_level(2 if quick else 1)
	# restore the real progress file
	Config.progress.erase(TEST_ID)
	Config.high_scores.erase(TEST_ID)
	Config.save_settings()
	print("\ndans: %d failures" % failures)
	get_tree().quit(1 if failures > 0 else 0)


func _test_beat_data() -> void:
	var expect := {"funky_house": 128, "bouncy_hamster": 130, "party_sector": 120}
	for name: String in expect:
		var s := DanceData.song(name)
		check(not s.is_empty(), "%s: beat data loads" % name)
		if s.is_empty():
			continue
		check(int(s["bpm"]) == int(expect[name]), "%s: bpm %d" % [name, int(s["bpm"])])
		var ibi := 60.0 / float(s["bpm"])
		var worst := 0.0
		for b: float in s["detected_beats"]:
			var n := roundf((b - float(s["offset"])) / ibi)
			worst = maxf(worst, absf(b - (float(s["offset"]) + n * ibi)))
		check(worst < 0.03, "%s: grid matches the %d detected beats (worst error %.1f ms)" % [name, (s["detected_beats"] as Array).size(), worst * 1000.0])
		check(ResourceLoader.exists(s["path"]), "%s: audio file exists" % name)


func _test_levels() -> void:
	var prev_w := 9.0
	var prev_int := 99
	var prev_moves := 0
	for lv in range(1, DanceData.MAX_LEVEL + 1):
		var cfg := DanceData.level_cfg(lv)
		var cards := DanceData.make_cards(lv, 6)
		var s := DanceData.song(cfg["song"])
		var last: float = cards[cards.size() - 1]["time"]
		var ibi := 60.0 / float(s["bpm"])
		check(last + 2.0 < float(s["duration"]), "L%d: last card %.1fs fits the %s (%.1fs)" % [lv, last, cfg["song"], float(s["duration"])])
		var on_grid := true
		for c in cards:
			var n := (float(c["time"]) - float(s["offset"])) / ibi
			if absf(n - roundf(n)) > 1e-6 or absf(n - float(c["beat"])) > 1e-6:
				on_grid = false
		check(on_grid, "L%d: every card lies exactly on a beat" % lv)
		var real_len := (last - float(cards[0]["time"]) + 7.0 * ibi) / float(cfg["pitch"])
		check(real_len > 45.0 and real_len < 100.0, "L%d: about %.0f s long, %d cards" % [lv, real_len, cards.size()])
		check(float(cfg["window"]) <= prev_w and int(cfg["interval"]) <= prev_int and (cfg["moves"] as Array).size() >= prev_moves, "L%d: not easier than L%d" % [lv, lv - 1])
		prev_w = cfg["window"]
		prev_int = cfg["interval"]
		prev_moves = (cfg["moves"] as Array).size()
		var gaps_ok := true
		for k in cards.size() - 1:
			if float(cards[k]["window"]) + float(cards[k + 1]["window"]) > (float(cards[k + 1]["time"]) - float(cards[k]["time"])) * 0.95:
				gaps_ok = false
		check(gaps_ok, "L%d: timing windows never overlap" % lv)
		var pool: Array = cfg["moves"]
		var seen := {}
		for c in cards:
			check(pool.has(c["move"]), "L%d card move allowed" % lv) if not pool.has(c["move"]) else null
			seen[c["move"]] = true
		check(seen.size() == pool.size(), "L%d: all %d moves of the level appear" % [lv, pool.size()])
	check(DanceData.level_cfg(1)["interval"] == 4 and (DanceData.level_cfg(1)["moves"] as Array).size() == 4, "L1: a move every 4 beats, 4 easy moves")
	check(float(DanceData.level_cfg(8)["pitch"]) > 1.0, "L8+: faster song")


func _make_game(level: int, use_audio: bool) -> Node:
	var packed: PackedScene = load("res://games/dans/dans.tscn")
	var g: Node = packed.instantiate()
	g._use_audio = use_audio
	add_child(g)
	g.set_process(false)
	g.game_id = TEST_ID
	g._begin_level(level)
	return g


func _step(g: Node, dt: float) -> void:
	Kinect.step(dt)
	g._process(dt)


func _stand_still(g: Node, secs: float) -> void:
	for i in int(secs * 60.0):
		_step(g, 1.0 / 60.0)


func _test_audio_clock() -> void:
	var c := VirtualChild.new(1.1, 3)
	c.idle(60.0)
	Kinect.use_script_child(c)
	var g := _make_game(1, true)
	# wait for the child to be tracked, then run the countdown in real time
	var t_last := Time.get_ticks_usec()
	var t0 := t_last
	var max_err := 0.0
	var sum_err := 0.0
	var samples := 0
	while (Time.get_ticks_usec() - t0) < 7.0e6:
		await get_tree().process_frame
		var now := Time.get_ticks_usec()
		var dt := minf((now - t_last) / 1.0e6, 0.1)
		t_last = now
		_step(g, dt)
		if g._audio_started and g._player.playing and g._audio_real > 1.5:
			var pos: float = g._player.get_playback_position() + (AudioServer.get_time_since_last_mix() - AudioServer.get_output_latency())
			max_err = maxf(max_err, absf(pos - g._song_t))
			sum_err += absf(pos - g._song_t)
			samples += 1
	check(g._audio_started and g._player.playing, "music started after the countdown")
	check(samples > 30, "audio clock sampled %d times" % samples)
	var mean_err := sum_err / maxf(1.0, float(samples))
	check(mean_err < 0.03 and max_err < 0.15, "game clock follows the audio playback position (mean error %.1f ms, max %.0f ms)" % [mean_err * 1000.0, max_err * 1000.0])
	g.queue_free()
	await get_tree().process_frame


func _dance_level(lv: int) -> void:
	var h := 1.04 if lv % 2 == 1 else 1.28
	var c := VirtualChild.new(h, 40 + lv)
	c.noise = 0.012
	c.idle(1.0)
	Kinect.use_script_child(c)
	var g := _make_game(lv, false)
	var cards: Array = g._cards
	var k := 0
	var dt := 1.0 / 60.0
	var frames := 0
	var clock_err := 0.0
	var start_t: float = -1.0
	var started_frames := 0
	var prev_arm := false
	var beat_ok := true
	while not g.finished and frames < 60 * 130:
		# queue the scripted pose so that the child arrives just before the card's beat
		if g.running and k < cards.size():
			var card: Dictionary = cards[k]
			var move: String = card["move"]
			var fast: bool = float(g._cfg["interval"]) * g._ibi / float(g._pitch) < 1.2
			var turbo: bool = float(g._pitch) > 1.1
			var mv := 0.12 if turbo else (0.17 if fast else 0.3)
			var hold := 0.08 if turbo else (0.3 if fast else 0.5)
			var relax_t := 0.1 if turbo else 0.15
			var arm_move := move in ["v_up", "t_pose", "right_up", "left_up", "hips", "clap", "point", "wave"]
			var one_arm := move in ["right_up", "left_up"]
			var need := 0.1
			if arm_move:
				need += (0.0 if move == "wave" else (1.0 if one_arm else 2.0)) * mv + (2.0 * relax_t if prev_arm else 0.0) + (0.65 if move == "wave" else 0.0)
			elif move == "jump":
				need = 0.25
			else:
				need = 0.5
			if g._song_t >= float(card["time"]) - need * float(g._pitch):
				if prev_arm:
					DancePoseScript.relax(c, relax_t)
				DancePoseScript.queue_pose(c, move, hold if arm_move else 0.1, mv)
				prev_arm = arm_move
				k += 1
		_step(g, dt)
		frames += 1
		if g.running:
			if start_t < 0.0:
				start_t = g._song_t
				started_frames = frames
			var expect: float = start_t + float(frames - started_frames) * dt * float(g._pitch)
			clock_err = maxf(clock_err, absf(g._song_t - expect))
			var bn := int(floor((g._song_t - g._offset) / g._ibi))
			if bn != g._beat_no:
				beat_ok = false
	var res: Array = g.log_results
	var perfect := res.count(1)
	var good := res.count(2)
	var miss := res.count(3)
	print("  L%d (child %.2f m): %d cards, Harika %d, Güzel %d, Kaçtı %d, accuracy %.2f, stars %d, score %d, %.0f s game time" % [
		lv, h, cards.size(), perfect, good, miss, g.accuracy(), g.stars_for(g.accuracy()), g.score, frames / 60.0])
	var missed: Array[String] = []
	for ci in cards.size():
		if int(cards[ci]["state"]) == 3:
			missed.append("%d:%s" % [ci, cards[ci]["move"]])
	if not missed.is_empty():
		print("  missed cards: ", ", ".join(missed))
	check(g.finished, "L%d completes" % lv)
	check(res.size() == cards.size(), "L%d: every card was judged" % lv)
	var rate := float(perfect + good) / maxf(1.0, float(cards.size()))
	var need_rate := 0.8 if lv <= 7 else 0.5
	check(rate >= need_rate, "L%d: scripted dancer hits %.0f%% of the cards (>= %.0f%%)" % [lv, rate * 100.0, need_rate * 100.0])
	check(clock_err < 0.002, "L%d: song clock advances exactly with frame time x pitch (error %.2f ms)" % [lv, clock_err * 1000.0])
	check(beat_ok, "L%d: beat counter is on the beat grid" % lv)
	g.queue_free()
	await get_tree().process_frame


func _idle_level(lv: int) -> void:
	var c := VirtualChild.new(1.1, 5)
	c.idle(300.0)
	Kinect.use_script_child(c)
	var g := _make_game(lv, false)
	var frames := 0
	while not g.finished and frames < 60 * 140:
		_step(g, 1.0 / 60.0)
		frames += 1
	check(g.finished, "L%d finishes with no input after %.0f s" % [lv, frames / 60.0])
	check(g.stars_for(g.accuracy()) >= 1, "L%d: at least one star (never a fail)" % lv)
	var res: Array = g.log_results
	print("  idle L%d: Harika %d, Güzel %d, Kaçtı %d of %d" % [lv, res.count(1), res.count(2), res.count(3), g._cards.size()])
	g.queue_free()
	await get_tree().process_frame
