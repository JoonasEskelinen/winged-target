extends Node3D
## Shouldered pump shotgun. Looks down the ventilated rib; front fiber bead sits on the aim ray.
## Fires on layer 2, recoils, and reloads in sync with ReloadPlayer. Right mouse aims. R reloads.

@export_group("Aim")
## Camera-local hip pose. Buttstock stays tucked into the right shoulder off-screen.
@export var hip_offset: Vector3 = Vector3(0.165, -0.15, -0.14)
## Shoulder angle in degrees. Yaw turns the barrel slightly inward; slight roll frames the receiver.
@export var hip_rotation_degrees: Vector3 = Vector3(1.2, 6.8, -2.2)
## Filled in by _align_ads_sights(). Z puts the rear U-notch close enough to clear the stock.
@export var ads_offset: Vector3 = Vector3(0.0, -0.049, -0.058)
@export var ads_rotation_degrees: Vector3 = Vector3.ZERO
## Camera-space depth of the rear U-notch while aiming. The helper solves X, Y, and rotation.
@export var ads_notch_distance: float = 0.126
@export var ads_speed: float = 14.0
## Radians of lag per pixel of mouse movement. The shotgun trails a fast look, then settles.
@export var weapon_sway: float = 0.00075
@export var sway_recovery: float = 10.0
@export_range(0.0, 1.0, 0.01) var ads_sway_scale: float = 0.18

@export_group("Fire")
@export var max_range: float = 200.0
@export var fire_cooldown: float = 0.11
@export var fire_sound: AudioStream
@export var reload_sound: AudioStream

@onready var aim_pivot: Node3D = $AimPivot
@onready var recoil_pivot: Node3D = $AimPivot/RecoilPivot
@onready var _muzzle_flash: Node3D = $AimPivot/RecoilPivot/MuzzleFlash
@onready var _support_arm: Node3D = $AimPivot/RecoilPivot/SupportArm
@onready var _hand_pivot: Node3D = $AimPivot/RecoilPivot/SupportArm/HandPivot
@onready var _sleeve: MeshInstance3D = $AimPivot/RecoilPivot/SupportArm/Sleeve
@onready var _ear_l: Node3D = $AimPivot/RecoilPivot/RearSight/EarL
@onready var _ear_r: Node3D = $AimPivot/RecoilPivot/RearSight/EarR
@onready var _bead: MeshInstance3D = $AimPivot/RecoilPivot/FrontSight/Bead
@onready var _fire_player: AudioStreamPlayer = $FirePlayer
@onready var _reload_player: AudioStreamPlayer = $ReloadPlayer

const _SWAY_LIMIT := 0.055
const _SHOULDER := Vector3(-0.46, -0.05, 0.02)
const _UPPER_ARM_LEN := 0.25
const _FOREARM_LEN := 0.26
const _ELBOW_POLE := Vector3(-0.86, -0.45, -0.22)
const _PUMP_SLIDE := 0.088
const _SLEEVE_FOLLOW := 28.0
const _CUFF_LAG_LIMIT := 0.008

static var _splash_mesh: Mesh
static var _splash_process_mat: ParticleProcessMaterial
static var _foam_ring_mesh: Mesh
static var _foam_ring_mat: StandardMaterial3D
static var _dirt_mesh: Mesh
static var _dirt_process_mat: ParticleProcessMaterial
static var _dust_puff_mesh: Mesh
static var _dust_puff_mat: StandardMaterial3D

var _camera: Camera3D
var _cooldown: float = 0.0
var _ads: float = 0.0
var _sway_yaw: float = 0.0
var _sway_pitch: float = 0.0
var _sway_target_yaw: float = 0.0
var _sway_target_pitch: float = 0.0
var _breath_time: float = 0.0
var _hand_rest: Vector3 = Vector3.ZERO
var _wrist_local: Vector3 = Vector3.ZERO
var _sleeve_wrist: Vector3 = Vector3.ZERO
var _last_built_wrist: Vector3 = Vector3(1e9, 1e9, 1e9)
var _cuff_trim: MeshInstance3D
var _cuff_recess: MeshInstance3D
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
	_rebuild_sleeve_meshes(_sleeve_wrist)
	if fire_sound == null:
		fire_sound = _load_stream("gunShot.mp3")
	if reload_sound == null:
		reload_sound = _load_stream("gunReload.wav")
	if _fire_player:
		_fire_player.stream = fire_sound
	if _reload_player:
		_reload_player.stream = reload_sound
	GameManager.round_state_changed.connect(_on_round_state_changed)
	GameManager.round_restarted.connect(_on_round_restarted)


func _process(delta: float) -> void:
	_cooldown = maxf(_cooldown - delta, 0.0)
	_update_aim(delta)
	_update_sway(delta)
	_update_sleeve(delta)


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventMouseMotion and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		var motion := event as InputEventMouseMotion
		# Yaw lags behind a turn. Pitch lags behind a look up or down.
		_sway_target_yaw = clampf(_sway_target_yaw + motion.relative.x * weapon_sway, -_SWAY_LIMIT, _SWAY_LIMIT)
		_sway_target_pitch = clampf(_sway_target_pitch + motion.relative.y * weapon_sway, -_SWAY_LIMIT, _SWAY_LIMIT)
		return
	if GameManager.state != GameManager.RoundState.PLAYING:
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
	if GameManager.paused or GameManager.reloading or Input.mouse_mode != Input.MOUSE_MODE_CAPTURED:
		return false
	return Input.is_mouse_button_pressed(MOUSE_BUTTON_RIGHT)


func _update_aim(delta: float) -> void:
	var target := 1.0 if _is_aiming() else 0.0
	var blend := 1.0 - exp(-ads_speed * delta)
	_ads = lerpf(_ads, target, blend)
	var arc := sin(_ads * PI)
	position = hip_offset.lerp(ads_offset, _ads) + Vector3(0.0, -0.007 * arc, 0.0)
	rotation_degrees = hip_rotation_degrees.lerp(ads_rotation_degrees, _ads) + Vector3(0.0, 0.0, -2.2 * arc)


func _update_sway(delta: float) -> void:
	if aim_pivot == null:
		return
	var decay := 1.0 - exp(-sway_recovery * delta)
	_sway_target_yaw = lerpf(_sway_target_yaw, 0.0, decay)
	_sway_target_pitch = lerpf(_sway_target_pitch, 0.0, decay)
	var follow := 1.0 - exp(-18.0 * delta)
	_sway_yaw = lerpf(_sway_yaw, _sway_target_yaw, follow)
	_sway_pitch = lerpf(_sway_pitch, _sway_target_pitch, follow)
	_breath_time += delta
	var breath_scale := lerpf(1.0, 0.14, _ads)
	var breath_pos := Vector3(
		sin(_breath_time * 1.45) * 0.0022,
		sin(_breath_time * 2.9) * 0.0026,
		0.0
	) * breath_scale
	var breath_rot := Vector3(
		cos(_breath_time * 2.9) * 0.004,
		sin(_breath_time * 1.45) * 0.003,
		sin(_breath_time * 1.45 + 0.6) * 0.006
	) * breath_scale
	var tighten := lerpf(1.0, ads_sway_scale, _ads)
	var yaw := _sway_yaw * tighten
	var pitch := _sway_pitch * tighten
	aim_pivot.rotation = Vector3(pitch, yaw, -yaw * 0.45) + breath_rot
	aim_pivot.position = Vector3(-yaw * 0.14, pitch * 0.08, 0.0) + breath_pos


func _fire() -> void:
	if _cooldown > 0.0:
		return
	if not GameManager.try_fire():
		if not GameManager.reloading and GameManager.ammo <= 0:
			_cooldown = 0.12
		return
	_cooldown = fire_cooldown
	_play_fire_sound()
	_play_recoil()
	_play_muzzle_flash()
	_punch_camera()
	var hit := _cast()
	if hit.is_empty():
		GameManager.reset_combo()
		_handle_surface_miss()
		return
	var target := hit["collider"] as Target3D
	var hit_pos: Vector3 = hit.get("position", target.global_position if target else Vector3.ZERO)
	if target and target.take_hit(false, hit_pos):
		GameManager.notify_hit()
	else:
		GameManager.reset_combo()
		_handle_surface_miss()


func _start_reload() -> void:
	if not GameManager.start_reload():
		return
	_play_reload_sound()
	_stop_recoil()
	if _reload_tween != null and _reload_tween.is_valid():
		_reload_tween.kill()
	var tilt_rot := Vector3(deg_to_rad(14.0), deg_to_rad(6.0), deg_to_rad(-22.0))
	var tilt_pos := Vector3(-0.022, -0.018, 0.025)
	_reload_tween = create_tween()
	_reload_tween.tween_property(recoil_pivot, "rotation", tilt_rot, 0.13).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	_reload_tween.parallel().tween_property(recoil_pivot, "position", tilt_pos, 0.13).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	_reload_tween.tween_property(recoil_pivot, "rotation:x", deg_to_rad(17.5), 0.08).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	_reload_tween.parallel().tween_property(recoil_pivot, "position:z", 0.041, 0.08).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	_reload_tween.tween_interval(0.15)
	_reload_tween.tween_property(recoil_pivot, "rotation:x", deg_to_rad(13.5), 0.13).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN)
	_reload_tween.parallel().tween_property(recoil_pivot, "position:z", 0.021, 0.13).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN)
	_reload_tween.tween_property(recoil_pivot, "rotation", Vector3.ZERO, 0.29).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN_OUT)
	_reload_tween.parallel().tween_property(recoil_pivot, "position", Vector3.ZERO, 0.29).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN_OUT)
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
	_pump_tween.tween_interval(0.06)
	_pump_tween.tween_property(_hand_pivot, "position", pulled, 0.12).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	_pump_tween.tween_interval(0.18)
	_pump_tween.tween_property(_hand_pivot, "position", _hand_rest, 0.14).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN)


func _complete_reload() -> void:
	recoil_pivot.position = Vector3.ZERO
	recoil_pivot.rotation = Vector3.ZERO
	if _pump_tween != null and _pump_tween.is_valid():
		_pump_tween.kill()
	if _hand_pivot:
		_hand_pivot.position = _hand_rest
	_sleeve_wrist = _wrist_point()
	_rebuild_sleeve_meshes(_sleeve_wrist)
	GameManager.finish_reload()


func _on_round_state_changed(new_state: GameManager.RoundState) -> void:
	if new_state == GameManager.RoundState.ROUND_OVER:
		_reset_weapon_action()


func _on_round_restarted() -> void:
	_reset_weapon_action()


func _reset_weapon_action() -> void:
	_cooldown = 0.0
	if _reload_tween != null and _reload_tween.is_valid():
		_reload_tween.kill()
	if _pump_tween != null and _pump_tween.is_valid():
		_pump_tween.kill()
	if _flash_tween != null and _flash_tween.is_valid():
		_flash_tween.kill()
	_stop_recoil()
	if _muzzle_flash:
		_muzzle_flash.hide()
	if _hand_pivot:
		_hand_pivot.position = _hand_rest
	_sleeve_wrist = _wrist_point()
	_rebuild_sleeve_meshes(_sleeve_wrist)


func _update_sleeve(delta: float) -> void:
	var target := _wrist_point()
	var blend := 1.0 - exp(-_SLEEVE_FOLLOW * delta)
	_sleeve_wrist = _sleeve_wrist.lerp(target, blend)
	var lag := _sleeve_wrist - target
	if lag.length() > _CUFF_LAG_LIMIT:
		_sleeve_wrist = target + lag.normalized() * _CUFF_LAG_LIMIT
	if (_sleeve_wrist - _last_built_wrist).length_squared() > 0.00000001:
		_rebuild_sleeve_meshes(_sleeve_wrist)


func _wrist_point() -> Vector3:
	if _hand_pivot == null:
		return _SHOULDER
	return _hand_pivot.position + _wrist_local


func _solve_elbow(shoulder: Vector3, wrist: Vector3) -> Vector3:
	var span := wrist - shoulder
	var dist := span.length()
	if dist < 0.001:
		return shoulder + Vector3(-0.1, -0.1, -0.1)
	var clamped := clampf(dist, absf(_UPPER_ARM_LEN - _FOREARM_LEN) + 0.01, (_UPPER_ARM_LEN + _FOREARM_LEN) * 0.992)
	var dir := span / dist
	var reach := (_UPPER_ARM_LEN * _UPPER_ARM_LEN - _FOREARM_LEN * _FOREARM_LEN + clamped * clamped) / (2.0 * clamped)
	var height := sqrt(maxf(0.0, _UPPER_ARM_LEN * _UPPER_ARM_LEN - reach * reach))
	var pole := _ELBOW_POLE.normalized()
	var ortho := pole - dir * pole.dot(dir)
	if ortho.length_squared() < 0.0001:
		ortho = dir.cross(Vector3.UP)
	ortho = ortho.normalized()
	return shoulder + dir * reach + ortho * height


func _rebuild_sleeve_meshes(cuff_pos: Vector3) -> void:
	if _sleeve == null:
		return
	_last_built_wrist = cuff_pos
	_sleeve.position = Vector3.ZERO
	_sleeve.basis = Basis.IDENTITY
	_sleeve.scale = Vector3.ONE
	var elbow := _solve_elbow(_SHOULDER, cuff_pos)

	var sleeve_ts := PackedFloat32Array([0.0, 0.14, 0.28, 0.40, 0.50, 0.60, 0.72, 0.82, 0.90, 0.95, 1.0])
	var sleeve_rx := PackedFloat32Array([0.064, 0.061, 0.058, 0.055, 0.058, 0.050, 0.044, 0.038, 0.034, 0.039, 0.037])
	var sleeve_ry := PackedFloat32Array([0.056, 0.053, 0.051, 0.049, 0.050, 0.043, 0.038, 0.033, 0.029, 0.034, 0.032])
	var sleeve_pts := _sample_bezier(_SHOULDER, elbow, cuff_pos, sleeve_ts)
	_sleeve.mesh = _tube_along_chain(sleeve_pts, sleeve_rx, sleeve_ry, 8, true, true)

	if _cuff_trim:
		var trim_ts := PackedFloat32Array([0.90, 0.935, 0.985, 1.01])
		var trim_rx := PackedFloat32Array([0.037, 0.042, 0.041, 0.033])
		var trim_ry := PackedFloat32Array([0.032, 0.037, 0.036, 0.028])
		var trim_pts := _sample_bezier(_SHOULDER, elbow, cuff_pos, trim_ts)
		_cuff_trim.mesh = _tube_along_chain(trim_pts, trim_rx, trim_ry, 8, true, true)

	if _cuff_recess:
		var recess_ts := PackedFloat32Array([0.94, 1.00])
		var recess_rx := PackedFloat32Array([0.022, 0.031])
		var recess_ry := PackedFloat32Array([0.018, 0.026])
		var recess_pts := _sample_bezier(_SHOULDER, elbow, cuff_pos, recess_ts)
		_cuff_recess.mesh = _tube_along_chain(recess_pts, recess_rx, recess_ry, 8, true, false)


func _sample_bezier(p0: Vector3, p1: Vector3, p2: Vector3, ts: PackedFloat32Array) -> PackedVector3Array:
	var pts := PackedVector3Array()
	for t in ts:
		var it := 1.0 - t
		pts.append(p0 * (it * it) + p1 * (2.0 * it * t) + p2 * (t * t))
	return pts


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


func _mesh_aabb_in_recoil(mesh_node: MeshInstance3D) -> AABB:
	var local := mesh_node.mesh.get_aabb()
	var xform := recoil_pivot.global_transform.affine_inverse() * mesh_node.global_transform
	var p := local.position
	var s := local.size
	var result := AABB(xform * p, Vector3.ZERO)
	for i in range(1, 8):
		var corner := Vector3(
			p.x + (s.x if (i & 1) != 0 else 0.0),
			p.y + (s.y if (i & 2) != 0 else 0.0),
			p.z + (s.z if (i & 4) != 0 else 0.0)
		)
		result = result.expand(xform * corner)
	return result


func _notch_local() -> Vector3:
	var aabb_l := _mesh_aabb_in_recoil(_ear_l as MeshInstance3D)
	var aabb_r := _mesh_aabb_in_recoil(_ear_r as MeshInstance3D)
	var min_y := minf(aabb_l.position.y, aabb_r.position.y)
	var max_y := maxf(aabb_l.end.y, aabb_r.end.y)
	return Vector3(
		(aabb_l.get_center().x + aabb_r.get_center().x) * 0.5,
		lerpf(min_y, max_y, 0.84),
		(aabb_l.get_center().z + aabb_r.get_center().z) * 0.5
	)


func _bead_top_local() -> Vector3:
	var aabb := _mesh_aabb_in_recoil(_bead)
	return Vector3(aabb.get_center().x, aabb.end.y, aabb.get_center().z)


func _build_support_arm() -> void:
	if _hand_pivot == null or _sleeve == null or _support_arm == null:
		return
	_hand_pivot.position = Vector3(0.0, -0.024, -0.264)
	_hand_rest = _hand_pivot.position
	_wrist_local = Vector3(-0.068, -0.030, 0.048)

	for child in _hand_pivot.get_children():
		child.free()
	for extra_name in ["CuffTrim", "CuffRecess"]:
		var existing := _support_arm.get_node_or_null(extra_name)
		if existing:
			existing.free()

	var sleeve_mat := _flat_mat(Color.html("#25292e"), 0.9, 0.0)
	var cuff_trim_mat := _flat_mat(Color.html("#1c2024"), 0.88, 0.0)
	var cuff_inner_mat := _flat_mat(Color.html("#0e1013"), 0.95, 0.0)
	var skin_mat := _flat_mat(Color.html("#e5b899"), 0.85, 0.0)
	var glove_mat := _flat_mat(Color.html("#1e2125"), 0.82, 0.0)
	var glove_trim_mat := _flat_mat(Color.html("#16181c"), 0.72, 0.05)
	var buckle_mat := _flat_mat(Color.html("#2b3038"), 0.45, 0.55)

	_sleeve.material_override = sleeve_mat
	_sleeve.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_cuff_trim = _make_mesh_node(_support_arm, "CuffTrim", cuff_trim_mat)
	_cuff_recess = _make_mesh_node(_support_arm, "CuffRecess", cuff_inner_mat)

	# Pronated wrist emerging cleanly from inside the dark cuff into the glove heel.
	var wrist_pts := PackedVector3Array([
		Vector3(-0.080, -0.035, 0.055),
		Vector3(-0.052, -0.028, 0.037),
		Vector3(-0.030, -0.021, 0.022),
	])
	_add_tube(_hand_pivot, "Wrist", wrist_pts, PackedFloat32Array([0.023, 0.021, 0.023]), PackedFloat32Array([0.018, 0.016, 0.017]), 8, skin_mat)

	# Tactical wrist strap & buckle on outer-left wrist/palm seam.
	var strap_pts := PackedVector3Array([
		Vector3(-0.041, -0.025, 0.030),
		Vector3(-0.035, -0.0225, 0.0255),
		Vector3(-0.028, -0.020, 0.021),
	])
	_add_tube(_hand_pivot, "WristStrap", strap_pts, PackedFloat32Array([0.025, 0.026, 0.025]), PackedFloat32Array([0.019, 0.020, 0.019]), 8, glove_trim_mat)
	var tab := _make_mesh_node(_hand_pivot, "StrapTab", buckle_mat)
	tab.mesh = _box_prism_mesh(Vector3(0.005, 0.011, 0.016))
	tab.position = Vector3(-0.046, -0.012, 0.028)
	tab.rotation_degrees = Vector3(12.0, -28.0, 18.0)

	# Cupped low-poly palm/dorsal glove body + thumb-muscle thenar pad + knuckle armor.
	var palm_node := _make_mesh_node(_hand_pivot, "PalmShell", glove_mat)
	palm_node.mesh = _build_palm_shell()

	var thenar_pts := PackedVector3Array([
		Vector3(-0.028, -0.018, 0.026),
		Vector3(-0.0275, -0.009, 0.016),
		Vector3(-0.027, -0.002, 0.006),
	])
	_add_tube(_hand_pivot, "ThenarPad", thenar_pts, PackedFloat32Array([0.013, 0.0125, 0.011]), PackedFloat32Array([0.011, 0.0105, 0.0095]), 6, glove_mat)

	_build_knuckle_guard(glove_trim_mat)
	_build_fingers(glove_mat, skin_mat)
	_build_thumb(glove_mat, skin_mat)


func _build_palm_shell() -> ArrayMesh:
	# 8-vertex CCW loop in XY so lofting along -Z keeps all facets and endcaps outward.
	var base := [
		Vector2(-0.005, -0.031),
		Vector2(0.006, -0.027),
		Vector2(0.006, -0.020),
		Vector2(-0.014, -0.0185),
		Vector2(-0.0195, -0.005),
		Vector2(-0.030, -0.004),
		Vector2(-0.036, -0.015),
		Vector2(-0.029, -0.028),
	]
	var anchor := Vector2(-0.016, -0.021)
	var slices := [
		{ "z": 0.032, "sx": 0.72, "sy": 0.72, "ox": -0.012, "oy": -0.002 },
		{ "z": 0.016, "sx": 0.98, "sy": 0.98, "ox": -0.002, "oy": -0.001 },
		{ "z": -0.010, "sx": 1.02, "sy": 1.00, "ox": 0.0, "oy": 0.0 },
		{ "z": -0.034, "sx": 0.90, "sy": 0.88, "ox": 0.003, "oy": -0.002 },
	]
	var rings: Array = []
	for s in slices:
		var ring := PackedVector3Array()
		for pt in base:
			var d: Vector2 = pt - anchor
			ring.append(Vector3(anchor.x + d.x * s["sx"] + s["ox"], anchor.y + d.y * s["sy"] + s["oy"], s["z"]))
		rings.append(ring)
	return _mesh_from_rings(rings, true, true)


func _build_knuckle_guard(mat: Material) -> void:
	var bar_pts := PackedVector3Array([
		Vector3(-0.006, -0.0265, 0.024),
		Vector3(-0.005, -0.0265, 0.007),
		Vector3(-0.005, -0.0265, -0.010),
		Vector3(-0.005, -0.0265, -0.027),
	])
	_add_tube(_hand_pivot, "KnuckleRidge", bar_pts, PackedFloat32Array([0.0055, 0.0065, 0.0068, 0.0060]), PackedFloat32Array([0.0042, 0.0048, 0.0050, 0.0044]), 6, mat)
	var zs := PackedFloat32Array([-0.027, -0.010, 0.007, 0.023])
	var sizes := PackedFloat32Array([0.0085, 0.0090, 0.0082, 0.0072])
	for i in zs.size():
		var kn := _make_mesh_node(_hand_pivot, "Knuckle%d" % i, mat)
		kn.mesh = _box_prism_mesh(Vector3(sizes[i] * 1.15, sizes[i] * 0.65, sizes[i] * 1.1))
		kn.position = Vector3(-0.002, -0.0265, zs[i])


func _build_fingers(glove: Material, skin: Material) -> void:
	var names := PackedStringArray(["Index", "Middle", "Ring", "Pinky"])
	var z0 := PackedFloat32Array([-0.027, -0.010, 0.007, 0.023])
	var zm := PackedFloat32Array([-0.029, -0.010, 0.007, 0.024])
	var zt := PackedFloat32Array([-0.031, -0.011, 0.007, 0.025])
	var r0 := PackedFloat32Array([0.0072, 0.0074, 0.0069, 0.0061])
	var rt := PackedFloat32Array([0.0054, 0.0056, 0.0052, 0.0046])
	var reach := PackedFloat32Array([0.0020, 0.0040, 0.0010, -0.0035])

	for i in names.size():
		var p0 := Vector3(-0.002, -0.0245, z0[i])
		var p1 := Vector3(0.0155, -0.0220, z0[i])
		var p2 := Vector3(0.0242, -0.0090, zm[i])
		var p3 := Vector3(0.0234, 0.0045 + reach[i], zt[i])
		var band_end := p1.lerp(p2, 0.18)

		var band_pts := PackedVector3Array([p0, p1, band_end])
		var band_r := PackedFloat32Array([r0[i] + 0.0008, r0[i] * 0.96 + 0.0008, r0[i] * 0.94 + 0.0009])
		_add_tube(_hand_pivot, names[i] + "GloveBand", band_pts, band_r, band_r, 6, glove)

		var tip_cap := p3 + Vector3(-0.0015, 0.0018, 0.0)
		var skin_pts := PackedVector3Array([p1, p2, p3, tip_cap])
		var skin_rx := PackedFloat32Array([r0[i] * 0.88, r0[i] * 0.80, rt[i], rt[i] * 0.45])
		var skin_ry := PackedFloat32Array([r0[i] * 0.86, r0[i] * 0.78, rt[i] * 0.95, rt[i] * 0.42])
		_add_tube(_hand_pivot, names[i] + "Skin", skin_pts, skin_rx, skin_ry, 6, skin)


func _build_thumb(glove: Material, skin: Material) -> void:
	var t0 := Vector3(-0.0285, -0.010, 0.024)
	var t1 := Vector3(-0.0270, 0.003, 0.002)
	var t2 := Vector3(-0.0258, 0.011, -0.022)
	var t3 := Vector3(-0.0244, 0.013, -0.047)
	var band_end := t1.lerp(t2, 0.15)

	var band_pts := PackedVector3Array([t0, t1, band_end])
	var band_r := PackedFloat32Array([0.0112, 0.0098, 0.0096])
	_add_tube(_hand_pivot, "ThumbBand", band_pts, band_r, band_r, 6, glove)

	var tip_cap := t3 + Vector3(0.0006, -0.0006, -0.005)
	var skin_pts := PackedVector3Array([t1, t2, t3, tip_cap])
	var skin_rx := PackedFloat32Array([0.0086, 0.0076, 0.0062, 0.0030])
	var skin_ry := PackedFloat32Array([0.0082, 0.0072, 0.0058, 0.0028])
	_add_tube(_hand_pivot, "ThumbSkin", skin_pts, skin_rx, skin_ry, 6, skin)


func _flat_mat(color: Color, roughness: float, metallic: float) -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.albedo_color = color
	mat.roughness = roughness
	mat.metallic = metallic
	return mat


func _make_mesh_node(parent: Node3D, node_name: String, mat: Material) -> MeshInstance3D:
	var node := MeshInstance3D.new()
	node.name = node_name
	node.material_override = mat
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(node)
	return node


func _add_tube(parent: Node3D, node_name: String, points: PackedVector3Array, radii_x: PackedFloat32Array, radii_y: PackedFloat32Array, sides: int, mat: Material) -> void:
	var node := _make_mesh_node(parent, node_name, mat)
	node.mesh = _tube_along_chain(points, radii_x, radii_y, sides, true, true)


func _tube_along_chain(points: PackedVector3Array, radii_x: PackedFloat32Array, radii_y: PackedFloat32Array, sides: int, cap_start: bool, cap_end: bool) -> ArrayMesh:
	var n := points.size()
	if n < 2:
		return ArrayMesh.new()
	var tangents := PackedVector3Array()
	for i in n:
		var t: Vector3
		if i == 0:
			t = points[1] - points[0]
		elif i == n - 1:
			t = points[n - 1] - points[n - 2]
		else:
			t = (points[i + 1] - points[i]).normalized() + (points[i] - points[i - 1]).normalized()
		if t.length_squared() < 0.000001:
			t = Vector3.FORWARD
		tangents.append(t.normalized())

	# Parallel-transport (Bishop) frames prevent twist along curved limbs and fingers.
	var y := tangents[0]
	var ref := Vector3.UP if absf(y.dot(Vector3.UP)) < 0.92 else Vector3.RIGHT
	var x := ref.cross(y).normalized()
	var z := x.cross(y).normalized()
	var rings: Array = []
	for i in n:
		if i > 0:
			var prev_y := tangents[i - 1]
			y = tangents[i]
			var axis := prev_y.cross(y)
			if axis.length_squared() > 0.00000001:
				var angle := atan2(axis.length(), prev_y.dot(y))
				var rot := Basis(axis.normalized(), angle)
				x = (rot * x).normalized()
			x = (x - y * x.dot(y)).normalized()
			z = x.cross(y).normalized()
		rings.append(_oriented_ring(points[i], x, z, radii_x[i], radii_y[i], sides))
	return _mesh_from_rings(rings, cap_start, cap_end)


func _box_prism_mesh(size: Vector3) -> ArrayMesh:
	var hx := size.x * 0.5
	var hy := size.y * 0.5
	var hz := size.z * 0.5
	var rings: Array = []
	for y in [-hy, hy]:
		var ring := PackedVector3Array([
			Vector3(hx, y, hz),
			Vector3(-hx, y, hz),
			Vector3(-hx, y, -hz),
			Vector3(hx, y, -hz),
		])
		rings.append(ring)
	return _mesh_from_rings(rings, true, true)


func _oriented_ring(center: Vector3, x: Vector3, z: Vector3, rx: float, rz: float, sides: int) -> PackedVector3Array:
	var ring := PackedVector3Array()
	var phase := PI / float(sides)
	for i in sides:
		var angle := TAU * float(i) / float(sides) + phase
		ring.append(center + x * (cos(angle) * rx) + z * (sin(angle) * rz))
	return ring


func _mesh_from_rings(rings: Array, cap_start: bool = true, cap_end: bool = true) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	if rings.is_empty() or (rings[0] as PackedVector3Array).size() < 3:
		return st.commit()
	var count := (rings[0] as PackedVector3Array).size()
	for r in range(rings.size() - 1):
		var a := rings[r] as PackedVector3Array
		var b := rings[r + 1] as PackedVector3Array
		for i in count:
			var j := (i + 1) % count
			_add_face(st, a[i], a[j], b[j])
			_add_face(st, a[i], b[j], b[i])
	if cap_start:
		_add_cap(st, rings[0] as PackedVector3Array, true)
	if cap_end:
		_add_cap(st, rings[rings.size() - 1] as PackedVector3Array, false)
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
	var normal := (c - a).cross(b - a)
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
	var kick_z := lerpf(0.072, 0.032, _ads)
	var kick_y := lerpf(-0.008, -0.007, _ads)
	var kick_pitch := deg_to_rad(lerpf(10.5, 5.8, _ads))
	var kick_roll := deg_to_rad(randf_range(-1.0, 1.0) * lerpf(2.8, 1.4, _ads))
	_recoil_tween = create_tween()
	_recoil_tween.tween_property(recoil_pivot, "position", Vector3(0.0, kick_y, kick_z), 0.042).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	_recoil_tween.parallel().tween_property(recoil_pivot, "rotation:x", kick_pitch, 0.042).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	_recoil_tween.parallel().tween_property(recoil_pivot, "rotation:z", kick_roll, 0.042).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	_recoil_tween.tween_interval(0.018)
	_recoil_tween.tween_property(recoil_pivot, "position", Vector3.ZERO, 0.22).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	_recoil_tween.parallel().tween_property(recoil_pivot, "rotation", Vector3.ZERO, 0.22).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)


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
	var start := origin + normal * 0.2
	var query := PhysicsRayQueryParameters3D.create(start, origin + normal * max_range)
	query.collision_mask = GameManager.TARGET_LAYER
	query.collide_with_areas = true
	query.collide_with_bodies = true
	query.hit_from_inside = true
	return _camera.get_world_3d().direct_space_state.intersect_ray(query)


func _ray_origin() -> Vector3:
	return _camera.global_position


func _ray_normal() -> Vector3:
	return -_camera.global_transform.basis.z


func _cast_surface() -> Dictionary:
	if _camera == null:
		return {}
	var origin := _ray_origin()
	var normal := _ray_normal()
	var query := PhysicsRayQueryParameters3D.create(origin, origin + normal * max_range)
	query.collision_mask = 1
	query.collide_with_areas = false
	query.collide_with_bodies = true
	return _camera.get_world_3d().direct_space_state.intersect_ray(query)


func _handle_surface_miss() -> void:
	var hit := _cast_surface()
	if hit.is_empty():
		return
	var pos: Vector3 = hit["position"]
	var normal: Vector3 = hit.get("normal", Vector3.UP)
	var collider: Object = hit.get("collider", null)
	var is_water := (collider is Node) and ((collider as Node).is_in_group("pond_water") or (collider as Node).name == "PondWaterBody")
	if is_water:
		_spawn_water_splash(pos)
	else:
		_spawn_dirt_puff(pos, normal)


func _spawn_water_splash(impact_pos: Vector3) -> void:
	_ensure_impact_resources()
	var container: Node = get_tree().current_scene
	if container == null:
		container = get_tree().root
	if container == null:
		return

	var particles := GPUParticles3D.new()
	particles.amount = 22
	particles.lifetime = 0.62
	particles.one_shot = true
	particles.explosiveness = 0.92
	particles.randomness = 0.28
	particles.visibility_aabb = AABB(Vector3(-4.0, -2.0, -4.0), Vector3(8.0, 8.0, 8.0))
	particles.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	particles.process_material = _splash_process_mat
	particles.draw_pass_1 = _splash_mesh
	container.add_child(particles)
	particles.global_position = impact_pos + Vector3(0.0, 0.04, 0.0)
	particles.emitting = true
	particles.restart()
	get_tree().create_timer(0.95, false).timeout.connect(particles.queue_free)

	for i in 2:
		var ring := MeshInstance3D.new()
		ring.mesh = _foam_ring_mesh
		ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		ring.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
		ring.material_override = _foam_ring_mat
		ring.transparency = 0.0 if i == 0 else 0.25
		container.add_child(ring)
		ring.global_position = impact_pos + Vector3(0.0, 0.025 + float(i) * 0.004, 0.0)
		var start_s := 0.25 if i == 0 else 0.18
		var end_s := 2.45 if i == 0 else 1.85
		ring.scale = Vector3(start_s, 0.14, start_s)
		var tween := ring.create_tween()
		if i > 0:
			tween.tween_interval(0.09)
		tween.tween_property(ring, "scale", Vector3(end_s, 0.12, end_s), 0.48).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
		tween.parallel().tween_property(ring, "transparency", 1.0, 0.48).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
		tween.tween_callback(ring.queue_free)


func _spawn_dirt_puff(impact_pos: Vector3, hit_normal: Vector3) -> void:
	_ensure_impact_resources()
	var container: Node = get_tree().current_scene
	if container == null:
		container = get_tree().root
	if container == null:
		return

	var up_dir := hit_normal.normalized() if hit_normal.length_squared() > 0.001 else Vector3.UP
	var particles := GPUParticles3D.new()
	particles.amount = 16
	particles.lifetime = 0.55
	particles.one_shot = true
	particles.explosiveness = 0.94
	particles.randomness = 0.25
	particles.visibility_aabb = AABB(Vector3(-4.0, -2.0, -4.0), Vector3(8.0, 6.0, 8.0))
	particles.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	particles.process_material = _dirt_process_mat
	particles.draw_pass_1 = _dirt_mesh
	container.add_child(particles)
	particles.global_position = impact_pos + up_dir * 0.05
	particles.emitting = true
	particles.restart()
	get_tree().create_timer(0.85, false).timeout.connect(particles.queue_free)

	var puff := MeshInstance3D.new()
	puff.mesh = _dust_puff_mesh
	puff.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	puff.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
	puff.material_override = _dust_puff_mat
	puff.transparency = 0.0
	container.add_child(puff)
	puff.global_position = impact_pos + up_dir * 0.08
	puff.scale = Vector3.ONE * 0.24
	var tween := puff.create_tween()
	tween.tween_property(puff, "scale", Vector3.ONE * 0.95, 0.38).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	tween.parallel().tween_property(puff, "global_position", impact_pos + up_dir * 0.48, 0.38).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	tween.parallel().tween_property(puff, "transparency", 1.0, 0.38).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	tween.tween_callback(puff.queue_free)


static func _ensure_impact_resources() -> void:
	if _splash_mesh != null:
		return

	var splash_mat := StandardMaterial3D.new()
	splash_mat.vertex_color_use_as_albedo = true
	splash_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	splash_mat.roughness = 0.25
	var s_mesh := BoxMesh.new()
	s_mesh.size = Vector3(0.085, 0.14, 0.085)
	s_mesh.material = splash_mat
	_splash_mesh = s_mesh

	var splash_colors := Gradient.new()
	splash_colors.offsets = PackedFloat32Array([0.0, 0.55, 1.0])
	splash_colors.colors = PackedColorArray([
		Color(0.95, 0.99, 1.0, 1.0),
		Color(0.62, 0.88, 0.96, 1.0),
		Color(0.45, 0.78, 0.90, 1.0),
	])
	var splash_ramp := GradientTexture1D.new()
	splash_ramp.gradient = splash_colors

	var fade_grad := Gradient.new()
	fade_grad.offsets = PackedFloat32Array([0.0, 0.65, 1.0])
	fade_grad.colors = PackedColorArray([
		Color(1.0, 1.0, 1.0, 1.0),
		Color(1.0, 1.0, 1.0, 0.9),
		Color(1.0, 1.0, 1.0, 0.0),
	])
	var fade_tex := GradientTexture1D.new()
	fade_tex.gradient = fade_grad

	var spm := ParticleProcessMaterial.new()
	spm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_SPHERE
	spm.emission_sphere_radius = 0.16
	spm.direction = Vector3(0.0, 1.0, 0.0)
	spm.spread = 36.0
	spm.initial_velocity_min = 4.2
	spm.initial_velocity_max = 8.4
	spm.gravity = Vector3(0.0, -14.5, 0.0)
	spm.scale_min = 0.7
	spm.scale_max = 1.35
	spm.color_initial_ramp = splash_ramp
	spm.color_ramp = fade_tex
	_splash_process_mat = spm

	var torus := TorusMesh.new()
	torus.inner_radius = 0.24
	torus.outer_radius = 0.34
	torus.rings = 14
	torus.ring_segments = 4
	_foam_ring_mesh = torus

	var ring_mat := StandardMaterial3D.new()
	ring_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	ring_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	ring_mat.albedo_color = Color(0.95, 0.985, 1.0, 0.86)
	_foam_ring_mat = ring_mat

	var dirt_mat := StandardMaterial3D.new()
	dirt_mat.vertex_color_use_as_albedo = true
	dirt_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	dirt_mat.roughness = 0.96
	var d_mesh := BoxMesh.new()
	d_mesh.size = Vector3(0.09, 0.08, 0.09)
	d_mesh.material = dirt_mat
	_dirt_mesh = d_mesh

	var dirt_colors := Gradient.new()
	dirt_colors.interpolation_mode = Gradient.GRADIENT_INTERPOLATE_CONSTANT
	dirt_colors.offsets = PackedFloat32Array([0.0, 0.45, 0.78])
	dirt_colors.colors = PackedColorArray([
		Color(0.42, 0.31, 0.20, 1.0),
		Color(0.56, 0.45, 0.30, 1.0),
		Color(0.28, 0.46, 0.18, 1.0),
	])
	var dirt_ramp := GradientTexture1D.new()
	dirt_ramp.gradient = dirt_colors

	var dpm := ParticleProcessMaterial.new()
	dpm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_SPHERE
	dpm.emission_sphere_radius = 0.14
	dpm.direction = Vector3(0.0, 1.0, 0.0)
	dpm.spread = 46.0
	dpm.initial_velocity_min = 2.8
	dpm.initial_velocity_max = 5.8
	dpm.gravity = Vector3(0.0, -13.0, 0.0)
	dpm.angular_velocity_min = -260.0
	dpm.angular_velocity_max = 260.0
	dpm.scale_min = 0.65
	dpm.scale_max = 1.35
	dpm.color_initial_ramp = dirt_ramp
	dpm.color_ramp = fade_tex
	_dirt_process_mat = dpm

	var puff := SphereMesh.new()
	puff.radius = 0.26
	puff.height = 0.52
	puff.radial_segments = 6
	puff.rings = 4
	_dust_puff_mesh = puff

	var pmat := StandardMaterial3D.new()
	pmat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	pmat.roughness = 1.0
	pmat.specular_mode = BaseMaterial3D.SPECULAR_DISABLED
	pmat.albedo_color = Color(0.62, 0.56, 0.44, 0.48)
	_dust_puff_mat = pmat


static func add_prewarm_nodes(parent: Node3D) -> void:
	_ensure_impact_resources()

	var splash_p := GPUParticles3D.new()
	splash_p.amount = 1
	splash_p.lifetime = 0.08
	splash_p.one_shot = true
	splash_p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	splash_p.process_material = _splash_process_mat
	splash_p.draw_pass_1 = _splash_mesh
	parent.add_child(splash_p)
	splash_p.emitting = true
	splash_p.restart()

	var dirt_p := GPUParticles3D.new()
	dirt_p.amount = 1
	dirt_p.lifetime = 0.08
	dirt_p.one_shot = true
	dirt_p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	dirt_p.process_material = _dirt_process_mat
	dirt_p.draw_pass_1 = _dirt_mesh
	parent.add_child(dirt_p)
	dirt_p.emitting = true
	dirt_p.restart()

	var ring_m := MeshInstance3D.new()
	ring_m.mesh = _foam_ring_mesh
	ring_m.material_override = _foam_ring_mat
	ring_m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(ring_m)

	var puff_m := MeshInstance3D.new()
	puff_m.mesh = _dust_puff_mesh
	puff_m.material_override = _dust_puff_mat
	puff_m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(puff_m)


func prewarm_vfx(parent: Node3D) -> void:
	add_prewarm_nodes(parent)
