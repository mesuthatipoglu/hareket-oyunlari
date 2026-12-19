class_name RunEntity
extends Node3D
## One pooled thing on the track: obstacle, coin, power-up, ramp, finish line, scenery.

var key := ""
var kind := ""
## Track coordinate (metres from the start). World z = distance - s.
var s := 0.0
var lane := 0
## Hit box (half width, vertical range, half length).
var hw := 0.9
var y0 := 0.0
var y1 := 2.0
var hl := 0.6
## Own movement towards the player (moving trains), m/s.
var vel := 0.0
var hit := false
var taken := false
## Offset used by magnet-attracted coins.
var off := Vector3.ZERO
var pulled := false
var base_y := 0.0
var icon: Sprite3D
var marker: MeshInstance3D
var spin_node: Node3D
var spin := false


## Pool of reusable entities, keyed by variant name. `factory` builds a fresh one.
class Pool:
	var factory: Callable
	var parent: Node3D
	var _free := {}
	var created := 0

	func _init(p_parent: Node3D, p_factory: Callable) -> void:
		parent = p_parent
		factory = p_factory

	func prewarm(key: String, n: int) -> void:
		for i in n:
			give(_make(key))

	func _make(key: String) -> RunEntity:
		var e: RunEntity = factory.call(key)
		e.key = key
		e.visible = false
		created += 1
		if e.get_parent() == null:
			parent.add_child(e)
		return e

	func take(key: String) -> RunEntity:
		var arr: Array = _free.get(key, [])
		var e: RunEntity
		if arr.is_empty():
			e = _make(key)
		else:
			e = arr.pop_back()
		e.hit = false
		e.taken = false
		e.pulled = false
		e.off = Vector3.ZERO
		e.vel = 0.0
		e.visible = true
		return e

	func give(e: RunEntity) -> void:
		e.visible = false
		if not _free.has(e.key):
			_free[e.key] = []
		(_free[e.key] as Array).append(e)
