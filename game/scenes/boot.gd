extends Control
## First scene: goes to calibration the first time, otherwise straight to the menu.


func _ready() -> void:
	await get_tree().process_frame
	var prof: Dictionary = Config.profile_data()
	if not prof.has("height") and not Kinect.is_simulated():
		Games.open_calibration()
	else:
		Games.go_menu()
