extends Node
## Autoload "Games": game registry and scene navigation.
##
## Games are discovered from res://games/<id>/info.tres (GameInfo).

const MENU_SCENE := "res://scenes/main_menu.tscn"
const CALIBRATION_SCENE := "res://scenes/calibration.tscn"
const SETTINGS_SCENE := "res://scenes/settings.tscn"

var games: Array[GameInfo] = []
var current: GameInfo = null
## Level the next game start should use (set by the level picker).
var start_level := 1


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_discover()
	Overlay.exit_confirmed.connect(go_menu)


func _discover() -> void:
	games.clear()
	for dir in ResourceLoader.list_directory("res://games/"):
		if not dir.ends_with("/"):
			continue
		var path := "res://games/" + dir + "info.tres"
		if ResourceLoader.exists(path):
			var info := load(path) as GameInfo
			if info != null and info.scene != "" and (not info.hidden or OS.get_cmdline_user_args().has("--show-hidden")):
				games.append(info)
	games.sort_custom(func(a: GameInfo, b: GameInfo) -> bool: return a.order < b.order)


func get_info(id: String) -> GameInfo:
	for g in games:
		if g.id == id:
			return g
	return null


func start_game(id: String, level := -1) -> void:
	var info := get_info(id)
	if info == null:
		push_error("Oyun bulunamadı: " + id)
		return
	current = info
	start_level = level if level > 0 else Config.unlocked_level(id)
	_change(info.scene, true)


func go_menu() -> void:
	current = null
	get_tree().paused = false
	_change(MENU_SCENE, false)


func open_calibration() -> void:
	_change(CALIBRATION_SCENE, true)


func open_settings() -> void:
	_change(SETTINGS_SCENE, true)


func _change(scene: String, exit_enabled: bool) -> void:
	Overlay.fade(func() -> void:
		get_tree().paused = false
		Overlay.exit_gesture_enabled = exit_enabled
		Overlay.cursor_enabled = true
		Overlay.show_hint("")
		get_tree().change_scene_to_file(scene))
