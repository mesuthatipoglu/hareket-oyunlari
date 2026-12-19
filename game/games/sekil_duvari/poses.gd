class_name SekilPoses
extends RefCounted
## The pose set of "Şekil Duvarı": definitions, matching (limb directions with angular tolerances)
## and the geometry used for the wall holes / pose cards.
##
## Match spec per pose:
##   arm_l / arm_r : {"a": wrist angle (deg, torso-relative, right-arm convention), "eo_min"/"eo_max": elbow
##                    sideways offset in body heights} or {} = don't care
##   legs  : "together" | "apart" | "one" (one foot lifted, either) | "any"
##   lean  : 0 upright | -1 left | 1 right | 2 either side
##   crouch: true = must crouch, false = must stand
## "rig" holds the parameters of the demo skeleton (SekilPoseRig).

const IDS: Array[String] = [
	"t", "y", "down", "arm_l", "arm_r", "big", "crouch", "lean_l", "lean_r",
	"star", "hips", "airplane", "one_leg",
]

const REST := {"ul": -85.0, "fl": -85.0, "ur": -85.0, "fr": -85.0, "lean": 0.0, "spread": 0.07,
	"lift_l": 0.0, "lift_r": 0.0, "crouch": 0.0}

static var _defs: Dictionary = {}


static func _arms(up: float, fo: float, up_r := NAN, fo_r := NAN) -> Dictionary:
	return {"ul": up, "fl": fo, "ur": up if is_nan(up_r) else up_r, "fr": fo if is_nan(fo_r) else fo_r}


static func defs() -> Dictionary:
	if not _defs.is_empty():
		return _defs
	var a := func(ang: float, extra := {}) -> Dictionary:
		var d := {"a": ang}
		d.merge(extra)
		return d
	var none := {}
	_defs = {
		"t": {"name": "T harfi!", "hint": "Kollar yanlara",
			"arm_l": a.call(0.0), "arm_r": a.call(0.0), "legs": "together", "lean": 0, "crouch": false,
			"rig": _arms(0, 0), "level": 1},
		"y": {"name": "Kollar yukarı!", "hint": "Kollar yukarıda, açık",
			"arm_l": a.call(70.0, {"apart": 0.38}), "arm_r": a.call(70.0, {"apart": 0.38}),
			"legs": "together", "lean": 0, "crouch": false, "rig": _arms(70, 70), "level": 1},
		"down": {"name": "Asker gibi!", "hint": "Kollar aşağıda",
			"arm_l": a.call(-85.0, {"eo_max": 0.08}), "arm_r": a.call(-85.0, {"eo_max": 0.08}),
			"legs": "together", "lean": 0, "crouch": false, "rig": _arms(-85, -85), "level": 1},
		"arm_l": {"name": "Sol kol yukarı!", "hint": "Sol elin yukarıda",
			"arm_l": a.call(85.0), "arm_r": a.call(-85.0, {"eo_max": 0.08}),
			"legs": "together", "lean": 0, "crouch": false, "rig": _arms(85, 85, -85, -85), "level": 2},
		"arm_r": {"name": "Sağ kol yukarı!", "hint": "Sağ elin yukarıda",
			"arm_l": a.call(-85.0, {"eo_max": 0.08}), "arm_r": a.call(85.0),
			"legs": "together", "lean": 0, "crouch": false, "rig": _arms(-85, -85, 85, 85), "level": 2},
		"big": {"name": "Kocaman ol!", "hint": "Kollar geniş ve yukarıda",
			"arm_l": a.call(35.0, {"apart": 0.38}), "arm_r": a.call(35.0, {"apart": 0.38}),
			"legs": "together", "lean": 0, "crouch": false, "rig": _arms(35, 35), "level": 3},
		"crouch": {"name": "Küçük top ol!", "hint": "Çömel",
			"arm_l": none, "arm_r": none, "legs": "any", "lean": 0, "crouch": true,
			"rig": {"ul": -70.0, "fl": -110.0, "ur": -70.0, "fr": -110.0, "crouch": 0.75}, "level": 3},
		"lean_l": {"name": "Sola eğil!", "hint": "Sola doğru yaslan",
			"arm_l": a.call(-85.0), "arm_r": a.call(-85.0), "legs": "together", "lean": -1, "crouch": false,
			"rig": {"ul": -85.0, "fl": -85.0, "ur": -85.0, "fr": -85.0, "lean": -24.0}, "level": 4},
		"lean_r": {"name": "Sağa eğil!", "hint": "Sağa doğru yaslan",
			"arm_l": a.call(-85.0), "arm_r": a.call(-85.0), "legs": "together", "lean": 1, "crouch": false,
			"rig": {"ul": -85.0, "fl": -85.0, "ur": -85.0, "fr": -85.0, "lean": 24.0}, "level": 4},
		"star": {"name": "Yıldız ol!", "hint": "Kollar ve bacaklar açık",
			"arm_l": a.call(10.0, {"apart": 0.38}), "arm_r": a.call(10.0, {"apart": 0.38}),
			"legs": "apart", "lean": 0, "crouch": false,
			"rig": {"ul": 10.0, "fl": 10.0, "ur": 10.0, "fr": 10.0, "spread": 0.22}, "level": 5},
		"hips": {"name": "Eller belde!", "hint": "Ellerini belene koy",
			"arm_l": a.call(-84.0, {"eo_min": 0.08}), "arm_r": a.call(-84.0, {"eo_min": 0.08}),
			"legs": "together", "lean": 0, "crouch": false,
			"rig": {"ul": -30.0, "fl": -150.0, "ur": -30.0, "fr": -150.0}, "level": 5},
		"airplane": {"name": "Uçak ol!", "hint": "Kollar açık, yana yat",
			"arm_l": a.call(0.0), "arm_r": a.call(0.0), "legs": "together", "lean": 2, "crouch": false,
			"rig": {"ul": 0.0, "fl": 0.0, "ur": 0.0, "fr": 0.0, "lean": 24.0}, "level": 6},
		"one_leg": {"name": "Tek ayak!", "hint": "Bir ayağını kaldır",
			"arm_l": a.call(0.0), "arm_r": a.call(0.0), "legs": "one", "lean": 0, "crouch": false,
			"rig": {"ul": 0.0, "fl": 0.0, "ur": 0.0, "fr": 0.0, "lift_r": 0.22}, "level": 6},
	}
	return _defs


static func params(id: String) -> Dictionary:
	var d: Dictionary = REST.duplicate()
	d.merge(defs()[id]["rig"], true)
	return d


static func lerp_params(a: Dictionary, b: Dictionary, k: float) -> Dictionary:
	var out := {}
	for key: String in REST.keys():
		out[key] = lerpf(float(a.get(key, REST[key])), float(b.get(key, REST[key])), k)
	return out


## ---------------------------------------------------------------------------------------------
## Matching
## ---------------------------------------------------------------------------------------------

## Wrist angle (deg) of an arm relative to the torso, right-arm convention.
static func arm_angle(body: BodyState, side: int, lean_rad: float) -> float:
	var s := body.joint(KJ.SHOULDER_R if side > 0 else KJ.SHOULDER_L)
	var w := body.joint(KJ.WRIST_R if side > 0 else KJ.WRIST_L)
	var dx := w.x - s.x
	var dy := w.y - s.y
	# Bring the torso upright (positive lean = clockwise), then mirror the left arm.
	var xr := (dx * cos(lean_rad) - dy * sin(lean_rad)) * side
	var yr := dx * sin(lean_rad) + dy * cos(lean_rad)
	return rad_to_deg(atan2(yr, xr))


static func lean_deg(body: BodyState) -> float:
	var b := body.joint(KJ.SPINE_BASE)
	var s := body.joint(KJ.SPINE_SHOULDER)
	return rad_to_deg(atan2(s.x - b.x, maxf(s.y - b.y, 0.05)))


## Evaluate one pose. tol: 0 = widest (age 4, level 1) .. 1 = narrowest (age 8, level 10).
## Returns {"ok": bool, "arm_l": -1/0/1, "arm_r", "legs", "torso"} per limb: -1 = not part of the pose.
static func evaluate(body: BodyState, id: String, tol := 0.0) -> Dictionary:
	var d: Dictionary = defs()[id]
	var h := maxf(body.height, 0.8)
	var res := {"arm_l": -1, "arm_r": -1, "legs": -1, "torso": -1}
	var lean := lean_deg(body)
	# Torso: lean + crouch.
	var lean_up := lerpf(13.0, 9.0, tol)
	var lean_min := lerpf(13.0, 17.0, tol)
	var mode: int = d["lean"]
	var lean_ok := true
	match mode:
		0: lean_ok = absf(lean) < lean_up
		-1: lean_ok = -lean > lean_min
		1: lean_ok = lean > lean_min
		2: lean_ok = absf(lean) > lean_min
	var drop := body.head_drop() / h
	var crouch_ok := drop > lerpf(0.14, 0.19, tol) if d["crouch"] else drop < lerpf(0.12, 0.11, tol)
	var torso_ok := lean_ok and crouch_ok
	# Only poses that are about the torso (lean / crouch) light it up; otherwise it is just "not wrong".
	var torso_part := mode != 0 or bool(d["crouch"])
	res["torso"] = (1 if torso_ok else 0) if torso_part else (-1 if torso_ok else 0)
	# Arms
	var atol := lerpf(30.0, 20.0, tol)
	var lr := deg_to_rad(lean)
	for side: int in [-1, 1]:
		var key := "arm_l" if side < 0 else "arm_r"
		var spec: Dictionary = d[key]
		if spec.is_empty():
			continue
		var ang := arm_angle(body, side, lr)
		var ok := absf(wrapf(ang - float(spec["a"]), -180.0, 180.0)) <= atol
		var s := body.joint(KJ.SHOULDER_R if side > 0 else KJ.SHOULDER_L)
		var e := body.joint(KJ.ELBOW_R if side > 0 else KJ.ELBOW_L)
		var eo := (e.x - s.x) * side / h
		if spec.has("eo_min") and eo < float(spec["eo_min"]):
			ok = false
		if spec.has("eo_max") and eo > float(spec["eo_max"]):
			ok = false
		res[key] = 1 if ok else 0
	# Hands clearly apart (never the "both hands together" exit gesture).
	var apart: float = d["arm_l"].get("apart", 0.0)
	if apart > 0.0:
		var sep := absf(body.joint(KJ.WRIST_R).x - body.joint(KJ.WRIST_L).x) / h
		if sep < apart:
			res["arm_l"] = 0
			res["arm_r"] = 0
	# Legs
	var legs: String = d["legs"]
	if legs != "any":
		var sep := absf(body.joint(KJ.ANKLE_R).x - body.joint(KJ.ANKLE_L).x) / h
		var dy := absf(body.joint(KJ.ANKLE_R).y - body.joint(KJ.ANKLE_L).y) / h
		var ok := true
		match legs:
			"together": ok = sep < lerpf(0.30, 0.26, tol) and dy < lerpf(0.09, 0.08, tol)
			"apart": ok = sep > lerpf(0.29, 0.34, tol)
			"one": ok = dy > lerpf(0.10, 0.13, tol)
		res["legs"] = 1 if ok else 0
	var all_ok := true
	for k in ["arm_l", "arm_r", "legs", "torso"]:
		if int(res[k]) == 0:
			all_ok = false
	res["ok"] = all_ok
	return res


## Accumulates how long a pose has been held (forgiving: loses progress slowly).
class Matcher extends RefCounted:
	var hold := 0.0
	var need := 0.4
	var last: Dictionary = {}

	func reset() -> void:
		hold = 0.0
		last = {}

	## Returns true once the pose has been held long enough.
	func update(body: BodyState, id: String, tol: float, dt: float, extra_ok := true) -> bool:
		last = SekilPoses.evaluate(body, id, tol)
		if bool(last["ok"]) and extra_ok:
			hold += dt
		else:
			hold = maxf(0.0, hold - dt * 1.5)
		return hold >= need


## ---------------------------------------------------------------------------------------------
## Geometry (hole silhouette + card)
## ---------------------------------------------------------------------------------------------

static var _seg_cache := {}


## Silhouette segments [ax, ay, bx, by, r] for the demo skeleton, in a figure of height `fh`,
## x relative to the pelvis, y above the floor.
static func segments(id: String, fh := 1.7, pad := 0.0) -> Array:
	var key := "%s_%.2f_%.2f" % [id, fh, pad]
	if _seg_cache.has(key):
		return _seg_cache[key]
	var rig := SekilPoseRig.new()
	rig.height = fh
	rig.root = Vector3.ZERO
	rig.p = params(id)
	var j := rig.world_joints()
	var f := fh / 1.7
	var out: Array = []
	var seg := func(a: int, b: int, r: float) -> void:
		out.append([j[a].x, j[a].y, j[b].x, j[b].y, (r + pad) * f])
	var head_c := j[KJ.HEAD] + Vector3(0, 0.02 * fh, 0)
	out.append([head_c.x, head_c.y, head_c.x, head_c.y, (0.21 + pad) * f])
	seg.call(KJ.NECK, KJ.SPINE_MID, 0.17)
	seg.call(KJ.SPINE_MID, KJ.SPINE_BASE, 0.22)
	seg.call(KJ.SHOULDER_L, KJ.SHOULDER_R, 0.15)
	seg.call(KJ.HIP_L, KJ.HIP_R, 0.17)
	for side in ["L", "R"]:
		var sh: int = KJ.SHOULDER_L if side == "L" else KJ.SHOULDER_R
		var el: int = KJ.ELBOW_L if side == "L" else KJ.ELBOW_R
		var wr: int = KJ.WRIST_L if side == "L" else KJ.WRIST_R
		var hd: int = KJ.HAND_L if side == "L" else KJ.HAND_R
		var hp: int = KJ.HIP_L if side == "L" else KJ.HIP_R
		var kn: int = KJ.KNEE_L if side == "L" else KJ.KNEE_R
		var an: int = KJ.ANKLE_L if side == "L" else KJ.ANKLE_R
		seg.call(sh, el, 0.12)
		seg.call(el, wr, 0.12)
		seg.call(wr, hd, 0.15)
		seg.call(hp, kn, 0.14)
		seg.call(kn, an, 0.13)
	_seg_cache[key] = out
	return out
