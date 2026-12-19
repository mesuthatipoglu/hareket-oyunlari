extends Node
## Headless test for Karlı Dağ Kaçışı:
##   godot --headless --path game res://games/kar_kosusu/tests/test_kar_kosusu.tscn
const SCENE := "res://games/kar_kosusu/kar_kosusu.tscn"
var kit: RunTestKit


func _ready() -> void:
	kit = RunTestKit.new(self)
	var t0 := Time.get_ticks_msec()
	_t_lane()
	_t_jump()
	_t_crouch()
	_t_coins()
	_t_hearts()
	_t_ramp()
	_t_levels()
	kit.finish()
	print("\n%d passed, %d failed (%.1f s)" % [kit.passes, kit.fails, (Time.get_ticks_msec() - t0) / 1000.0])
	get_tree().quit(1 if kit.fails > 0 else 0)


func _t_lane() -> void:
	print("== lane change")
	kit.start(SCENE, 1)
	kit.check(kit.game.px == 0.0, "starts in middle lane")
	kit.child.step_to(0.38, 0.3)
	kit.seconds(1.0)
	kit.check(kit.game.lane == 1, "lane_changed -> right (lane=%d)" % kit.game.lane)
	kit.check(absf(kit.game.px - RunnerBase.LANE_W) < 0.05, "character moved to right lane x=%.2f" % kit.game.px)
	kit.child.step_to(-0.38, 0.3)
	kit.seconds(1.2)
	kit.check(kit.game.lane == -1 and absf(kit.game.px + RunnerBase.LANE_W) < 0.05, "back to left lane x=%.2f" % kit.game.px)
	# smoothness: the move itself takes ~0.18 s once the lane signal fired
	kit.child.step_to(0.0, 0.3)
	kit.until(func() -> bool: return kit.game.lane == 0, 2.0)
	var t := 0
	while absf(kit.game.px) > 0.02 and t < 60:
		kit.step()
		t += 1
	kit.check(t <= 14, "lane tween finishes in ~0.18 s (%d frames)" % t)


func _t_jump() -> void:
	print("== jump over a low barrier (level 3, hearts matter)")
	kit.start(SCENE, 3)
	var b := kit.game.debug_spawn("low", 0, 24.0)
	kit.until(func() -> bool: return kit.eta(b) < 0.30, 6.0)
	kit.child.jump(0.14, 0.5)
	kit.until(func() -> bool: return b.position.z > 4.0, 3.0)
	kit.check(kit.game.hits == 0 and kit.game.hearts == 3, "jumped over barrier unharmed (hits=%d)" % kit.game.hits)
	kit.start(SCENE, 3)
	var b2 := kit.game.debug_spawn("low", 0, 24.0)
	kit.until(func() -> bool: return b2.position.z > 4.0, 6.0)
	kit.check(kit.game.hearts == 2, "without jumping the barrier costs a heart (hearts=%d)" % kit.game.hearts)


func _t_crouch() -> void:
	print("== crouch under a bar")
	kit.start(SCENE, 3)
	var b := kit.game.debug_spawn("high", 0, 24.0)
	kit.until(func() -> bool: return kit.eta(b) < 0.5, 6.0)
	kit.child.crouch(0.8, 0.9, 0.2)
	kit.until(func() -> bool: return b.position.z > 4.0, 3.0)
	kit.check(kit.game.hits == 0, "slid under the bar unharmed (hits=%d)" % kit.game.hits)
	kit.start(SCENE, 3)
	var b2 := kit.game.debug_spawn("high", 0, 24.0)
	kit.until(func() -> bool: return b2.position.z > 4.0, 6.0)
	kit.check(kit.game.hearts == 2, "standing up into the bar costs a heart (hearts=%d)" % kit.game.hearts)


func _t_coins() -> void:
	print("== coins")
	kit.start(SCENE, 1)
	for i in 6:
		kit.game.debug_spawn("coin", 0, 14.0 + i * 2.0)
	var s0 := kit.game.score
	kit.seconds(5.0)
	kit.check(kit.game.score >= s0 + 50, "collecting coins raises the score (%d -> %d)" % [s0, kit.game.score])
	kit.check(kit.game.coins_got >= 5, "coins_got=%d" % kit.game.coins_got)


func _t_hearts() -> void:
	print("== hearts / stumble")
	kit.start(SCENE, 1)
	var b := kit.game.debug_spawn("block", 0, 20.0)
	kit.until(func() -> bool: return b.position.z > 4.0, 6.0)
	kit.check(kit.game.hits == 1 and kit.game.hearts == 3, "level 1: hit = stumble, no heart lost (hits=%d hearts=%d)" % [kit.game.hits, kit.game.hearts])
	kit.start(SCENE, 4)
	var c := kit.game.debug_spawn("block", 0, 20.0)
	kit.until(func() -> bool: return c.position.z > 4.0, 6.0)
	kit.check(kit.game.hearts == 2, "level 4: obstacle hit costs a heart (hearts=%d)" % kit.game.hearts)
	# three hits -> game over
	kit.start(SCENE, 4)
	for i in 3:
		kit.game.debug_spawn("block", 0, 16.0 + i * 20.0)
	kit.until(func() -> bool: return kit.game.finished, 20.0)
	kit.check(kit.game.finished and kit.game.hearts <= 0, "3 hits end the level (hearts=%d)" % kit.game.hearts)
	# dodging the car by changing lane
	kit.start(SCENE, 4)
	var d := kit.game.debug_spawn("block", 0, 26.0)
	kit.go_lane(1)
	kit.until(func() -> bool: return d.position.z > 4.0, 6.0)
	kit.check(kit.game.hits == 0, "changing lane dodges the snowman (hits=%d)" % kit.game.hits)
	# star shield
	kit.start(SCENE, 4)
	kit.game._power("shield")
	var e := kit.game.debug_spawn("block", 0, 20.0)
	kit.until(func() -> bool: return e.position.z > 4.0, 6.0)
	kit.check(kit.game.hearts == 3, "star shield protects (hearts=%d)" % kit.game.hearts)


func _t_levels() -> void:
	for lv in [1, 3, 6]:
		print("== scripted player completes level %d" % lv)
		kit.start(SCENE, lv, false, 5)
		var g := kit.game
		var n := 0
		while not g.finished and n < 60 * 150:
			kit.bot_tick()
			kit.step()
			n += 1
		var done := g.ending >= 0.0 and g.hearts > 0
		kit.check(done, "level %d completed in %.0f s (dist %.0f/%.0f, hits %d, hearts %d, coins %d/%d, score %d)" % [
			lv, n / 60.0, g.dist, g.goal, g.hits, g.hearts, g.coins_got, g.coins_spawned, g.score])
		kit.check(g.coins_got > 0 and g.score > 0, "level %d collected coins" % lv)
		kit.check(not g.live.is_empty() or g.ending >= 0.0, "level %d spawned objects" % lv)


func _t_ramp() -> void:
	print("== ramp launch + arm trick")
	kit.start(SCENE, 3)
	var r := kit.game.debug_spawn("ramp", 0, 26.0)
	kit.until(func() -> bool: return kit.game.ramp_air, 8.0)
	kit.check(kit.game.ramp_air and kit.game.py > 1.0, "ramp launches the sled into the air (py=%.2f)" % kit.game.py)
	kit.seconds(0.3)
	kit.child.hands_up_apart(1.0)
	kit.until(func() -> bool: return kit.game.tricks > 0, 1.2)
	kit.check(kit.game.tricks == 1, "both arms up and apart = trick (tricks=%d, score=%d)" % [kit.game.tricks, kit.game.score])
	kit.until(func() -> bool: return kit.game.grounded, 3.0)
	kit.check(kit.game.grounded and kit.game.hits == 0, "lands safely")
	# hands together above the head (the exit gesture) must NOT count as a trick
	kit.start(SCENE, 3)
	var r2 := kit.game.debug_spawn("ramp", 0, 26.0)
	kit.until(func() -> bool: return kit.game.ramp_air, 8.0)
	kit.seconds(0.3)
	kit.child.hands_together_up(1.0)
	kit.seconds(1.2)
	kit.check(kit.game.tricks == 0, "hands together above head is not a trick (tricks=%d)" % kit.game.tricks)


## lint.sh parses scripts stand-alone, where autoloads are unknown. A script that (indirectly)
## extends MotionGame only passes if it has such an error of its own (the lint filter ignores those).
func _autoload_probe() -> bool:
	return Audio != null
