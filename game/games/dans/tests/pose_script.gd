class_name DancePoseScript
extends RefCounted
## Test helper: drives a VirtualChild into each dance move (and holds it).


## Arms back to hanging (call between two arm poses).
static func relax(c: VirtualChild, mv := 0.3) -> void:
	var h := c.rig.height
	c.reach(-1, Vector3(-0.03 * h, -0.33 * h, 0.0), mv, 0.0)
	c.reach(1, Vector3(0.03 * h, -0.33 * h, 0.0), mv, 0.0)


## mv = seconds one arm takes to reach its target.
static func queue_pose(c: VirtualChild, move: String, hold := 1.6, mv := 0.45) -> void:
	var h := c.rig.height
	match move:
		"v_up":
			c.reach(-1, Vector3(-0.10 * h, 0.29 * h, -0.02), mv, 0.0)
			c.reach(1, Vector3(0.10 * h, 0.29 * h, -0.02), mv, hold)
		"t_pose":
			c.reach(-1, Vector3(-0.30 * h, 0.0, 0.0), mv, 0.0)
			c.reach(1, Vector3(0.30 * h, 0.0, 0.0), mv, hold)
		"right_up":
			c.reach(1, Vector3(0.03 * h, 0.29 * h, -0.02), mv, hold)
		"left_up":
			c.reach(-1, Vector3(-0.03 * h, 0.29 * h, -0.02), mv, hold)
		"hips":
			c.reach(-1, Vector3(0.05 * h, -0.25 * h, 0.0), mv, 0.0)
			c.reach(1, Vector3(-0.05 * h, -0.25 * h, 0.0), mv, hold)
		"clap":
			c.reach(-1, Vector3(0.105 * h, -0.12 * h, -0.10 * h), mv, 0.0)
			c.reach(1, Vector3(-0.105 * h, -0.12 * h, -0.10 * h), mv, hold)
		"point":
			c.reach(-1, Vector3(0.05 * h, -0.25 * h, 0.0), mv, 0.0)
			c.reach(1, Vector3(0.12 * h, 0.27 * h, -0.02), mv, hold)
		"wave":
			c.wave(hold + 0.5, 1.0)
		"crouch":
			c.crouch(0.8, hold)
		"jump":
			c.jump(0.14, 0.5)
			c.idle(hold - 0.4)
		"step_l":
			c.step_to(-0.30, 0.35)
			c.idle(hold)
		"step_r":
			c.step_to(0.30, 0.35)
			c.idle(hold)
		_:
			c.idle(hold)
