extends Node
func _ready() -> void:
	var acc = preload("res://tests/gesture_accuracy.gd").new()
	acc.debug_jump = true
	acc.debug_from = 1.6
	acc.debug_to = 2.1
	acc.run(self, 12, 12345, "two_webcams")
	for l in acc.log_lines: print(l)
	get_tree().quit()
