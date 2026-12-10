extends Node3D
## Fixed camera with a few degrees of mouse parallax and trauma screen shake.
## Shake amplitude is trauma squared, so light hits stay small and explosions punch.

@export_range(2.0, 4.0, 0.1) var max_tilt_degrees: float = 3.0
@export var tilt_smoothing: float = 7.0
@export var trauma_decay: float = 2.6
@export var max_shake_offset: float = 0.16
@export var max_shake_degrees: float = 2.4

@onready var _parallax_pivot: Node3D = $ParallaxPivot
@onready var _shake_pivot: Node3D = $ParallaxPivot/ShakePivot
@onready var _camera: Camera3D = $ParallaxPivot/ShakePivot/Camera3D

var trauma: float = 0.0

var _tilt: Vector2 = Vector2.ZERO
var _kick_pitch: float = 0.0
var _base_fov: float = 65.0
var _impact: float = 0.0
var _fov_tween: Tween
var _noise := FastNoiseLite.new()


func _ready() -> void:
	_noise.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	_noise.seed = randi()
	_noise.frequency = 2.4
	if _camera:
		_base_fov = _camera.fov
	GameManager.trauma_requested.connect(add_trauma)


func punch_shot() -> void:
	add_trauma(0.62)
	_kick_fov(1.5, 0.15)


func punch_explosion() -> void:
	trauma = 1.0
	_kick_pitch = deg_to_rad(4.2)
	_impact = 1.0
	_kick_fov(5.0, 0.24)


func _kick_fov(degrees: float, recover_seconds: float) -> void:
	if _camera == null:
		return
	if _fov_tween != null and _fov_tween.is_valid():
		_fov_tween.kill()
	_camera.fov = _base_fov + degrees
	_fov_tween = create_tween()
	_fov_tween.tween_property(_camera, "fov", _base_fov, recover_seconds).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)


func add_trauma(amount: float) -> void:
	trauma = clampf(trauma + amount, 0.0, 1.0)
	_kick_pitch = minf(_kick_pitch + deg_to_rad(5.5) * amount, deg_to_rad(4.0))


func _process(delta: float) -> void:
	_update_parallax(delta)
	_update_shake(delta)


func _update_parallax(delta: float) -> void:
	var viewport_size := get_viewport().get_visible_rect().size
	if viewport_size.x <= 1.0 or viewport_size.y <= 1.0:
		return
	var mouse := get_viewport().get_mouse_position()
	var nx := clampf(mouse.x / viewport_size.x * 2.0 - 1.0, -1.0, 1.0)
	var ny := clampf(mouse.y / viewport_size.y * 2.0 - 1.0, -1.0, 1.0)
	var max_rad := deg_to_rad(max_tilt_degrees)
	# Positive pitch looks up. Negative yaw looks right.
	var target := Vector2(-ny * max_rad, -nx * max_rad)
	var blend := 1.0 - exp(-tilt_smoothing * delta)
	_tilt = _tilt.lerp(target, blend)
	_parallax_pivot.rotation = Vector3(_tilt.x, _tilt.y, 0.0)


func _update_shake(delta: float) -> void:
	trauma = maxf(trauma - trauma_decay * delta, 0.0)
	_kick_pitch = move_toward(_kick_pitch, 0.0, deg_to_rad(30.0) * delta)
	_impact = move_toward(_impact, 0.0, 2.8 * delta)
	var intensity := trauma * trauma
	if intensity <= 0.0001 and absf(_kick_pitch) <= 0.0001 and _impact <= 0.001:
		_shake_pivot.position = Vector3.ZERO
		_shake_pivot.rotation = Vector3.ZERO
		return
	var time := float(Time.get_ticks_msec()) * 0.03
	var nx := _noise.get_noise_2d(time, 2.0)
	var ny := _noise.get_noise_2d(8.0, time * 1.15)
	var nz := _noise.get_noise_2d(time * 0.85, 16.0)
	var punch := 1.0 + _impact * 1.4
	var rot_amp := deg_to_rad(max_shake_degrees) * intensity * punch
	_shake_pivot.position = Vector3(nx, ny, 0.0) * max_shake_offset * intensity * punch
	_shake_pivot.rotation = Vector3(ny * rot_amp + _kick_pitch, nx * rot_amp, nz * rot_amp)
