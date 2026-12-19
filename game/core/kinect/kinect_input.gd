extends Node
## Autoload "Kinect": the single entry point for body input.
##
## Sources:
##   udp    – live data from KinectBridge.exe (started automatically on Windows if found)
##   sim    – keyboard/mouse simulator (no camera needed)
##   replay – a .jsonl recording made with `KinectBridge.exe --record file.jsonl`
##   script – driven by a VirtualChild from code (tests)
##
## Command line (after `--`):  --sim   --replay=path.jsonl   --port=7777   --no-bridge
## Keys: F2 toggles the simulator at any time.

signal player_found
signal player_lost
signal sensor_status_changed(available: bool)
signal source_changed(source_name: String)

enum Source { UDP, SIM, REPLAY, SCRIPT }

var source := Source.UDP
var port := 7777
## The active player's body (always valid object; check body.tracked).
var body := BodyState.new()
## All bodies of the last frame in world space: Array[Dictionary{id, joints}]
var all_bodies: Array = []
var sensor_available := false
var last_packet_time := -100.0
## Floor plane in camera space as (a,b,c,d); null if never seen.
var floor_plane = null
## Virtual child used by SIM / SCRIPT sources.
var sim_child := VirtualChild.new(1.15, 7)

var _udp := PacketPeerUDP.new()
var _bridge_pid := -1
var _replay_lines: PackedStringArray = []
var _replay_idx := 0
var _replay_t0 := 0.0
var _replay_clock := 0.0
var _time := 0.0
var _lost_timer := 0.0
var _pending: Dictionary = {}
var _sim_accum := 0.0
var _stage_basis := Basis.IDENTITY
var _stage_offset := 0.0


func _ready() -> void:
	process_priority = -100  # update before any game logic
	process_mode = Node.PROCESS_MODE_ALWAYS
	var args := OS.get_cmdline_user_args()
	var want_bridge := true
	for a in args:
		if a == "--sim":
			source = Source.SIM
		elif a.begins_with("--replay="):
			load_replay(a.substr(9))
		elif a.begins_with("--port="):
			port = int(a.substr(7))
		elif a == "--no-bridge":
			want_bridge = false
	_udp.bind(port, "127.0.0.1")
	if want_bridge and source == Source.UDP:
		_start_bridge()


func _exit_tree() -> void:
	_stop_bridge()


func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_CLOSE_REQUEST:
		_stop_bridge()


# --- Bridge process --------------------------------------------------------------------

func _bridge_path() -> String:
	var dir := OS.get_executable_path().get_base_dir()
	for p in [dir.path_join("KinectBridge/KinectBridge.exe"), dir.path_join("KinectBridge.exe")]:
		if FileAccess.file_exists(p):
			return p
	return ""


func _start_bridge() -> void:
	if OS.get_name() != "Windows":
		return
	var path := _bridge_path()
	if path == "":
		push_warning("KinectBridge.exe bulunamadı; simülatör için F2.")
		return
	_bridge_pid = OS.create_process(path, ["--port", str(port), "--quiet"], false)


func _stop_bridge() -> void:
	if _bridge_pid > 0:
		OS.kill(_bridge_pid)
		_bridge_pid = -1


# --- Source control -------------------------------------------------------------------

func set_source(s: Source) -> void:
	if s == source:
		return
	source = s
	_lose_player()
	source_changed.emit(source_name())


func source_name() -> String:
	return ["Kinect", "Simülatör", "Kayıt", "Test"][source]


func load_replay(path: String) -> bool:
	var f := FileAccess.open(path, FileAccess.READ)
	if f == null:
		push_error("Kayıt açılamadı: " + path)
		return false
	_replay_lines = f.get_as_text().split("\n", false)
	_replay_idx = 0
	_replay_clock = 0.0
	_replay_t0 = -1.0
	source = Source.REPLAY
	return true


func is_simulated() -> bool:
	return source != Source.UDP


# --- Per-frame update -----------------------------------------------------------------

func _unhandled_key_input(event: InputEvent) -> void:
	var k := event as InputEventKey
	if k == null:
		return
	if k.pressed and not k.echo and k.keycode == KEY_F2:
		set_source(Source.UDP if source == Source.SIM else Source.SIM)
		get_viewport().set_input_as_handled()


func _process(dt: float) -> void:
	step(dt)


## Advances input by dt. Called every frame by _process; tests call it directly.
func step(dt: float) -> void:
	_time += dt
	var packet: Dictionary = {}
	match source:
		Source.UDP:
			packet = _poll_udp()
		Source.SIM:
			_drive_sim_from_keyboard()
			packet = _sim_packet(dt)
		Source.SCRIPT:
			packet = _sim_packet(dt)
		Source.REPLAY:
			packet = _poll_replay(dt)
	if not packet.is_empty():
		_consume(packet, dt)
	else:
		_lost_timer += dt
		if body.tracked and _lost_timer > 0.6:
			_lose_player()
	var avail: bool = source != Source.UDP or (_time - last_packet_time < 2.0 and _pending.get("sensor", false))
	if avail != sensor_available:
		sensor_available = avail
		sensor_status_changed.emit(avail)


func _poll_udp() -> Dictionary:
	var latest := {}
	while _udp.get_available_packet_count() > 0:
		var txt := _udp.get_packet().get_string_from_utf8()
		var p := BodyFrame.parse_packet(txt)
		if p.is_empty():
			continue
		last_packet_time = _time
		_pending = p
		if not p["heartbeat"]:
			latest = p
	return latest


func _sim_packet(dt: float) -> Dictionary:
	# Kinect delivers 30 frames per second; mimic that cadence.
	_sim_accum += dt
	sim_child.advance(dt)
	if _sim_accum < 1.0 / 30.0:
		return {}
	var frame_dt := _sim_accum
	_sim_accum = 0.0
	var p := {"t": int(_time * 1000), "sensor": true, "heartbeat": false,
		"floor": sim_child.rig.floor_plane(), "bodies": [sim_child.frame()], "dt": frame_dt}
	_pending = p
	return p


func _poll_replay(dt: float) -> Dictionary:
	if _replay_lines.is_empty():
		return {}
	_replay_clock += dt
	var latest := {}
	while _replay_idx < _replay_lines.size():
		var p := BodyFrame.parse_packet(_replay_lines[_replay_idx])
		if p.is_empty():
			_replay_idx += 1
			continue
		if _replay_t0 < 0.0:
			_replay_t0 = p["t"] / 1000.0
		if p["t"] / 1000.0 - _replay_t0 > _replay_clock:
			break
		latest = p
		_replay_idx += 1
	if _replay_idx >= _replay_lines.size():
		_replay_idx = 0
		_replay_clock = 0.0
	if not latest.is_empty():
		_pending = latest
	return latest


func _drive_sim_from_keyboard() -> void:
	var c := sim_child
	var h := c.rig.height
	var lane_w := 0.2 * h
	if Input.is_key_pressed(KEY_LEFT) or Input.is_key_pressed(KEY_A):
		c.target_x = -lane_w * 1.3
	elif Input.is_key_pressed(KEY_RIGHT) or Input.is_key_pressed(KEY_D):
		c.target_x = lane_w * 1.3
	else:
		c.target_x = 0.0
	if Input.is_key_pressed(KEY_SPACE) or Input.is_key_pressed(KEY_UP) or Input.is_key_pressed(KEY_W):
		c.start_jump(0.12)
	c.crouch_target = 0.85 if (Input.is_key_pressed(KEY_DOWN) or Input.is_key_pressed(KEY_S)) else 0.0
	c.hands_up = Input.is_key_pressed(KEY_H)
	c.flapping = Input.is_key_pressed(KEY_F)
	# Mouse controls the right hand while it is inside the window (G lowers the hand).
	var vp := get_viewport()
	if vp != null and not Input.is_key_pressed(KEY_G):
		var m := vp.get_mouse_position() / vp.get_visible_rect().size
		if m.x >= 0.0 and m.x <= 1.0 and m.y >= 0.0 and m.y <= 1.0:
			c.mouse_hand = HandCursor.screen_to_right_hand_offset(m, h)
		else:
			c.mouse_hand = null
	else:
		c.mouse_hand = null


func _consume(p: Dictionary, dt: float) -> void:
	var fl = p.get("floor")
	if fl != null:
		_set_floor(fl)
	_lost_timer = 0.0
	var bodies: Array = p["bodies"]
	all_bodies.clear()
	var best: BodyFrame = null
	var best_score := INF
	for b: BodyFrame in bodies:
		var w := _to_world(b.joints)
		all_bodies.append({"id": b.id, "joints": w})
		var hip := w[KJ.SPINE_BASE]
		# Prefer the current player; otherwise the one closest to the centre at a good distance.
		var score := absf(hip.x) * 2.0 + absf(hip.z - 2.4)
		if body.tracked and b.id == body.id:
			score = -1.0
		if score < best_score:
			best_score = score
			best = b
	if best == null:
		if body.tracked:
			_lost_timer += dt
			if _lost_timer > 0.6:
				_lose_player()
		return
	var frame_dt: float = p.get("dt", dt)
	if not body.tracked or best.id != body.id:
		var was := body.tracked
		body.reset(best.id)
		if not was:
			player_found.emit()
	body.update(_to_world(best.joints), best.states, best.hand_left, best.hand_right, _time, maxf(frame_dt, 1.0 / 60.0))


func _lose_player() -> void:
	if body.tracked:
		body.tracked = false
		player_lost.emit()


func _set_floor(fl: Vector4) -> void:
	floor_plane = fl
	var up := Vector3(fl.x, fl.y, fl.z).normalized()
	var fwd := Vector3(0, 0, 1) - up * up.z
	fwd = fwd.normalized()
	var right := up.cross(fwd).normalized()
	_stage_basis = Basis(right, up, fwd).transposed()
	_stage_offset = fl.w


## Kinect camera space -> floor-aligned world space.
func _to_world(cam: PackedVector3Array) -> PackedVector3Array:
	var out := PackedVector3Array()
	out.resize(cam.size())
	if floor_plane == null:
		# Floor not seen yet: assume a level sensor ~0.9 m high.
		for i in cam.size():
			out[i] = cam[i] + Vector3(0, 0.9, 0)
		return out
	for i in cam.size():
		var w := _stage_basis * cam[i]
		w.y += _stage_offset
		out[i] = w
	return out


## Tests: drive the input with a VirtualChild instead of a sensor.
func use_script_child(child: VirtualChild) -> void:
	sim_child = child
	source = Source.SCRIPT
	_lose_player()
	_sim_accum = 0.0
