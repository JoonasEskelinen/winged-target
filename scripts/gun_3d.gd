extends Node3D
## Shouldered shotgun. The camera looks down the barrel; the front bead sits on that ray.
## Fires on layer 2, recoils, and reloads. Right mouse aims. R reloads.

@export_group("Aim")
## Camera-local hip pose. The buttstock drops off the bottom-right of the screen.
@export var hip_offset: Vector3 = Vector3(0.16, -0.18, -0.32)
## Shoulder angle in degrees. Yaw turns the barrel toward center; pitch stays almost level.
@export var hip_rotation_degrees: Vector3 = Vector3(1.5, 5.0, 0.0)
## Filled in by _align_ads_sights(). Z is how far the U-notch sits in front of the eye.
@export var ads_offset: Vector3 = Vector3(0.0, -0.05, -0.4)
@export var ads_rotation_degrees: Vector3 = Vector3.ZERO
## Camera-space depth of the rear U-notch while aiming. The helper solves X, Y, and rotation.
@export var ads_notch_distance: float = 0.44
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
@onready var _ear_l: Node3D = $AimPivot/RecoilPivot/RearSight/EarL
@onready var _ear_r: Node3D = $AimPivot/RecoilPivot/RearSight/EarR
@onready var _bead: MeshInstance3D = $AimPivot/RecoilPivot/FrontSight/Bead
@onready var _fire_player: AudioStreamPlayer = $FirePlayer
@onready var _reload_player: AudioStreamPlayer = $ReloadPlayer

const _SWAY_LIMIT := 0.05
const _SHOULDER := Vector3(-0.36, -0.34, 0.26)
const _PUMP_SLIDE := 0.12
const _SLEEVE_FOLLOW := 9.0

var _camera: Camera3D
var _cooldown: float = 0.0
var _ads: float = 0.0
var _sway_yaw: float = 0.0
var _sway_pitch: float = 0.0
var _hand_rest: Vector3 = Vector3.ZERO
var _wrist_local: Vector3 = Vector3.ZERO
var _sleeve_wrist: Vector3 = Vector3.ZERO
var _recoil_tween: Tween
var _reload_tween: Tween
var _pump_tween: Tween
var _flash_tween: Tween


func _ready() -> void:
	_camera = _find_camera()
	_muzzle_flash.hide()
	_build_support_arm()
	_align_ads_sights()
	position = hip_offset
	rotation_degrees = hip_rotation_degrees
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
	rotation_degrees = hip_rotation_degrees.lerp(ads_rotation_degrees, _ads)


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
	_pump_tween.tween_property(_hand_pivot, "position", pulled, 0.22).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	_pump_tween.tween_interval(0.08)
	_pump_tween.tween_property(_hand_pivot, "position", _hand_rest, 0.2).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN_OUT)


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
	return _hand_pivot.position + _wrist_local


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
	# Unit-length faceted sleeve, local Y running from the shoulder to the wrist.
	_sleeve.basis = Basis(x, y, z)
	_sleeve.scale = Vector3(1.0, length, 1.0)
	_sleeve.position = _SHOULDER + delta * 0.5


func _align_ads_sights() -> void:
	if _ear_l == null or _ear_r == null or _bead == null or recoil_pivot == null:
		return
	var notch := _notch_local()
	var bead_top := _bead_top_local()
	var sight := bead_top - notch
	if sight.length_squared() < 0.0001:
		return
	var dir := sight.normalized()
	var look := Basis.looking_at(dir, Vector3.UP)
	var align := look.inverse()
	var turned := align * notch
	ads_offset = Vector3(-turned.x, -turned.y, -ads_notch_distance - turned.z)
	var euler := align.get_euler(EULER_ORDER_YXZ)
	ads_rotation_degrees = Vector3(rad_to_deg(euler.x), rad_to_deg(euler.y), rad_to_deg(euler.z))


func _notch_local() -> Vector3:
	var to_recoil := recoil_pivot.global_transform.affine_inverse()
	return (to_recoil * _ear_l.global_position + to_recoil * _ear_r.global_position) * 0.5


func _bead_top_local() -> Vector3:
	var aabb := _bead.mesh.get_aabb()
	var top := Vector3(aabb.get_center().x, aabb.position.y + aabb.size.y, aabb.get_center().z)
	return recoil_pivot.global_transform.affine_inverse() * _bead.to_global(top)


func _build_support_arm() -> void:
	if _hand_pivot == null or _sleeve == null:
		return
	_hand_pivot.position = Vector3(-0.02, -0.05, -0.27)
	var to_hand := _hand_pivot.position - _SHOULDER
	var reach := to_hand.length()
	if reach < 0.001:
		return
	var dir := to_hand / reach
	_wrist_local = -dir * 0.062
	_hand_rest = _hand_pivot.position
	var stale := _hand_pivot.get_children()
	for child in stale:
		child.free()
	var sleeve_mat := _flat_mat(Color(0.149, 0.165, 0.180), 0.9)
	var skin := _flat_mat(Color(0.898, 0.722, 0.6), 0.85)
	var glove := _flat_mat(Color(0.122, 0.133, 0.149), 0.82)
	_sleeve.material_override = sleeve_mat
	_sleeve.mesh = _make_sleeve_mesh()
	_sleeve.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_add_taper(_hand_pivot, "Wrist", _wrist_local, _wrist_local * 0.22, 0.032, 0.028, skin)
	_add_prism(_hand_pivot, "Palm", Vector3(0.016, -0.002, 0.0), Vector3(0, 0, 1), 0.074, 0.028, 0.012, glove)
	_add_prism(_hand_pivot, "GloveBack", Vector3(-0.022, 0.02, 0.002), Vector3(0, 0, 1), 0.062, 0.016, 0.016, glove)
	_add_prism(_hand_pivot, "Knuckles", Vector3(0.002, 0.008, -0.004), Vector3(0, 0, 1), 0.054, 0.015, 0.01, glove)
	var slots: Array[Vector2] = [Vector2(-0.026, 0.0), Vector2(-0.009, 0.0), Vector2(0.008, 0.0), Vector2(0.025, 0.0)]
	var names: PackedStringArray = ["Index", "Middle", "Ring", "Pinky"]
	for i in names.size():
		_build_finger(names[i], slots[i].x, glove, skin)
	_build_thumb(skin)


func _build_finger(finger_name: String, z: float, glove: Material, skin: Material) -> void:
	var root := Vector3(-0.002, 0.008, z)
	var under := Vector3(0.018, -0.008, z)
	var side := Vector3(0.036, 0.006, z)
	var tip := Vector3(0.046, 0.022, z)
	_add_taper(_hand_pivot, finger_name + "Band", root, under, 0.012, 0.011, glove)
	_add_taper(_hand_pivot, finger_name + "Mid", under, side, 0.011, 0.01, glove)
	_add_taper(_hand_pivot, finger_name + "Tip", side, tip, 0.01, 0.008, skin)


func _build_thumb(skin: Material) -> void:
	var base := Vector3(-0.018, 0.028, 0.022)
	var mid := Vector3(-0.006, 0.036, -0.01)
	var tip := Vector3(0.002, 0.038, -0.052)
	_add_taper(_hand_pivot, "Thumb", base, mid, 0.014, 0.012, skin)
	_add_taper(_hand_pivot, "ThumbTip", mid, tip, 0.012, 0.009, skin)


func _flat_mat(color: Color, roughness: float) -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.albedo_color = color
	mat.roughness = roughness
	mat.metallic = 0.0
	return mat


func _add_prism(parent: Node3D, node_name: String, origin: Vector3, axis: Vector3, length: float, rx: float, ry: float, mat: Material) -> void:
	var y := axis.normalized()
	var start := origin - y * (length * 0.5)
	var finish := origin + y * (length * 0.5)
	_add_taper(parent, node_name, start, finish, rx, ry, mat)


func _add_taper(parent: Node3D, node_name: String, start: Vector3, finish: Vector3, radius_start: float, radius_end: float, mat: Material) -> void:
	var node := MeshInstance3D.new()
	node.name = node_name
	node.mesh = _taper_mesh(start, finish, radius_start, radius_end)
	node.material_override = mat
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(node)


func _make_sleeve_mesh() -> ArrayMesh:
	var rings: Array = []
	_keep_ring(rings, _ellipse_ring(-0.5, 0.062, 0.054))
	_keep_ring(rings, _ellipse_ring(-0.18, 0.054, 0.048))
	_keep_ring(rings, _ellipse_ring(0.16, 0.046, 0.04))
	_keep_ring(rings, _ellipse_ring(0.34, 0.042, 0.037))
	_keep_ring(rings, _ellipse_ring(0.4, 0.042, 0.037))
	_keep_ring(rings, _ellipse_ring(0.44, 0.054, 0.048))
	_keep_ring(rings, _ellipse_ring(0.5, 0.05, 0.045))
	return _mesh_from_rings(rings)


func _taper_mesh(start: Vector3, finish: Vector3, radius_start: float, radius_end: float) -> ArrayMesh:
	var axis := finish - start
	var length := axis.length()
	if length < 0.0001:
		return ArrayMesh.new()
	var y := axis / length
	var x := y.cross(Vector3.UP)
	if x.length_squared() < 0.000001:
		x = y.cross(Vector3.RIGHT)
	x = x.normalized()
	var z := x.cross(y).normalized()
	var rings: Array = []
	_keep_ring(rings, _oriented_ring(start, x, z, radius_start, radius_start * 0.92))
	_keep_ring(rings, _oriented_ring((start + finish) * 0.5, x, z, (radius_start + radius_end) * 0.52, (radius_start + radius_end) * 0.48))
	_keep_ring(rings, _oriented_ring(finish, x, z, radius_end, radius_end * 0.9))
	return _mesh_from_rings(rings)


func _keep_ring(rings: Array, ring: PackedVector3Array) -> void:
	var copy := PackedVector3Array()
	copy.append_array(ring)
	rings.append(copy)


func _ellipse_ring(y: float, rx: float, rz: float) -> PackedVector3Array:
	return _oriented_ring(Vector3(0, y, 0), Vector3.RIGHT, Vector3.BACK, rx, rz)


func _oriented_ring(center: Vector3, x: Vector3, z: Vector3, rx: float, rz: float) -> PackedVector3Array:
	var ring := PackedVector3Array()
	for i in 8:
		var angle := TAU * float(i) / 8.0 + PI / 8.0
		ring.append(center + x * (cos(angle) * rx) + z * (sin(angle) * rz))
	return ring


func _mesh_from_rings(rings: Array) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	if rings.is_empty() or (rings[0] as PackedVector3Array).size() < 3:
		return st.commit()
	var count := (rings[0] as PackedVector3Array).size()
	for r in range(rings.size() - 1):
		var a := PackedVector3Array()
		a.append_array(rings[r])
		var b := PackedVector3Array()
		b.append_array(rings[r + 1])
		for i in count:
			var j := (i + 1) % count
			_add_face(st, a[i], a[j], b[j])
			_add_face(st, a[i], b[j], b[i])
	_add_cap(st, rings[0], true)
	_add_cap(st, rings[rings.size() - 1], false)
	return st.commit()


func _add_cap(st: SurfaceTool, ring: PackedVector3Array, flip: bool) -> void:
	if ring.size() < 3:
		return
	var center := Vector3.ZERO
	for point in ring:
		center += point
	center /= float(ring.size())
	for i in ring.size():
		var j := (i + 1) % ring.size()
		if flip:
			_add_face(st, center, ring[j], ring[i])
		else:
			_add_face(st, center, ring[i], ring[j])


func _add_face(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3) -> void:
	var normal := (b - a).cross(c - a)
	if normal.length_squared() <= 0.0:
		return
	normal = normal.normalized()
	st.set_normal(normal)
	st.add_vertex(a)
	st.set_normal(normal)
	st.add_vertex(b)
	st.set_normal(normal)
	st.add_vertex(c)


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
