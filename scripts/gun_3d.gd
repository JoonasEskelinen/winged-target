extends Node3D
## Viewmodel gun. Aims down the camera ray through the mouse, fires on layer 2, recoils, reloads.

@export var aim_sharpness: float = 20.0
@export var max_range: float = 200.0
@export var fallback_plane_z: float = -25.0
@export var fire_cooldown: float = 0.11
@export var fire_sound: AudioStream
@export var reload_sound: AudioStream

@onready var aim_pivot: Node3D = $AimPivot
@onready var recoil_pivot: Node3D = $AimPivot/RecoilPivot
@onready var _muzzle_flash: Node3D = $AimPivot/RecoilPivot/MuzzleFlash
@onready var _fire_player: AudioStreamPlayer = $FirePlayer
@onready var _reload_player: AudioStreamPlayer = $ReloadPlayer
@onready var _rest_position: Vector3 = position

var _camera: Camera3D
var _cooldown: float = 0.0
var _recoil_tween: Tween
var _reload_tween: Tween
var _flash_tween: Tween


func _ready() -> void:
	_camera = _find_camera()
	_muzzle_flash.hide()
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
	_aim(delta)


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventMouseButton:
		var mouse_event := event as InputEventMouseButton
		if not mouse_event.pressed:
			return
		if mouse_event.button_index == MOUSE_BUTTON_LEFT:
			_fire()
			get_viewport().set_input_as_handled()
		elif mouse_event.button_index == MOUSE_BUTTON_RIGHT:
			_start_reload()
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


func _aim(delta: float) -> void:
	if _camera == null or aim_pivot == null:
		return
	var point := _aim_point()
	var current := aim_pivot.global_transform
	var to_point := point - current.origin
	if to_point.length_squared() < 0.0001:
		return
	var up := _camera.global_transform.basis.y.normalized()
	if absf(to_point.normalized().dot(up)) > 0.98:
		up = _camera.global_transform.basis.x.normalized()
	var desired := current.looking_at(point, up)
	var weight := 1.0 - exp(-aim_sharpness * delta)
	var blended := current.basis.slerp(desired.basis, weight).orthonormalized()
	aim_pivot.global_transform = Transform3D(blended, current.origin)


func _aim_point() -> Vector3:
	var hit := _cast()
	if not hit.is_empty():
		return hit["position"] as Vector3
	var origin := _ray_origin()
	var normal := _ray_normal()
	if absf(normal.z) > 0.0001:
		var travel := (fallback_plane_z - origin.z) / normal.z
		if travel > 0.0:
			return origin + normal * travel
	return origin + normal * 40.0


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


func _complete_reload() -> void:
	recoil_pivot.position = Vector3.ZERO
	recoil_pivot.rotation = Vector3.ZERO
	position = _rest_position
	GameManager.finish_reload()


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
	return _camera.project_ray_origin(get_viewport().get_mouse_position())


func _ray_normal() -> Vector3:
	return _camera.project_ray_normal(get_viewport().get_mouse_position())
