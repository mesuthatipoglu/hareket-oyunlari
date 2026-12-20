extends Node
## Autoload "Config": persistent settings (user://settings.cfg).

signal changed

const PATH := "user://settings.cfg"

## Input devices -----------------------------------------------------------------------
## Use the Kinect v2 (if connected).
var use_kinect := true
## Webcam indices to use (as listed by CameraBridge --list). Empty = no webcams.
var cameras: Array[int] = []
## Remembered names for display.
var camera_names := {}
## Horizontal field of view of webcams in degrees.
var camera_hfov := 70.0

## Graphics: 0 full, 1 lighter, 2 lightest (set automatically by Quality when the PC is slow).
var quality_level := 0

## Audio -------------------------------------------------------------------------------
var music_volume := 0.8
var sfx_volume := 1.0

## Players -----------------------------------------------------------------------------
## Last selected profile id.
var profile := "kucuk"
## Per-profile data written by calibration: {id: {name, height, ...}}.
var profiles := {
	"kucuk": {"name": "Küçük", "age": 4},
	"buyuk": {"name": "Büyük", "age": 8},
}

## Progress: {game_id: {profile_id: highest_level_unlocked}}
var progress := {}
var high_scores := {}


func _ready() -> void:
	load_settings()


func load_settings() -> void:
	var cf := ConfigFile.new()
	if cf.load(PATH) != OK:
		return
	use_kinect = cf.get_value("input", "use_kinect", use_kinect)
	var cams: Array = cf.get_value("input", "cameras", [])
	cameras.clear()
	for c in cams:
		cameras.append(int(c))
	camera_names = cf.get_value("input", "camera_names", {})
	camera_hfov = cf.get_value("input", "camera_hfov", camera_hfov)
	quality_level = cf.get_value("graphics", "quality", quality_level)
	music_volume = cf.get_value("audio", "music", music_volume)
	sfx_volume = cf.get_value("audio", "sfx", sfx_volume)
	profile = cf.get_value("players", "profile", profile)
	var p: Dictionary = cf.get_value("players", "profiles", {})
	for k in p.keys():
		profiles[k] = p[k]
	progress = cf.get_value("progress", "levels", {})
	high_scores = cf.get_value("progress", "high_scores", {})


func save_settings() -> void:
	var cf := ConfigFile.new()
	cf.set_value("input", "use_kinect", use_kinect)
	cf.set_value("input", "cameras", cameras)
	cf.set_value("input", "camera_names", camera_names)
	cf.set_value("input", "camera_hfov", camera_hfov)
	cf.set_value("graphics", "quality", quality_level)
	cf.set_value("audio", "music", music_volume)
	cf.set_value("audio", "sfx", sfx_volume)
	cf.set_value("players", "profile", profile)
	cf.set_value("players", "profiles", profiles)
	cf.set_value("progress", "levels", progress)
	cf.set_value("progress", "high_scores", high_scores)
	cf.save(PATH)
	changed.emit()


func profile_data() -> Dictionary:
	return profiles.get(profile, {})


## Age of the current player (4 or 8 by default); games use it for difficulty.
func player_age() -> int:
	return int(profile_data().get("age", 6))


func unlocked_level(game_id: String) -> int:
	return int(progress.get(game_id, {}).get(profile, 1))


func unlock_level(game_id: String, level: int) -> void:
	if game_id == "":
		return  # tests / scenes started without the menu
	if not progress.has(game_id):
		progress[game_id] = {}
	if level > unlocked_level(game_id):
		progress[game_id][profile] = level
		save_settings()


func high_score(game_id: String) -> int:
	return int(high_scores.get(game_id, {}).get(profile, 0))


## Returns true if this is a new record.
func submit_score(game_id: String, score: int) -> bool:
	if game_id == "" or score <= high_score(game_id):
		return false
	if not high_scores.has(game_id):
		high_scores[game_id] = {}
	high_scores[game_id][profile] = score
	save_settings()
	return true
