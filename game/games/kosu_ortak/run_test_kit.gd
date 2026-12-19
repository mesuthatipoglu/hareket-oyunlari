class_name RunTestKit
extends RefCounted
## Shared helpers for the headless runner-game tests: loads the game scene, drives it with a
## VirtualChild through Kinect.use_script_child and steps game + input by hand (deterministic).

const DT := 1.0 / 60.0

var host: Node
var game: RunnerBase
var child: VirtualChild
var passes := 0
var fails := 0


func _init(p_host: Node) -> void:
	host = p_host



func check(cond: bool, msg: String) -> void:
	if cond:
		passes += 1
		print("  ok   ", msg)
	else:
		fails += 1
		print("  FAIL ", msg)


## Fresh game at `level`; `no_spawn` disables the random generator so tests control the track.
func start(scene: String, level: int, no_spawn := true, seed := 11, height := 1.1) -> void:
	finish()
	child = VirtualChild.new(height, 5)
	Kinect.set_process(false)
	Kinect.use_script_child(child)
	var packed: PackedScene = load(scene)
	game = packed.instantiate() as RunnerBase
	game.level = level
	game.fixed_seed = seed
	game.debug_no_spawn = no_spawn
	game.set_process(false)
	host.add_child(game)
	game.set_process(false)
	child.idle(2.0)
	# let the child's baseline settle and the 3-2-1 countdown run out
	var n := 0
	while (not game.running or n < 150) and n < 900:
		step()
		n += 1


func finish() -> void:
	if game != null and is_instance_valid(game):
		game.queue_free()
		game = null


func step(frames := 1) -> void:
	for i in frames:
		Kinect.step(DT)
		game._process(DT)


func seconds(sec: float) -> void:
	step(int(round(sec / DT)))


## Steps until `cond` is true or `max_sec` elapsed; returns true if cond became true.
func until(cond: Callable, max_sec: float) -> bool:
	var n := int(max_sec / DT)
	for i in n:
		if cond.call():
			return true
		step()
	return cond.call()


func wait_idle(max_sec := 5.0) -> void:
	until(func() -> bool: return not child.busy(), max_sec)


## Metres the child must step sideways to be read as lane -1/0/1.
func lane_x(l: int) -> float:
	return 0.38 * l


func go_lane(l: int) -> void:
	child.step_to(lane_x(l), 0.3)
	wait_idle()
	seconds(0.25)


## Time until the front of entity `e` reaches the player (s).
func eta(e: RunEntity) -> float:
	return (-(e.position.z) - e.hl) / maxf(game.speed + e.vel, 1.0)


func nearest(kind: String) -> RunEntity:
	var best: RunEntity = null
	for e in game.live:
		if e.kind == kind and e.position.z - e.hl < 2.0 and (best == null or e.position.z > best.position.z):
			best = e
	return best


## A simple "bot child" for whole-level tests. Looks at the track and queues VirtualChild moves.
func bot_tick() -> void:
	if child.busy():
		return
	var cur := game.lane
	var best := cur
	var best_cost := 1e9
	for l in [cur, cur - 1, cur + 1]:
		if l < -1 or l > 1:
			continue
		var cost := absf(l - cur) * 3.0
		for e in game.live:
			if e.lane != l:
				continue
			var front := -(e.position.z) - e.hl
			var back := -(e.position.z) + e.hl
			if back < 0.0 or front > 38.0:
				continue
			if e.kind == "block" or e.kind == "train":
				cost += 100.0 - front
			elif e.kind == "low" or e.kind == "high":
				cost += 4.0
			elif e.kind == "coin":
				cost -= 0.35
		if cost < best_cost - 0.01:
			best_cost = cost
			best = l
	if best != cur:
		# only change lane if the lane we are in is actually in trouble
		child.step_to(lane_x(best), 0.28)
		return
	for e in game.live:
		if e.lane != cur:
			continue
		var t := eta(e)
		if e.kind == "low" and t > 0.0 and t < 0.30 and game.grounded:
			child.jump(0.14, 0.5)
			return
		if e.kind == "high" and t > 0.0 and t < 0.42:
			child.crouch(0.8, 0.5, 0.18)
			return
