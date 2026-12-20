extends Node
## Autoload "Kinect": the single entry point for body input, whatever the camera.
##
## Live sources (chosen in Settings, see Config):
##   kinect – KinectBridge.exe (Kinect v2), started automatically on Windows
##   camN   – CameraBridge (webcam N, MediaPipe Pose), started automatically
## Several live sources are fused into one body (see _fuse).
##
## Other modes:
##   SIM    – keyboard/mouse simulator (F2 toggles), no camera needed
##   REPLAY – a .jsonl recording (`--replay=path`)
##   SCRIPT – driven by a VirtualChild from code (tests)
##
## Command line (after `--`):  --sim  --replay=path.jsonl  --port=7777  --no-bridge
##                             --camera-python=/path/to/python  (dev: run CameraBridge with this Python)

signal player_found
signal player_lost
signal sensor_status_changed(available: bool)
signal source_changed(source_name: String)

enum Source { LIVE, SIM, REPLAY, SCRIPT }

var source := Source.LIVE
var port := 7777
## The active player's body (always a valid object; check body.tracked).
var body := BodyState.new()
## All bodies of the primary source's last frame in world space: Array[{id, joints}]
var all_bodies: Array = []
var sensor_available := false
## Names of live sources that delivered data in the last 2 s, e.g. ["kinect", "cam0"].
var active_sources: PackedStringArray = []
## Virtual child used by SIM / SCRIPT modes.
var sim_child := VirtualChild.new(1.15, 7)
## Extra virtual sensors for SIM/SCRIPT (fusion tests): [{src, height, tilt, x, noise, z_scale, floor}]
var extra_sensors: Array = []
## Source weights for fusion (webcams default to 0.7).
var source_weight := {"kinect": 1.0}
var camera_python := ""
## SIM/SCRIPT: make the main virtual sensor behave like a webcam (no floor, depth scale error).
var sim_primary_floor := true
var sim_primary_z_scale := 1.0
## Dev/test: fixed screen position (0..1) for the simulated right hand instead of the mouse.
var sim_hand_uv = null

var _udp := PacketPeerUDP.new()
## Camera previews ("what the camera sees") from the bridges, on port + 1.
var _pv_udp := PacketPeerUDP.new()
## src -> {"kind": "J"/"K", "data": PackedByteArray, "w", "h", "time", "tex": ImageTexture, "dirty"}
var _previews := {}
var _pids: Array[int] = []
var _replay_lines: PackedStringArray = []
var _replay_idx := 0
var _replay_t0 := 0.0
var _replay_clock := 0.0
var _time := 0.0
var _lost_timer := 0.0
var _sim_accum := 0.0
var _last_fuse_time := 0.0
## Per source: {"packet", "time", "seen", "basis", "offset", "align", "aligned", "body_id"}
var _src := {}


func _ready() -> void:
	process_priority = -100  # update before any game logic
	process_mode = Node.PROCESS_MODE_ALWAYS
	var want_bridges := true
	for a in OS.get_cmdline_user_args():
		if a == "--sim":
			source = Source.SIM
		elif a.begins_with("--replay="):
			load_replay(a.substr(9))
		elif a.begins_with("--port="):
			port = int(a.substr(7))
		elif a == "--no-bridge":
			want_bridges = false
		elif a.begins_with("--camera-python="):
			camera_python = a.substr(16)
	if port > 0:
		_udp.bind(port, "127.0.0.1")
		_pv_udp.bind(port + 1, "127.0.0.1")
	if want_bridges and source == Source.LIVE and port > 0:
		start_bridges.call_deferred()


func _exit_tree() -> void:
	stop_bridges()


func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_CLOSE_REQUEST:
		stop_bridges()


# --- Bridge processes ------------------------------------------------------------------

func _app_dir() -> String:
	if OS.has_feature("editor"):
		return ProjectSettings.globalize_path("res://").path_join("../build/windows")
	return OS.get_executable_path().get_base_dir()


func kinect_bridge_path() -> String:
	var p := _app_dir().path_join("KinectBridge/KinectBridge.exe")
	return p if FileAccess.file_exists(p) else ""


## Returns [python_executable, script_path] or [] if CameraBridge is not available.
func camera_bridge_cmd() -> Array:
	var dir := _app_dir().path_join("CameraBridge")
	var script := dir.path_join("camera_bridge.py")
	if camera_python != "":
		var dev_script := ProjectSettings.globalize_path("res://").path_join("../bridge/CameraBridge/camera_bridge.py")
		return [camera_python, script if FileAccess.file_exists(script) else dev_script]
	for rel: String in ["python/pythonw.exe", "python/Scripts/pythonw.exe"]:
		var py := dir.path_join(rel)
		if FileAccess.file_exists(py) and FileAccess.file_exists(script):
			return [py, script]
	return []


func start_bridges() -> void:
	stop_bridges()
	var cfg := get_node_or_null("/root/Config")
	var use_kinect: bool = cfg.use_kinect if cfg else true
	var cams: Array = cfg.cameras if cfg else []
	if use_kinect and OS.get_name() == "Windows":
		var kp := kinect_bridge_path()
		if kp != "":
			_pids.append(OS.create_process(kp, ["--port", str(port), "--quiet",
				"--parent-pid", str(OS.get_process_id())], false))
		else:
			push_warning("KinectBridge.exe bulunamadı.")
	if not cams.is_empty():
		var cmd := camera_bridge_cmd()
		if cmd.is_empty():
			push_warning("CameraBridge bulunamadı.")
		else:
			var ids: PackedStringArray = []
			for c in cams:
				ids.append(str(c))
			var hfov: float = cfg.camera_hfov if cfg else 70.0
			_pids.append(OS.create_process(cmd[0], [cmd[1], "--cams", ",".join(ids),
				"--port", str(port), "--hfov", str(hfov), "--parent-pid", str(OS.get_process_id())], false))
	_src.clear()


func stop_bridges() -> void:
	for pid in _pids:
		if pid > 0:
			OS.kill(pid)
	_pids.clear()


## Lists webcams via CameraBridge (blocking, ~1-3 s; call from a thread). Returns [{index, name}].
func list_cameras() -> Array:
	var cmd := camera_bridge_cmd()
	if cmd.is_empty():
		return []
	var out: Array = []
	OS.execute(cmd[0], [cmd[1], "--list"], out, true)
	for chunk in out:
		for line in str(chunk).split("\n"):
			var parsed = JSON.parse_string(line.strip_edges())
			if typeof(parsed) == TYPE_ARRAY:
				return parsed
	return []


# --- Mode control ---------------------------------------------------------------------

func set_source(s: Source) -> void:
	if s == source:
		return
	source = s
	_lose_player()
	_src.clear()
	source_changed.emit(source_name())


func source_name() -> String:
	match source:
		Source.SIM:
			return "Simülatör"
		Source.REPLAY:
			return "Kayıt"
		Source.SCRIPT:
			return "Test"
	var names: PackedStringArray = []
	for s in active_sources:
		names.append("Kinect" if s == "kinect" else "Kamera " + str(int(s.substr(3)) + 1))
	return " + ".join(names) if not names.is_empty() else "Kamera yok"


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
	_src.clear()
	return true


func is_simulated() -> bool:
	return source != Source.LIVE


## Tests: drive the input with a VirtualChild instead of a sensor.
func use_script_child(child: VirtualChild, sensors: Array = []) -> void:
	sim_child = child
	extra_sensors = sensors
	source = Source.SCRIPT
	_lose_player()
	_src.clear()
	_sim_accum = 0.0


# --- Per-frame update -----------------------------------------------------------------

func _unhandled_key_input(event: InputEvent) -> void:
	var k := event as InputEventKey
	if k == null:
		return
	if k.pressed and not k.echo and k.keycode == KEY_F2:
		set_source(Source.LIVE if source == Source.SIM else Source.SIM)
		get_viewport().set_input_as_handled()


func _process(dt: float) -> void:
	step(dt)


## Advances input by dt. Called every frame by _process; tests call it directly.
func step(dt: float) -> void:
	_time += dt
	var got := false
	match source:
		Source.LIVE:
			got = _poll_udp()
			_poll_previews()
		Source.SIM:
			_drive_sim_from_keyboard()
			got = _sim_packets(dt)
		Source.SCRIPT:
			got = _sim_packets(dt)
		Source.REPLAY:
			got = _poll_replay(dt)
	_refresh_active()
	if got:
		_fuse()
	else:
		_lost_timer += dt
		if body.tracked and _lost_timer > 0.6:
			_lose_player()
	var avail: bool = source != Source.LIVE or not active_sources.is_empty()
	if avail != sensor_available:
		sensor_available = avail
		sensor_status_changed.emit(avail)


func _store(p: Dictionary) -> void:
	var name: String = p["src"]
	if not _src.has(name):
		_src[name] = {"packet": {}, "time": -100.0, "seen": -100.0, "basis": Basis.IDENTITY,
			"offset": 0.9, "align": Vector3.ZERO, "aligned": false, "body_id": ""}
	var s: Dictionary = _src[name]
	s["seen"] = _time
	if p.has("stats"):
		s["stats"] = p["stats"]
	if p["heartbeat"]:
		return
	s["packet"] = p
	s["time"] = _time
	var fl = p.get("floor")
	if fl != null:
		var up := Vector3(fl.x, fl.y, fl.z).normalized()
		var fwd := (Vector3(0, 0, 1) - up * up.z).normalized()
		var right := up.cross(fwd).normalized()
		s["basis"] = Basis(right, up, fwd).transposed()
		s["offset"] = fl.w


func _refresh_active() -> void:
	var names: PackedStringArray = []
	for k in _src.keys():
		if _time - float(_src[k]["seen"]) < 2.0:
			names.append(k)
	names.sort()
	if names != active_sources:
		active_sources = names
		source_changed.emit(source_name())


func _poll_udp() -> bool:
	var got := false
	while _udp.get_available_packet_count() > 0:
		var p := BodyFrame.parse_packet(_udp.get_packet().get_string_from_utf8())
		if p.is_empty():
			continue
		_store(p)
		if not p["heartbeat"]:
			got = true
	return got


# --- Camera previews ------------------------------------------------------------------

func _poll_previews() -> void:
	# Only the newest datagram per source matters; older ones are skipped without decoding.
	while _pv_udp.get_available_packet_count() > 0:
		var pk := _pv_udp.get_packet()
		if pk.size() < 8 or pk[0] != 72 or pk[1] != 79 or pk[2] != 80 or pk[3] != 86:  # "HOPV"
			continue
		var n := pk[4]
		if pk.size() < 6 + n + 1:
			continue
		var src := pk.slice(5, 5 + n).get_string_from_ascii()
		var kind := char(pk[5 + n])
		var e: Dictionary = _previews.get(src, {})
		if e.is_empty():
			_previews[src] = e
		e["time"] = _time
		e["kind"] = kind
		e["dirty"] = true
		if kind == "K":
			var o := 6 + n
			if pk.size() < o + 4:
				continue
			e["w"] = pk[o] | (pk[o + 1] << 8)
			e["h"] = pk[o + 2] | (pk[o + 3] << 8)
			e["data"] = pk.slice(o + 4)
		else:
			e["data"] = pk.slice(6 + n)


## Sources that sent a preview image in the last 1.5 s, Kinect first.
func preview_sources() -> PackedStringArray:
	var out: PackedStringArray = []
	for k in _previews.keys():
		if _time - float(_previews[k]["time"]) < 1.5:
			out.append(k)
	out.sort()
	if out.has("kinect"):
		out.remove_at(out.find("kinect"))
		out.insert(0, "kinect")
	return out


## Latest preview of a source as a texture (decoded on demand), or null.
## Kinect previews are coded greyscale images (see KinectBridge): draw them with camera_view.gdshader.
func preview_texture(src: String) -> Texture2D:
	var e: Dictionary = _previews.get(src, {})
	if e.is_empty():
		return null
	if e.get("dirty", false):
		e["dirty"] = false
		var img: Image = null
		if e["kind"] == "K":
			var w: int = e["w"]
			var h: int = e["h"]
			var data: PackedByteArray = e["data"]
			if w > 0 and h > 0 and data.size() == w * h:
				img = Image.create_from_data(w, h, false, Image.FORMAT_L8, data)
		else:
			img = Image.new()
			if img.load_jpg_from_buffer(e["data"]) != OK:
				img = null
		if img != null:
			var tex: ImageTexture = e.get("tex")
			if tex != null and tex.get_size() == Vector2(img.get_size()) and tex.get_format() == img.get_format():
				tex.update(img)
			else:
				e["tex"] = ImageTexture.create_from_image(img)
	return e.get("tex")


## Speed of a webcam source, reported by CameraBridge once a second:
## {"cf": camera frames/s, "pf": processed frames/s, "pm": ms per frame, "lm": ms from capture to send,
##  "m": model (0 lite, 1 full)}. Empty for the Kinect or when unknown.
func source_stats(src: String) -> Dictionary:
	if not _src.has(src) or _time - float(_src[src]["seen"]) > 2.0:
		return {}
	return _src[src].get("stats", {})


## One-line, human readable speed report for a source ("" if unknown).
func speed_text(src: String) -> String:
	var st := source_stats(src)
	if st.is_empty():
		return ""
	var t := "%d kare/sn · %d ms gecikme" % [int(st.get("pf", 0)), int(st.get("lm", st.get("pm", 0)))]
	if float(st.get("cf", 30)) < 20.0:
		t += " · kamera yavaş: ortam ışığını artır"
	return t


func preview_kind(src: String) -> String:
	return str(_previews.get(src, {}).get("kind", ""))


func _sim_packets(dt: float) -> bool:
	# Kinect delivers 30 frames per second; mimic that cadence.
	_sim_accum += dt
	sim_child.advance(dt)
	if _sim_accum < 1.0 / 30.0:
		return false
	_sim_accum = 0.0
	var rig := sim_child.rig
	var main_frame := sim_child.frame()
	if sim_primary_z_scale != 1.0:
		for i in KJ.COUNT:
			main_frame.joints[i].z *= sim_primary_z_scale
	_store({"src": "kinect", "t": int(_time * 1000), "sensor": true, "heartbeat": false,
		"floor": rig.floor_plane() if sim_primary_floor else null, "bodies": [main_frame]})
	if not extra_sensors.is_empty():
		var keep := [rig.sensor_height, rig.sensor_tilt_deg, rig.sensor_x, sim_child.noise]
		for es: Dictionary in extra_sensors:
			rig.sensor_height = es.get("height", keep[0])
			rig.sensor_tilt_deg = es.get("tilt", keep[1])
			rig.sensor_x = es.get("x", keep[2])
			sim_child.noise = es.get("noise", keep[3])
			var fr := sim_child.frame()
			fr.id = str(es["src"]) + "-1"
			# Webcams estimate depth from body size: model that as a per-source scale error.
			var zs: float = es.get("z_scale", 1.0)
			for i in KJ.COUNT:
				fr.joints[i].z *= zs
			var with_floor: bool = es.get("floor", true)
			_store({"src": es["src"], "t": int(_time * 1000), "sensor": true, "heartbeat": false,
				"floor": rig.floor_plane() if with_floor else null, "bodies": [fr]})
		rig.sensor_height = keep[0]
		rig.sensor_tilt_deg = keep[1]
		rig.sensor_x = keep[2]
		sim_child.noise = keep[3]
	return true


func _poll_replay(dt: float) -> bool:
	if _replay_lines.is_empty():
		return false
	_replay_clock += dt
	var got := false
	while _replay_idx < _replay_lines.size():
		var p := BodyFrame.parse_packet(_replay_lines[_replay_idx])
		if p.is_empty() or p["heartbeat"]:
			_replay_idx += 1
			continue
		if _replay_t0 < 0.0:
			_replay_t0 = p["t"] / 1000.0
		if p["t"] / 1000.0 - _replay_t0 > _replay_clock:
			break
		_store(p)
		got = true
		_replay_idx += 1
	if _replay_idx >= _replay_lines.size():
		_replay_idx = 0
		_replay_clock = 0.0
		_replay_t0 = -1.0
	return got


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
	c.mouse_hand = null
	if sim_hand_uv != null:
		c.mouse_hand = HandCursor.screen_to_right_hand_offset(sim_hand_uv, h)
	elif vp != null and not Input.is_key_pressed(KEY_G):
		var m := vp.get_mouse_position() / vp.get_visible_rect().size
		if m.x >= 0.0 and m.x <= 1.0 and m.y >= 0.0 and m.y <= 1.0:
			c.mouse_hand = HandCursor.screen_to_right_hand_offset(m, h)


# --- Fusion ---------------------------------------------------------------------------

func _to_world(s: Dictionary, cam: PackedVector3Array) -> PackedVector3Array:
	var out := PackedVector3Array()
	out.resize(cam.size())
	var basis: Basis = s["basis"]
	var off: float = s["offset"]
	for i in cam.size():
		var w := basis * cam[i]
		w.y += off
		out[i] = w
	return out


## Picks the player's body in one source: the same id as before, else the one nearest the centre.
func _pick(s: Dictionary) -> BodyFrame:
	var best: BodyFrame = null
	var best_score := INF
	for b: BodyFrame in s["packet"].get("bodies", []):
		var hip := b.joints[KJ.SPINE_BASE]
		var score := absf(hip.x) * 2.0 + absf(hip.z - 2.4)
		if b.id == s["body_id"]:
			score = -1.0
		if score < best_score:
			best_score = score
			best = b
	if best != null:
		s["body_id"] = best.id
	return best


func _fuse() -> void:
	var dt := clampf(_time - _last_fuse_time, 1.0 / 120.0, 0.25)
	_last_fuse_time = _time
	# Sources with recent data, the Kinect first (it measures depth, so it is the reference).
	var names: Array = []
	for k in _src.keys():
		if _time - float(_src[k]["time"]) < 0.25:
			names.append(k)
	names.sort()
	if names.has("kinect"):
		names.erase("kinect")
		names.push_front("kinect")
	var picks := []  # [name, BodyFrame, world joints]
	for n in names:
		var b := _pick(_src[n])
		if b != null:
			picks.append([n, b, _to_world(_src[n], b.joints)])
	if picks.is_empty():
		if body.tracked:
			_lost_timer += dt
			if _lost_timer > 0.6:
				_lose_player()
		return
	_lost_timer = 0.0
	var primary: String = picks[0][0]
	var pb: BodyFrame = picks[0][1]
	var pw: PackedVector3Array = picks[0][2]
	all_bodies.clear()
	for b: BodyFrame in _src[primary]["packet"].get("bodies", []):
		all_bodies.append({"id": b.id, "joints": _to_world(_src[primary], b.joints)})

	var fused := pw
	var states := pb.states.duplicate()
	if picks.size() > 1:
		fused = PackedVector3Array()
		fused.resize(KJ.COUNT)
		var wsum := PackedFloat32Array()
		wsum.resize(KJ.COUNT)
		for pk in picks:
			var name: String = pk[0]
			var bf: BodyFrame = pk[1]
			var wj: PackedVector3Array = pk[2]
			var s: Dictionary = _src[name]
			# Align secondary sources to the primary with a smoothed translation.
			if name != primary:
				var d: Vector3 = (pw[KJ.SPINE_BASE] + pw[KJ.SPINE_SHOULDER]) * 0.5 \
					- (wj[KJ.SPINE_BASE] + wj[KJ.SPINE_SHOULDER]) * 0.5
				if not s["aligned"]:
					s["align"] = d
					s["aligned"] = true
				else:
					s["align"] = (s["align"] as Vector3).lerp(d, clampf(dt * 0.5, 0.0, 1.0))
			else:
				s["align"] = Vector3.ZERO
			var align: Vector3 = s["align"]
			var sw: float = source_weight.get(name, 0.7)
			# The Kinect measures depth and is fast: where it tracks a joint well, webcams (which
			# estimate depth and may lag a few frames) would only add noise and delay. They fill in
			# the joints the Kinect cannot see (occluded / inferred).
			var kinect_ref := primary == "kinect" and name != primary
			for i in KJ.COUNT:
				var st := bf.states[i]
				var w := sw * (1.0 if st == KJ.TRACKED else (0.25 if st == KJ.INFERRED else 0.0))
				if kinect_ref and pb.states[i] == KJ.TRACKED:
					w = 0.0
				if w > 0.0:
					fused[i] += (wj[i] + align) * w
					wsum[i] += w
				if name != primary:
					states[i] = maxi(states[i], st)
		for i in KJ.COUNT:
			if wsum[i] > 0.0:
				fused[i] /= wsum[i]
			else:
				fused[i] = pw[i]
	var fused_id := primary + ":" + pb.id
	if not body.tracked or fused_id != body.id:
		var was := body.tracked
		body.reset(fused_id)
		if not was:
			player_found.emit()
	body.update(fused, states, pb.hand_left, pb.hand_right, _time, dt)


func _lose_player() -> void:
	if body.tracked:
		body.tracked = false
		player_lost.emit()
