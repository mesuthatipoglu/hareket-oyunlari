extends Node
## Autoload "Quality": keeps the games fluid on slow laptops.
##
## While a game runs, the frame rate is watched; if it stays low, the 3D rendering cost is lowered
## one step (lower 3D resolution, no MSAA; then no shadows / glow). The level is remembered in
## Config so the next start begins at the right level. A low frame rate also delays the reaction to
## movements, so this matters for responsiveness, not only for looks.
##
##   0 = full quality, 1 = lighter, 2 = lightest

const MAX_LEVEL := 2
## Average fps below this (over WINDOW seconds, while a game is running) lowers the level.
const LOW_FPS := 40.0
const WINDOW := 4.0
const SETTLE := 3.0  # ignore the first seconds of a scene (loading, shader compilation)

var level := 0
var _scene: Node = null
var _scene_t := 0.0
var _acc_t := 0.0
var _acc_frames := 0


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	level = clampi(int(Config.quality_level), 0, MAX_LEVEL)
	get_tree().node_added.connect(_on_node_added)
	_apply_viewport()


func _process(dt: float) -> void:
	var scene := get_tree().current_scene
	if scene != _scene:
		_scene = scene
		_scene_t = 0.0
		_acc_t = 0.0
		_acc_frames = 0
	_scene_t += dt
	var playing: bool = scene is MotionGame and (scene as MotionGame).running and not get_tree().paused
	if not playing or _scene_t < SETTLE or Kinect.source == Kinect.Source.SCRIPT:
		_acc_t = 0.0
		_acc_frames = 0
		return
	_acc_t += dt
	_acc_frames += 1
	if _acc_t >= WINDOW:
		var fps := _acc_frames / _acc_t
		_acc_t = 0.0
		_acc_frames = 0
		if fps < LOW_FPS and level < MAX_LEVEL:
			set_level(level + 1)
			print("[Quality] %.0f fps -> seviye %d" % [fps, level])


func set_level(l: int) -> void:
	level = clampi(l, 0, MAX_LEVEL)
	Config.quality_level = level
	Config.save_settings()
	_apply_viewport()
	if level >= 2 and get_tree().current_scene != null:
		_lighten(get_tree().current_scene)


func _apply_viewport() -> void:
	var vp := get_viewport()
	match level:
		0:
			vp.msaa_3d = Viewport.MSAA_2X
			vp.scaling_3d_scale = 1.0
		1:
			vp.msaa_3d = Viewport.MSAA_DISABLED
			vp.scaling_3d_mode = Viewport.SCALING_3D_MODE_BILINEAR
			vp.scaling_3d_scale = 0.8
		_:
			vp.msaa_3d = Viewport.MSAA_DISABLED
			vp.scaling_3d_mode = Viewport.SCALING_3D_MODE_BILINEAR
			vp.scaling_3d_scale = 0.67
	vp.screen_space_aa = Viewport.SCREEN_SPACE_AA_FXAA


func _on_node_added(n: Node) -> void:
	if level >= 2:
		_lighten_node.call_deferred(n)


func _lighten(root: Node) -> void:
	_lighten_node(root)
	for c in root.get_children():
		_lighten(c)


func _lighten_node(n: Node) -> void:
	if not is_instance_valid(n):
		return
	if n is DirectionalLight3D:
		(n as DirectionalLight3D).shadow_enabled = false
	elif n is WorldEnvironment and (n as WorldEnvironment).environment != null:
		var env := (n as WorldEnvironment).environment
		env.glow_enabled = false
		env.ssao_enabled = false
