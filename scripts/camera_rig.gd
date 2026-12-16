extends Node3D
## First-person rig. Mouse yaw/pitch on ParallaxPivot, ADS field of view, trauma shake.
## Shake amplitude is trauma squared, so light hits stay small and explosions punch.

@export var mouse_sensitivity: float = 0.0018
@export var yaw_limit_degrees: float = 55.0
@export var pitch_min_degrees: float = -15.0
@export var pitch_max_degrees: float = 60.0
@export var hip_fov: float = 68.0
@export var ads_fov: float = 48.0
@export var ads_speed: float = 14.0
@export_range(0.3, 1.0, 0.05) var ads_sensitivity_scale: float = 0.68
@export var trauma_decay: float = 2.6
@export var max_shake_offset: float = 0.16
@export var max_shake_degrees: float = 2.4

@onready var _parallax_pivot: Node3D = $ParallaxPivot
@onready var _shake_pivot: Node3D = $ParallaxPivot/ShakePivot
@onready var _camera: Camera3D = $ParallaxPivot/ShakePivot/Camera3D

var trauma: float = 0.0

var _yaw: float = 0.0
var _pitch: float = 0.0
var _ads: float = 0.0
var _kick_pitch: float = 0.0
var _impact: float = 0.0
var _fov_kick: float = 0.0
var _fov_kick_speed: float = 10.0
var _noise := FastNoiseLite.new()


func _ready() -> void:
	_noise.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	_noise.seed = randi()
	_noise.frequency = 2.4
	if _camera:
		_camera.fov = hip_fov
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	GameManager.pause_changed.connect(_on_pause)
	GameManager.round_state_changed.connect(_on_round_state_changed)
	GameManager.trauma_requested.connect(add_trauma)


func _on_pause(is_paused: bool) -> void:
	if GameManager.state != GameManager.RoundState.PLAYING:
		return
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE if is_paused else Input.MOUSE_MODE_CAPTURED


func _on_round_state_changed(new_state: GameManager.RoundState) -> void:
	if new_state == GameManager.RoundState.ROUND_OVER:
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	elif not GameManager.paused:
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED


func _unhandled_input(event: InputEvent) -> void:
	if not event is InputEventMouseMotion:
		return
	if Input.mouse_mode != Input.MOUSE_MODE_CAPTURED:
		return
	var motion := event as InputEventMouseMotion
	var sensitivity := mouse_sensitivity * GameManager.mouse_sensitivity_scale * lerpf(1.0, ads_sensitivity_scale, _ads)
	# Positive pitch looks up. Negative yaw looks right.
	_yaw = clampf(
		_yaw - motion.relative.x * sensitivity,
		deg_to_rad(-yaw_limit_degrees),
		deg_to_rad(yaw_limit_degrees)
	)
	_pitch = clampf(
		_pitch - motion.relative.y * sensitivity,
		deg_to_rad(pitch_min_degrees),
		deg_to_rad(pitch_max_degrees)
	)


func punch_shot() -> void:
	add_trauma(0.62)
	_kick_fov(1.5, 0.15)


func punch_explosion() -> void:
	trauma = 1.0
	_kick_pitch = deg_to_rad(4.2)
	_impact = 1.0
	_kick_fov(5.0, 0.24)


func _kick_fov(degrees: float, recover_seconds: float) -> void:
	_fov_kick = degrees
	_fov_kick_speed = degrees / maxf(recover_seconds, 0.01)


func add_trauma(amount: float) -> void:
	trauma = clampf(trauma + amount, 0.0, 1.0)
	_kick_pitch = minf(_kick_pitch + deg_to_rad(5.5) * amount, deg_to_rad(4.0))


func _process(delta: float) -> void:
	_update_look()
	_update_fov(delta)
	_update_shake(delta)


func _update_look() -> void:
	if _parallax_pivot == null:
		return
	_parallax_pivot.rotation = Vector3(_pitch, _yaw, 0.0)


func _is_aiming() -> bool:
	if GameManager.paused or GameManager.reloading or Input.mouse_mode != Input.MOUSE_MODE_CAPTURED:
		return false
	return Input.is_mouse_button_pressed(MOUSE_BUTTON_RIGHT)


func _update_fov(delta: float) -> void:
	if _camera == null:
		return
	var target := 1.0 if _is_aiming() else 0.0
	var blend := 1.0 - exp(-ads_speed * delta)
	_ads = lerpf(_ads, target, blend)
	_fov_kick = move_toward(_fov_kick, 0.0, _fov_kick_speed * delta)
	_camera.fov = lerpf(hip_fov, ads_fov, _ads) + _fov_kick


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
