class_name OneEuroVec3
extends RefCounted
## One Euro filter (Casiez et al. 2012) for Vector3 signals.
## Low jitter when still, low lag when moving fast.

var min_cutoff: float
var beta: float
var d_cutoff: float
var _x := Vector3.ZERO
var _dx := Vector3.ZERO
var _has := false


func _init(p_min_cutoff := 1.0, p_beta := 0.5, p_d_cutoff := 1.0) -> void:
	min_cutoff = p_min_cutoff
	beta = p_beta
	d_cutoff = p_d_cutoff


static func _alpha(cutoff: float, dt: float) -> float:
	var tau := 1.0 / (TAU * cutoff)
	return 1.0 / (1.0 + tau / dt)


func reset() -> void:
	_has = false


func filter(x: Vector3, dt: float) -> Vector3:
	if not _has or dt <= 0.0:
		_has = true
		_x = x
		_dx = Vector3.ZERO
		return x
	var dx := (x - _x) / dt
	var ad := _alpha(d_cutoff, dt)
	_dx = _dx.lerp(dx, ad)
	var cutoff := min_cutoff + beta * _dx.length()
	var a := _alpha(cutoff, dt)
	_x = _x.lerp(x, a)
	return _x


func value() -> Vector3:
	return _x
