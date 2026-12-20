class_name BodyFrame
extends RefCounted
## One body as delivered by a source, in Kinect camera space (metres).

var id: String = ""
var joints := PackedVector3Array()
var states := PackedInt32Array()
var hand_left: int = KJ.HAND_UNKNOWN
var hand_right: int = KJ.HAND_UNKNOWN


func _init() -> void:
	joints.resize(KJ.COUNT)
	states.resize(KJ.COUNT)


func duplicate_frame() -> BodyFrame:
	var b := BodyFrame.new()
	b.id = id
	b.joints = joints.duplicate()
	b.states = states.duplicate()
	b.hand_left = hand_left
	b.hand_right = hand_right
	return b


## Parse one packet produced by KinectBridge (see bridge/KinectBridge/Program.cs).
## Returns {"src": String, "t": int, "sensor": bool, "floor": Vector4 or null, "bodies": Array[BodyFrame], "heartbeat": bool}
## or an empty Dictionary when the packet is invalid.
static func parse_packet(text: String) -> Dictionary:
	var data = JSON.parse_string(text)
	if typeof(data) != TYPE_DICTIONARY:
		return {}
	var out := {
		"src": str(data.get("src", "kinect")),
		"t": int(data.get("t", 0)),
		"sensor": int(data.get("s", 0)) == 1,
		"heartbeat": data.has("hb"),
		"floor": null,
		"bodies": [],
	}
	var st = data.get("st")
	if typeof(st) == TYPE_DICTIONARY:
		out["stats"] = st
	var fl = data.get("fl")
	if typeof(fl) == TYPE_ARRAY and fl.size() == 4:
		var v := Vector4(fl[0], fl[1], fl[2], fl[3])
		if absf(v.y) > 0.1:
			out["floor"] = v
	var bodies: Array = []
	for b in data.get("b", []):
		if typeof(b) != TYPE_DICTIONARY:
			continue
		var j = b.get("j", [])
		if typeof(j) != TYPE_ARRAY or j.size() < KJ.COUNT * 4:
			continue
		var f := BodyFrame.new()
		f.id = str(b.get("id", ""))
		f.hand_left = int(b.get("hl", 0))
		f.hand_right = int(b.get("hr", 0))
		for i in KJ.COUNT:
			f.joints[i] = Vector3(j[i * 4], j[i * 4 + 1], j[i * 4 + 2])
			f.states[i] = int(j[i * 4 + 3])
		bodies.append(f)
	out["bodies"] = bodies
	return out


## Serialize in the bridge packet format (used by the simulator recorder and tests).
static func to_packet(t_ms: int, bodies: Array, floor_plane: Vector4) -> String:
	var parts: PackedStringArray = []
	for b: BodyFrame in bodies:
		var js: PackedStringArray = []
		for i in KJ.COUNT:
			var p := b.joints[i]
			js.append("%.4f,%.4f,%.4f,%d" % [p.x, p.y, p.z, b.states[i]])
		parts.append('{"id":"%s","hl":%d,"hr":%d,"j":[%s]}' % [b.id, b.hand_left, b.hand_right, ",".join(js)])
	return '{"v":1,"t":%d,"s":1,"fl":[%.4f,%.4f,%.4f,%.4f],"b":[%s]}' % [
		t_ms, floor_plane.x, floor_plane.y, floor_plane.z, floor_plane.w, ",".join(parts)]
