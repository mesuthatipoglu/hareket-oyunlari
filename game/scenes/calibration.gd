extends Control
## Movement calibration ("Hareket Ayarı"): places the child, measures height, step and jump,
## and checks every gesture once. Takes about 30 seconds. Results go into the player's profile.

var _avatar: SkeletonAvatar
var _title: Label
var _hint: Label
var _checks: VBoxContainer
var _step := 0
var _t := 0.0
var _ok_t := 0.0
var _lane := LaneTracker.new()
var _jump := JumpDetector.new()
var _crouch := CrouchDetector.new()
var _max_step := 0.0
var _max_jump := 0.0
var _check_labels: Array[Label] = []
var _done_button: HoverButton

const STEPS := [
	["Kameranın karşısına geç", "Bütün vücudun ekranda görünsün."],
	["Dik dur, kollarını yana aç", "Uçak gibi! Biraz öyle bekle."],
	["Sağa bir adım at", "Sonra ortaya geri gel."],
	["Sola bir adım at", "Sonra ortaya geri gel."],
	["Şimdi zıpla!", "Yukarı, tavşan gibi!"],
	["Şimdi eğil!", "Kafanı eğ, sonra kalk."],
	["Elini kaldır", "Eli 'Bitti' düğmesine götür ve bekle."],
]


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(MenuBackground.new())
	Overlay.cursor_enabled = false
	Overlay.presence_prompts = false

	_avatar = SkeletonAvatar.new()
	_avatar.position = Vector2(1060, 130)
	_avatar.size = Vector2(760, 900)
	_avatar.follow_position = true
	add_child(_avatar)

	_title = UIStyle.label("", 88, UIStyle.YELLOW, 18)
	_title.position = Vector2(60, 60)
	_title.size = Vector2(1000, 260)
	_title.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	add_child(_title)
	_hint = UIStyle.label("", 52)
	_hint.position = Vector2(60, 320)
	_hint.size = Vector2(1000, 140)
	_hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	add_child(_hint)

	_checks = VBoxContainer.new()
	_checks.position = Vector2(80, 500)
	_checks.add_theme_constant_override("separation", 4)
	add_child(_checks)
	for s in STEPS:
		var l := UIStyle.label("○  " + s[0], 40, Color(1, 1, 1, 0.5), 8)
		l.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
		_checks.add_child(l)
		_check_labels.append(l)

	_done_button = HoverButton.new()
	_done_button.text = "Bitti"
	_done_button.base_color = UIStyle.GREEN
	_done_button.font_size = 72
	_done_button.custom_minimum_size = Vector2(420, 220)
	_done_button.size = Vector2(420, 220)
	_done_button.position = Vector2(1450, 140)
	_done_button.visible = false
	_done_button.pressed.connect(_finish)
	add_child(_done_button)
	_set_step(0)


func _exit_tree() -> void:
	Overlay.presence_prompts = true


func _set_step(i: int) -> void:
	_step = i
	_t = 0.0
	_ok_t = 0.0
	if i < STEPS.size():
		_title.text = STEPS[i][0]
		_hint.text = STEPS[i][1]
	for k in _check_labels.size():
		var l := _check_labels[k]
		if k < i:
			l.text = "✓  " + STEPS[k][0]
			l.add_theme_color_override("font_color", UIStyle.GREEN)
		elif k == i:
			l.text = "▶  " + STEPS[k][0]
			l.add_theme_color_override("font_color", UIStyle.YELLOW)
		else:
			l.text = "○  " + STEPS[k][0]
			l.add_theme_color_override("font_color", Color(1, 1, 1, 0.5))
	if i > 0:
		Audio.play_sfx("star")
	if i == 6:
		Overlay.cursor_enabled = true
		_done_button.visible = true


func _process(dt: float) -> void:
	var b: BodyState = Kinect.body
	_t += dt
	_lane.update(b, dt)
	var jumped := _jump.update(b, dt)
	var crouched := _crouch.update(b, dt)
	if not b.tracked:
		if _step > 0 and _step < 6:
			_hint.text = "Seni göremiyorum, kameranın karşısına geç."
		return
	match _step:
		0:
			var feet_ok := b.is_visible(KJ.ANKLE_L) and b.is_visible(KJ.ANKLE_R)
			var dist_ok := b.distance() > 1.5 and b.distance() < 3.8 if Kinect.active_sources.has("kinect") or Kinect.is_simulated() else true
			if b.has_baseline and feet_ok and dist_ok:
				_ok_t += dt
				_hint.text = "Süper! Öyle kal..."
			else:
				_ok_t = 0.0
				_hint.text = STEPS[0][1] if dist_ok else ("Biraz geri git" if b.distance() <= 1.5 else "Biraz yaklaş")
			if _ok_t > 1.0:
				_set_step(1)
		1:
			var wl := b.joint(KJ.WRIST_L)
			var wr := b.joint(KJ.WRIST_R)
			var span := absf(wr.x - wl.x)
			var arms_level := absf(wl.y - b.joint(KJ.SHOULDER_L).y) < 0.15 * b.height and absf(wr.y - b.joint(KJ.SHOULDER_R).y) < 0.15 * b.height
			if span > 0.75 * b.height and arms_level and b.velocity[KJ.SPINE_BASE].length() < 0.3:
				_ok_t += dt
			else:
				_ok_t = maxf(0.0, _ok_t - dt)
			if _ok_t > 1.2:
				# Lock this as the home position for the middle lane.
				b.center_x = b.joint(KJ.SPINE_BASE).x
				b.center_locked = true
				var prof := _profile()
				prof["height"] = snappedf(b.height, 0.01)
				prof["arm_span"] = snappedf(span, 0.01)
				_set_step(2)
		2, 3:
			var dir := 1.0 if _step == 2 else -1.0
			var off := b.lateral_offset() * dir
			if off > 0.07 * b.height:
				_max_step = maxf(_max_step, off)
				_ok_t = 0.01  # reached the side
			if _ok_t > 0.0 and absf(b.lateral_offset()) < 0.05 * b.height:
				var prof := _profile()
				if _step == 2:
					prof["step"] = snappedf(_max_step, 0.01)
				else:
					prof["step"] = snappedf((float(prof.get("step", _max_step)) + _max_step) * 0.5, 0.01)
				_max_step = 0.0
				_set_step(_step + 1)
		4:
			_max_jump = maxf(_max_jump, b.hip_rise())
			if jumped:
				_ok_t = 0.01
			if _ok_t > 0.0:
				_ok_t += dt
				if _ok_t > 0.6:
					_profile()["jump"] = snappedf(_max_jump, 0.01)
					_set_step(5)
			elif _t > 6.0:
				_hint.text = "Biraz daha yükseğe zıpla!"
		5:
			if crouched:
				_ok_t = 0.01
			if _ok_t > 0.0 and not crouched:
				_set_step(6)
		6:
			_avatar.highlight_joints = [KJ.HAND_R, KJ.HAND_L] if Overlay.cursor_active else []


func _profile() -> Dictionary:
	if not Config.profiles.has(Config.profile):
		Config.profiles[Config.profile] = {"name": Config.profile, "age": 6}
	return Config.profiles[Config.profile]


func _finish() -> void:
	Config.save_settings()
	var b: BodyState = Kinect.body
	var prof := _profile()
	b.step_hint = float(prof.get("step", 0.0))
	b.jump_hint = float(prof.get("jump", 0.0))
	Audio.play_sfx("win")
	Games.go_menu()
