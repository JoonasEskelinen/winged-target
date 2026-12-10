extends Node3D
## Shouldered shotgun. The camera looks down the barrel; the front bead sits on that ray.
## Fires on layer 2, recoils, and reloads. Right mouse aims. R reloads.

@export_group("Aim")
## Camera-local hip pose. Positive Z tucks the buttstock behind the camera.
@export var hip_offset: Vector3 = Vector3(0.13, -0.08, -0.14)
## Camera-local aim pose. Y cancels FrontSightBead's height so the bead sits on the center ray.
@export var ads_offset: Vector3 = Vector3(0.0, -0.035, -0.18)
@export var ads_speed: float = 12.0
## Radians of lag per pixel of mouse movement. The shotgun trails a fast look, then settles.
@export var weapon_sway: float = 0.0008
@export var sway_recovery: float = 9.0
@export_range(0.0, 1.0, 0.01) var ads_sway_scale: float = 0.22

@export_group("Fire")
@export var max_range: float = 200.0
@export var fire_cooldown: float = 0.11
@export var fire_sound: AudioStream
@export var reload_sound: AudioStream

@onready var aim_pivot: Node3D = $AimPivot
@onready var recoil_pivot: Node3D = $AimPivot/RecoilPivot
@onready var _muzzle_flash: Node3D = $AimPivot/RecoilPivot/MuzzleFlash
@onready var _hand_pivot: Node3D = $AimPivot/RecoilPivot/SupportArm/HandPivot
@onready var _sleeve: MeshInstance3D = $AimPivot/RecoilPivot/SupportArm/Sleeve
@onready var _fire_player: AudioStreamPlayer = $FirePlayer
@onready var _reload_player: AudioStreamPlayer = $ReloadPlayer

const _SWAY_LIMIT := 0.05
const _SHOULDER := Vector3(-0.26, -0.34, 0.22)
const _WRIST_LOCAL := Vector3(-0.028, -0.004, 0.016)
const _PUMP_SLIDE := 0.12
const _SLEEVE_FOLLOW := 9.0

var _camera: Camera3D
var _cooldown: float = 0.0
var _ads: float = 0.0
var _sway_yaw: float = 0.0
var _sway_pitch: float = 0.0
var _hand_rest: Vector3 = Vector3.ZERO
var _sleeve_wrist: Vector3 = Vector3.ZERO
var _recoil_tween: Tween
var _reload_tween: Tween
var _pump_tween: Tween
var _flash_tween: Tween


func _ready() -> void:
	_camera = _find_camera()
	_muzzle_flash.hide()
	position = hip_offset
	if _hand_pivot:
		_hand_rest = _hand_pivot.position
	_sleeve_wrist = _wrist_point()
	_place_sleeve(_sleeve_wrist)
	if fire_sound == null:
		fire_sound = _load_stream("gunShot.mp3")
	if reload_sound == null:
		reload_sound = _load_stream("gunReload.wav")
	if _fire_player:
		_fire_player.stream = fire_sound
	if _reload_player:
		_reload_player.stream = reload_sound


func _process(delta: float) -> void:
	_cooldown = maxf(_cooldown - delta, 0.0)
	_update_aim(delta)
	_update_sway(delta)
	_update_sleeve(delta)


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventMouseMotion and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		var motion := event as InputEventMouseMotion
		# Yaw lags behind a turn. Pitch lags behind a look up or down.
		_sway_yaw = clampf(_sway_yaw + motion.relative.x * weapon_sway, -_SWAY_LIMIT, _SWAY_LIMIT)
		_sway_pitch = clampf(_sway_pitch + motion.relative.y * weapon_sway, -_SWAY_LIMIT, _SWAY_LIMIT)
		return
	if event is InputEventMouseButton:
		var mouse_event := event as InputEventMouseButton
		if mouse_event.pressed and mouse_event.button_index == MOUSE_BUTTON_LEFT:
			_fire()
			get_viewport().set_input_as_handled()
	elif event is InputEventKey:
		var key_event := event as InputEventKey
		if key_event.pressed and not key_event.echo and key_event.keycode == KEY_R:
			_start_reload()
			get_viewport().set_input_as_handled()


func _find_camera() -> Camera3D:
	var node: Node = self
	while node:
		if node is Camera3D:
			return node as Camera3D
		node = node.get_parent()
	return get_viewport().get_camera_3d()


func _is_aiming() -> bool:
	if GameManager.paused or Input.mouse_mode != Input.MOUSE_MODE_CAPTURED:
		return false
	return Input.is_mouse_button_pressed(MOUSE_BUTTON_RIGHT)


func _update_aim(delta: float) -> void:
	var target := 1.0 if _is_aiming() else 0.0
	var blend := 1.0 - exp(-ads_speed * delta)
	_ads = lerpf(_ads, target, blend)
	position = hip_offset.lerp(ads_offset, _ads)


func _update_sway(delta: float) -> void:
	if aim_pivot == null:
		return
	var recover := 1.0 - exp(-sway_recovery * delta)
	_sway_yaw = lerpf(_sway_yaw, 0.0, recover)
	_sway_pitch = lerpf(_sway_pitch, 0.0, recover)
	var tighten := lerpf(1.0, ads_sway_scale, _ads)
	var yaw := _sway_yaw * tighten
	var pitch := _sway_pitch * tighten
	aim_pivot.rotation = Vector3(pitch, yaw, -yaw * 0.45)
	aim_pivot.position = Vector3(-yaw * 0.14, pitch * 0.08, 0.0)


func _fire() -> void:
	if _cooldown > 0.0:
		return
	if not GameManager.try_fire():
		return
	_cooldown = fire_cooldown
	_play_fire_sound()
	_play_recoil()
	_play_muzzle_flash()
	_punch_camera()
	var hit := _cast()
	if hit.is_empty():
		return
	var target := hit["collider"] as Target3D
	if target and target.take_hit():
		GameManager.notify_hit()


func _start_reload() -> void:
	if not GameManager.start_reload():
		return
	_play_reload_sound()
	_stop_recoil()
	if _reload_tween != null and _reload_tween.is_valid():
		_reload_tween.kill()
	var tilted := Vector3(deg_to_rad(35.0), 0.0, deg_to_rad(-20.0))
	_reload_tween = create_tween()
	_reload_tween.tween_property(recoil_pivot, "rotation", tilted, 0.16).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	_reload_tween.tween_interval(0.64)
	_reload_tween.tween_callback(_complete_reload)
	_play_pump()


func _play_pump() -> void:
	if _hand_pivot == null:
		return
	if _pump_tween != null and _pump_tween.is_valid():
		_pump_tween.kill()
	_hand_pivot.position = _hand_rest
	var pulled := _hand_rest + Vector3(0.0, 0.0, _PUMP_SLIDE)
	_pump_tween = create_tween()
	_pump_tween.tween_property(_hand_pivot, "position", pulled, 0.18).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	_pump_tween.tween_interval(0.1)
	_pump_tween.tween_property(_hand_pivot, "position", _hand_rest, 0.07).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)


func _complete_reload() -> void:
	recoil_pivot.position = Vector3.ZERO
	recoil_pivot.rotation = Vector3.ZERO
	if _pump_tween != null and _pump_tween.is_valid():
		_pump_tween.kill()
	if _hand_pivot:
		_hand_pivot.position = _hand_rest
	_sleeve_wrist = _wrist_point()
	_place_sleeve(_sleeve_wrist)
	GameManager.finish_reload()


func _update_sleeve(delta: float) -> void:
	var target := _wrist_point()
	var blend := 1.0 - exp(-_SLEEVE_FOLLOW * delta)
	_sleeve_wrist = _sleeve_wrist.lerp(target, blend)
	_place_sleeve(_sleeve_wrist)


func _wrist_point() -> Vector3:
	if _hand_pivot == null:
		return _SHOULDER
	return _hand_pivot.position + _WRIST_LOCAL


func _place_sleeve(wrist: Vector3) -> void:
	if _sleeve == null:
		return
	var delta := wrist - _SHOULDER
	var length := delta.length()
	if length < 0.001:
		return
	var y := delta / length
	var x := y.cross(Vector3.FORWARD)
	if x.length_squared() < 0.0001:
		x = y.cross(Vector3.RIGHT)
	x = x.normalized()
	var z := x.cross(y).normalized()
	# Stretch the unit-height cylinder along its local Y, from the shoulder to the wrist.
	_sleeve.basis = Basis(x, y, z)
	_sleeve.scale = Vector3(1.0, length, 1.0)
	_sleeve.position = _SHOULDER + delta * 0.5


func _play_recoil() -> void:
	_stop_recoil()
	var roll := deg_to_rad(randf_range(-3.0, 3.0))
	_recoil_tween = create_tween()
	_recoil_tween.tween_property(recoil_pivot, "position:z", 0.28, 0.04).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	_recoil_tween.parallel().tween_property(recoil_pivot, "rotation:x", deg_to_rad(16.0), 0.04).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	_recoil_tween.parallel().tween_property(recoil_pivot, "rotation:z", roll, 0.04).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	_recoil_tween.tween_property(recoil_pivot, "position:z", 0.0, 0.22).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	_recoil_tween.parallel().tween_property(recoil_pivot, "rotation:x", 0.0, 0.22).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	_recoil_tween.parallel().tween_property(recoil_pivot, "rotation:z", 0.0, 0.22).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)


func _stop_recoil() -> void:
	if _recoil_tween != null and _recoil_tween.is_valid():
		_recoil_tween.kill()
	recoil_pivot.position = Vector3.ZERO
	recoil_pivot.rotation = Vector3.ZERO


func _punch_camera() -> void:
	var node: Node = self
	while node:
		if node.has_method("punch_shot"):
			node.punch_shot()
			return
		node = node.get_parent()
	GameManager.request_shake(0.62)


func _play_fire_sound() -> void:
	if _fire_player == null or fire_sound == null:
		return
	_fire_player.stream = fire_sound
	_fire_player.pitch_scale = randf_range(0.93, 1.07)
	_fire_player.play()


func _play_reload_sound() -> void:
	if _reload_player == null or reload_sound == null:
		return
	_reload_player.stream = reload_sound
	_reload_player.pitch_scale = randf_range(0.97, 1.03)
	_reload_player.play()


func _load_stream(file_name: String) -> AudioStream:
	var candidates: Array[String] = [
		"res://assets/audio/%s" % file_name,
		"res://assets/%s" % file_name,
		"res://sounds/%s" % file_name,
	]
	for path in candidates:
		if ResourceLoader.exists(path):
			return load(path) as AudioStream
	push_warning("Gun3D could not find %s in assets/audio, assets, or sounds." % file_name)
	return null


func _play_muzzle_flash() -> void:
	_muzzle_flash.show()
	_muzzle_flash.scale = Vector3.ONE * randf_range(0.8, 1.25)
	if _flash_tween != null and _flash_tween.is_valid():
		_flash_tween.kill()
	_flash_tween = create_tween()
	_flash_tween.tween_interval(0.05)
	_flash_tween.tween_callback(_muzzle_flash.hide)


func _cast() -> Dictionary:
	if _camera == null:
		return {}
	var origin := _ray_origin()
	var normal := _ray_normal()
	var query := PhysicsRayQueryParameters3D.create(origin, origin + normal * max_range)
	query.collision_mask = GameManager.TARGET_LAYER
	query.collide_with_areas = true
	query.collide_with_bodies = true
	return _camera.get_world_3d().direct_space_state.intersect_ray(query)


func _ray_origin() -> Vector3:
	return _camera.global_position


func _ray_normal() -> Vector3:
	return -_camera.global_transform.basis.z
