class_name DanceData
extends RefCounted
## Static data of "Dans Partisi": the moves, the levels and the song beat grids.

const BEATS_PATH := "res://games/dans/beats.json"
const MAX_LEVEL := 10

## Move ids in a stable order. `name` is the Turkish label shown under the card.
const MOVES := {
	"v_up": {"name": "Kollar yukarı", "color": Color("ff5d8f")},
	"t_pose": {"name": "Kollar yanda", "color": Color("3fa9f5")},
	"right_up": {"name": "Sağ el yukarı", "color": Color("ff8a3d")},
	"left_up": {"name": "Sol el yukarı", "color": Color("3ddc84")},
	"hips": {"name": "Eller belde", "color": Color("9b5de5")},
	"clap": {"name": "Alkış!", "color": Color("ffc93c")},
	"step_l": {"name": "Sola adım", "color": Color("2ec4b6")},
	"step_r": {"name": "Sağa adım", "color": Color("f15bb5")},
	"jump": {"name": "Zıpla!", "color": Color("ff4d6d")},
	"crouch": {"name": "Çömel", "color": Color("6a8cff")},
	"wave": {"name": "El salla", "color": Color("7bd957")},
	"point": {"name": "Disko!", "color": Color("ffa62b")},
}

## One entry per level. interval = beats between cards, window = half timing window (s, song time),
## start = first card beat, count = number of cards, pitch = playback speed (faster song for L8+).
const LEVELS := [
	{"song": "party_sector", "interval": 4, "count": 28, "window": 0.80, "pitch": 1.0,
		"moves": ["v_up", "t_pose", "right_up", "left_up"]},
	{"song": "party_sector", "interval": 4, "count": 32, "window": 0.72, "pitch": 1.0,
		"moves": ["v_up", "t_pose", "right_up", "left_up", "hips", "clap"]},
	{"song": "funky_house", "interval": 4, "count": 32, "window": 0.66, "pitch": 1.0,
		"moves": ["v_up", "t_pose", "right_up", "left_up", "hips", "clap", "crouch"]},
	{"song": "bouncy_hamster", "interval": 4, "count": 32, "window": 0.60, "pitch": 1.0,
		"moves": ["v_up", "t_pose", "right_up", "left_up", "hips", "clap", "crouch", "step_l", "step_r"]},
	{"song": "party_sector", "interval": 2, "count": 56, "window": 0.46, "pitch": 1.0,
		"moves": ["v_up", "t_pose", "right_up", "left_up", "hips", "clap", "crouch", "step_l", "step_r"]},
	{"song": "funky_house", "interval": 2, "count": 60, "window": 0.42, "pitch": 1.0,
		"moves": ["v_up", "t_pose", "right_up", "left_up", "hips", "clap", "crouch", "step_l", "step_r", "jump", "wave"]},
	{"song": "bouncy_hamster", "interval": 2, "count": 64, "window": 0.40, "pitch": 1.0,
		"moves": ["v_up", "t_pose", "right_up", "left_up", "hips", "clap", "crouch", "step_l", "step_r", "jump", "wave", "point"]},
	{"song": "party_sector", "interval": 2, "count": 80, "window": 0.37, "pitch": 1.1, "combo": 0.12,
		"moves": ["v_up", "t_pose", "right_up", "left_up", "hips", "clap", "crouch", "step_l", "step_r", "jump", "wave", "point"]},
	{"song": "funky_house", "interval": 2, "count": 66, "window": 0.35, "pitch": 1.15, "combo": 0.2,
		"moves": ["v_up", "t_pose", "right_up", "left_up", "hips", "clap", "crouch", "step_l", "step_r", "jump", "wave", "point"]},
	{"song": "bouncy_hamster", "interval": 2, "count": 66, "window": 0.33, "pitch": 1.2, "combo": 0.28,
		"moves": ["v_up", "t_pose", "right_up", "left_up", "hips", "clap", "crouch", "step_l", "step_r", "jump", "wave", "point"]},
]

const FIRST_CARD_BEAT := 8
## Beats the card strip shows ahead of the "now" line.
const LEAD_BEATS := 7.0

static var _beats: Dictionary = {}


static func beats() -> Dictionary:
	if _beats.is_empty():
		var f := FileAccess.open(BEATS_PATH, FileAccess.READ)
		if f != null:
			var parsed: Variant = JSON.parse_string(f.get_as_text())
			if parsed is Dictionary:
				_beats = (parsed as Dictionary)["songs"]
	return _beats


static func song(name: String) -> Dictionary:
	return beats().get(name, {})


static func beat_len(name: String) -> float:
	return 60.0 / float(song(name)["bpm"])


## Time (seconds into the audio stream) of beat number n of a song.
static func beat_time(name: String, n: float) -> float:
	var s := song(name)
	return float(s["offset"]) + n * 60.0 / float(s["bpm"])


static func level_cfg(level: int) -> Dictionary:
	return LEVELS[clampi(level - 1, 0, LEVELS.size() - 1)]


## Builds the card list for a level: [{move, beat (float), time (song seconds), window}].
## Deterministic for a given level so the level can be retried.
static func make_cards(level: int, age := 6) -> Array[Dictionary]:
	var cfg := level_cfg(level)
	var song_name: String = cfg["song"]
	var pool: Array = cfg["moves"]
	var interval: int = cfg["interval"]
	var rng := RandomNumberGenerator.new()
	rng.seed = 7000 + level * 131
	var cards: Array[Dictionary] = []
	var beat := float(FIRST_CARD_BEAT)
	var combo_p: float = cfg.get("combo", 0.0)
	var last := ""
	var recent: Array[String] = []
	# Level 1 and 2 introduce the moves one by one in order, then shuffle.
	var i := 0
	while i < int(cfg["count"]):
		var m := ""
		if i < pool.size() and level <= 2:
			m = pool[i]
		else:
			for _try in 12:
				m = pool[rng.randi() % pool.size()]
				if m != last and not (recent.size() >= 2 and m == recent[recent.size() - 2]):
					break
		last = m
		recent.append(m)
		if recent.size() > 3:
			recent.pop_front()
		cards.append({"move": m, "beat": beat})
		i += 1
		# Combo: a quick second card one beat later (only on faster levels).
		var gap := float(interval)
		if combo_p > 0.0 and i < int(cfg["count"]) and rng.randf() < combo_p and i > 4:
			gap = 1.0
		beat += gap
	var base_w: float = cfg["window"]
	# Younger children get a more generous window.
	var age_k := lerpf(1.2, 1.0, clampf((age - 4) / 4.0, 0.0, 1.0))
	for k in cards.size():
		var c := cards[k]
		var bt: float = c["beat"]
		var bl := beat_len(song_name)
		var gap_prev := 99.0 if k == 0 else (bt - float(cards[k - 1]["beat"])) * bl
		var gap_next := 99.0 if k == cards.size() - 1 else (float(cards[k + 1]["beat"]) - bt) * bl
		var w := minf(base_w * age_k, 0.45 * minf(gap_prev, gap_next))
		c["window"] = w
		c["time"] = beat_time(song_name, bt)
		c["state"] = 0
	return cards
