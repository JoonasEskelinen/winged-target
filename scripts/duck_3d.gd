class_name Duck3D
extends Target3D
## Crosses its lane, climbing, diving, and weaving in depth. On hit, drops with gravity and spin.

const FALL_GRAVITY: float = 17.0
const DESPAWN_Y: float = -10.0
const _CAMERA_Z := -9.5
const _FAR_Z := -42.0
const _FOREST_Z := -24.0

@export_group("Flight")
## Primary climb and dive distance, in meters.
@export_range(0.0, 8.0, 0.05) var vertical_amplitude: float = 2.8
## Speed of the primary altitude wave, and how fast the slower altitude shift catches up.
@export_range(0.15, 4.0, 0.05) var vertical_speed: float = 1.2
## How far the duck drifts forward and back from its lane, in meters.
@export_range(0.0, 8.0, 0.05) var depth_weave_amplitude: float = 2.75
## Speed of the depth weave.
@export_range(0.05, 3.0, 0.05) var depth_weave_speed: float = 0.42

@export_group("Swoop")
## Chance that a spawned duck peels off its lane and dives at the camera.
@export_range(0.0, 1.0, 0.01) var swoop_chance: float = 0.3
## Dive speed toward the camera, in meters per second.
@export_range(8.0, 28.0, 0.5) var swoop_speed: float = 16.0
## Lane points are multiplied by this when the duck is shot during a swoop.
@export_range(1.0, 5.0, 0.1) var swoop_score_multiplier: float = 2.0
## Extra yaw on the child model so its beak matches the flight direction. 0 keeps the scene alignment.
@export_range(-180.0, 180.0, 1.0) var model_yaw_offset_deg: float = 0.0

const _TELEGRAPH_TIME := 0.35
const _PULLUP_Z := -4.0
## Authored model faces +X in Visual space. looking_at aims -Z, so yaw the basis by this much.
const _BEAK_TO_LOOK_YAW := PI * 0.5

@onready var _visual: Node3D = $Visual
@onready var _model: Node3D = $Visual/Model

static var _feather_mesh: BoxMesh
static var _feather_process_mat: ParticleProcessMaterial

var _speed: float = 8.0
var _base_y: float = 2.0
var _time: float = 0.0
var _facing_yaw: float = 0.0
var _wave_phase: float = 0.0
var _weave_phase: float = 0.0
var _alt_current: float = 0.0
var _alt_goal: float = 0.0
var _alt_timer: float = 0.6
var _intro: float = 0.0
var _velocity: Vector3 = Vector3.ZERO
var _spin: Vector3 = Vector3.ZERO
var _swoop_armed: bool = false
var _swoop_stage: int = 0
var _stage_time: float = 0.0
var _swoop_target: Vector3 = Vector3(0.0, 1.6, -2.5)
var _swoop_vel: Vector3 = Vector3.ZERO
var _swoop_start_y: float = 8.0
var _swoop_start_z: float = -20.0
var _flyby_shaken: bool = false


func _ready() -> void:
	super._ready()
	add_to_group("ducks")
	_enable_vertex_colors()
	if _model:
		_model.rotate_y(deg_to_rad(model_yaw_offset_deg))


func setup(start: Vector3, travel_direction: float, lane: float) -> void:
	super.setup(start, travel_direction, lane)
	_base_y = start.y
	_time = 0.0
	_intro = 0.0
	_wave_phase = randf() * TAU
	_weave_phase = randf() * TAU
	_alt_current = 0.0
	_alt_goal = randf_range(-1.0, 1.0)
	_alt_timer = randf_range(1.4, 2.6)
	_speed = crossing_speed(randf_range(0.82, 1.05))
	_facing_yaw = PI if travel_direction < 0.0 else 0.0
	_visual.rotation = Vector3(0.0, _facing_yaw, 0.0)
	_arm_swoop(start)


func take_hit(from_blast: bool = false, hit_position: Vector3 = Vector3.INF) -> bool:
	if dead:
		return false
	disable_hit_detection()
	var impact_pos := hit_position if hit_position.is_finite() else global_position
	var points := points_value()
	var is_dive := _swoop_stage > 0
	if is_dive:
		points = int(round(float(points) * swoop_score_multiplier))
	var bonus := 50 if from_blast else 0
	var tag := "BOOM!" if from_blast else ("DIVE!" if is_dive else "")
	var color := Color(1.0, 0.56, 0.22) if from_blast else (Color(1.0, 0.84, 0.30) if is_dive else Color(1.0, 0.96, 0.82))
	GameManager.register_kill(points + bonus, impact_pos, tag, color)
	_spawn_feathers(impact_pos, from_blast)
	AudioManager.play_duck_hit(from_blast)
	_velocity = Vector3(direction * 1.1, 2.2, 0.0)
	var spin_z := randf_range(8.0, 14.0)
	if randf() < 0.5:
		spin_z = -spin_z
	_spin = Vector3(randf_range(-3.0, 3.0), randf_range(-2.0, 2.0), spin_z)
	_darken()
	return true


func _physics_process(delta: float) -> void:
	if dead:
		_fall(delta)
	elif _swoop_stage > 0:
		_fly_swoop(delta)
	else:
		_fly(delta)
		if _swoop_armed and _in_swoop_window():
			_begin_telegraph()


func _fly(delta: float) -> void:
	_time += delta
	_intro = minf(_intro + delta / 0.7, 1.0)
	_alt_timer -= delta
	if _alt_timer <= 0.0:
		_alt_goal = randf_range(-1.0, 1.0)
		_alt_timer = randf_range(1.6, 3.2)
	var climb_rate := maxf(vertical_speed, 0.15) * 0.42
	_alt_current = move_toward(_alt_current, _alt_goal, climb_rate * delta)
	var wave := sin(_time * vertical_speed + _wave_phase)
	var layered := wave * 0.62 + _alt_current * 0.38
	var desired_y := _base_y + layered * vertical_amplitude * _intro
	var weave := sin(_time * depth_weave_speed + _weave_phase) * 0.72
	weave += sin(_time * depth_weave_speed * 0.43 + _weave_phase * 1.8) * 0.28
	var desired_z := lerpf(lane_z, lane_z + weave * depth_weave_amplitude, _intro)
	var prev_y := global_position.y
	var prev_z := global_position.z
	var z := _clamp_z(desired_z)
	var y := _clamp_flight_y(desired_y, z)
	global_position.x += direction * _speed * delta
	global_position.y = y
	global_position.z = z
	var vy := (y - prev_y) / maxf(delta, 0.0001)
	var vz := (z - prev_z) / maxf(delta, 0.0001)
	_aim_flight(delta, vy, vz)
	if past_exit(direction * _speed):
		queue_free()


func _arm_swoop(start: Vector3) -> void:
	if randf() >= swoop_chance:
		return
	_swoop_armed = true
	if lane_z > -20.0:
		lane_z = -20.0 if randf() < 0.5 else -28.0
	var altitude := randf_range(6.5, 10.0)
	var edge := 18.0
	var cam := get_viewport().get_camera_3d()
	if cam:
		edge = half_view_width(cam, lane_z) + 3.2
	var side := signf(start.x)
	if side == 0.0:
		side = -signf(direction) if direction != 0.0 else 1.0
	global_position = Vector3(side * edge, altitude, lane_z)
	_base_y = altitude


func _in_swoop_window() -> bool:
	var cam := get_viewport().get_camera_3d()
	if cam == null or global_position.z > -16.0:
		return false
	var limit := half_view_width(cam, global_position.z) * 0.62
	return absf(global_position.x) < limit


func _begin_telegraph() -> void:
	_swoop_stage = 1
	_stage_time = _TELEGRAPH_TIME
	_swoop_start_y = global_position.y
	_swoop_start_z = global_position.z
	_swoop_target = Vector3(randf_range(-2.2, 2.2), randf_range(1.0, 2.2), -2.5)
	_swoop_vel = Vector3(direction * _speed * 0.22, 0.0, 0.0)


func _fly_swoop(delta: float) -> void:
	if _swoop_stage == 1:
		_swoop_telegraph(delta)
	elif _swoop_stage == 2:
		_swoop_dive(delta)
	else:
		_swoop_pullup(delta)


func _swoop_telegraph(delta: float) -> void:
	_stage_time -= delta
	var drift := direction * _speed * 0.18
	_swoop_vel.x = move_toward(_swoop_vel.x, drift, 22.0 * delta)
	_swoop_vel.y = move_toward(_swoop_vel.y, 0.35, 6.0 * delta)
	_swoop_vel.z = move_toward(_swoop_vel.z, 1.4, 8.0 * delta)
	global_position += _swoop_vel * delta
	_orient_along(delta, _swoop_target - global_position, 6.5)
	if _stage_time <= 0.0:
		_swoop_stage = 2


func _swoop_dive(delta: float) -> void:
	var to_aim := _dive_aim_point() - global_position
	if to_aim.length_squared() > 0.01:
		var desired := to_aim.normalized() * swoop_speed
		desired.y = clampf(desired.y, -5.5, 1.2)
		_swoop_vel = _swoop_vel.move_toward(desired, 34.0 * delta)
	var next := global_position + _swoop_vel * delta
	if next.y < 3.15:
		next.y = 3.15
		_swoop_vel.y = maxf(_swoop_vel.y, 0.0)
	global_position = next
	_orient_along(delta, _swoop_vel, 9.0)
	if global_position.z >= _PULLUP_Z:
		_swoop_stage = 3
		_stage_time = 0.0


func _swoop_pullup(delta: float) -> void:
	_stage_time += delta
	var lift := Vector3(_swoop_target.x * 0.2, 18.0, 13.0)
	_swoop_vel = _swoop_vel.move_toward(lift, 52.0 * delta)
	global_position += _swoop_vel * delta
	_orient_along(delta, _swoop_vel, 12.0)
	if not _flyby_shaken and global_position.z > 0.5:
		_flyby_shaken = true
		GameManager.request_shake(0.2)
	if _cleared_camera() or _stage_time > 1.05:
		queue_free()


func _dive_aim_point() -> Vector3:
	var span := maxf(_PULLUP_Z - _swoop_start_z, 0.5)
	var t := clampf((global_position.z - _swoop_start_z) / span, 0.0, 1.0)
	var y := lerpf(_swoop_start_y, 3.85, t) - sin(t * PI) * 1.15
	return Vector3(_swoop_target.x, maxf(y, 3.2), _swoop_target.z)


func _orient_along(delta: float, forward: Vector3, sharpness: float) -> void:
	if forward.length_squared() < 0.0004:
		return
	var dir := forward.normalized()
	var up := Vector3.UP
	if absf(dir.dot(up)) > 0.92:
		up = Vector3.RIGHT
	var look := Transform3D(Basis.IDENTITY, Vector3.ZERO).looking_at(dir, up)
	var basis := look.basis * Basis.from_euler(Vector3(0.0, _BEAK_TO_LOOK_YAW, 0.0))
	var flat_dir := Vector3(dir.x, 0.0, dir.z)
	var flat_target := Vector3(_swoop_target.x - global_position.x, 0.0, _swoop_target.z - global_position.z)
	var bank := clampf(_signed_yaw(flat_dir, flat_target) * 0.32, deg_to_rad(-24.0), deg_to_rad(24.0))
	basis = basis.rotated(dir, bank)
	var current_q := _visual.basis.get_rotation_quaternion()
	var target_q := basis.get_rotation_quaternion()
	var weight := 1.0 - exp(-sharpness * delta)
	_visual.basis = Basis(current_q.slerp(target_q, weight)).orthonormalized()


func _cleared_camera() -> bool:
	var cam := get_viewport().get_camera_3d()
	if cam == null:
		return global_position.y > 8.0 or global_position.z > 6.0
	if global_position.z > cam.global_position.z + 0.6:
		return true
	var distance := maxf(cam.global_position.z - global_position.z, 0.45)
	var frame_top := cam.global_position.y + tan(deg_to_rad(cam.fov) * 0.5) * distance
	return global_position.y > frame_top + 0.45


func _signed_yaw(from_dir: Vector3, to_dir: Vector3) -> float:
	var a := Vector2(from_dir.x, -from_dir.z)
	var b := Vector2(to_dir.x, -to_dir.z)
	if a.length_squared() < 0.0001 or b.length_squared() < 0.0001:
		return 0.0
	return a.angle_to(b)


func _aim_flight(delta: float, velocity_y: float, velocity_z: float) -> void:
	# Pitch and bank live on Visual. The glb keeps its own yaw on the child Model node.
	var pitch := clampf(velocity_y * 0.11, deg_to_rad(-26.0), deg_to_rad(24.0))
	var bank := clampf(velocity_z * 0.14, deg_to_rad(-18.0), deg_to_rad(18.0))
	var target := Basis.from_euler(Vector3(0.0, _facing_yaw, 0.0))
	target = target.rotated(target.z, pitch)
	target = target.rotated(Vector3.RIGHT, bank)
	var blend := 1.0 - exp(-6.5 * delta)
	_visual.basis = _visual.basis.slerp(target, blend).orthonormalized()


func _clamp_z(z: float) -> float:
	return clampf(z, _FAR_Z, _CAMERA_Z)


func _clamp_flight_y(y: float, z: float) -> float:
	var deep := clampf(inverse_lerp(-18.0, _FOREST_Z, z), 0.0, 1.0)
	var floor_y := lerpf(2.5, 5.6, deep)
	var ceil_y := lerpf(11.0, 12.5, deep)
	return clampf(y, floor_y, ceil_y)


func _fall(delta: float) -> void:
	_velocity.y -= FALL_GRAVITY * delta
	global_position += _velocity * delta
	_visual.rotate_x(_spin.x * delta)
	_visual.rotate_y(_spin.y * delta)
	_visual.rotate_z(_spin.z * delta)
	if global_position.y < DESPAWN_Y:
		queue_free()


func _enable_vertex_colors() -> void:
	var model := _visual.get_node_or_null("Model")
	if model:
		_paint_vertex_colors(model)


func _paint_vertex_colors(node: Node) -> void:
	if node is MeshInstance3D:
		var material := StandardMaterial3D.new()
		material.vertex_color_use_as_albedo = true
		material.roughness = 0.75
		(node as MeshInstance3D).material_override = material
	for child in node.get_children():
		_paint_vertex_colors(child)


func _darken() -> void:
	_darken_node(_visual)


func _darken_node(node: Node) -> void:
	if node is MeshInstance3D:
		var material := (node as MeshInstance3D).material_override as StandardMaterial3D
		if material:
			material.albedo_color = material.albedo_color.darkened(0.45)
	for child in node.get_children():
		_darken_node(child)


func _spawn_feathers(impact_pos: Vector3, from_blast: bool) -> void:
	_ensure_feather_resources()
	var container: Node = get_tree().current_scene
	if container == null:
		container = get_parent()
	if container == null:
		return
	var particles := GPUParticles3D.new()
	particles.amount = 26 if from_blast else 20
	particles.lifetime = 0.85
	particles.one_shot = true
	particles.explosiveness = 0.94
	particles.randomness = 0.25
	particles.visibility_aabb = AABB(Vector3(-5.0, -5.0, -5.0), Vector3(10.0, 10.0, 10.0))
	particles.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	particles.process_material = _feather_process_mat
	particles.draw_pass_1 = _feather_mesh
	container.add_child(particles)
	particles.global_position = impact_pos
	particles.emitting = true
	particles.restart()
	get_tree().create_timer(1.15, false).timeout.connect(particles.queue_free)


static func _ensure_feather_resources() -> void:
	if _feather_mesh != null and _feather_process_mat != null:
		return
	var mat := StandardMaterial3D.new()
	mat.vertex_color_use_as_albedo = true
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.roughness = 0.85
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED

	var mesh := BoxMesh.new()
	mesh.size = Vector3(0.14, 0.028, 0.34)
	mesh.material = mat
	_feather_mesh = mesh

	var initial_gradient := Gradient.new()
	initial_gradient.interpolation_mode = Gradient.GRADIENT_INTERPOLATE_CONSTANT
	initial_gradient.offsets = PackedFloat32Array([0.0, 0.30, 0.55, 0.80])
	initial_gradient.colors = PackedColorArray([
		Color(0.97, 0.96, 0.92, 1.0),
		Color(0.90, 0.85, 0.75, 1.0),
		Color(0.48, 0.30, 0.17, 1.0),
		Color(0.30, 0.19, 0.11, 1.0),
	])
	var initial_ramp := GradientTexture1D.new()
	initial_ramp.gradient = initial_gradient

	var alpha_gradient := Gradient.new()
	alpha_gradient.offsets = PackedFloat32Array([0.0, 0.68, 1.0])
	alpha_gradient.colors = PackedColorArray([
		Color(1.0, 1.0, 1.0, 1.0),
		Color(1.0, 1.0, 1.0, 1.0),
		Color(1.0, 1.0, 1.0, 0.0),
	])
	var alpha_ramp := GradientTexture1D.new()
	alpha_ramp.gradient = alpha_gradient

	var scale_curve := Curve.new()
	scale_curve.add_point(Vector2(0.0, 1.0))
	scale_curve.add_point(Vector2(0.7, 1.0))
	scale_curve.add_point(Vector2(1.0, 0.25))
	var scale_tex := CurveTexture.new()
	scale_tex.curve = scale_curve

	var pm := ParticleProcessMaterial.new()
	pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_SPHERE
	pm.emission_sphere_radius = 0.22
	pm.direction = Vector3(0.0, 0.6, 0.0)
	pm.spread = 180.0
	pm.initial_velocity_min = 3.2
	pm.initial_velocity_max = 7.4
	pm.damping_min = 3.8
	pm.damping_max = 6.2
	pm.gravity = Vector3(0.0, -3.2, 0.0)
	pm.particle_flag_rotate_y = true
	pm.angle_min = -180.0
	pm.angle_max = 180.0
	pm.angular_velocity_min = -240.0
	pm.angular_velocity_max = 240.0
	pm.turbulence_enabled = true
	pm.turbulence_noise_strength = 1.4
	pm.turbulence_noise_scale = 3.5
	pm.scale_min = 0.7
	pm.scale_max = 1.25
	pm.scale_curve = scale_tex
	pm.color_initial_ramp = initial_ramp
	pm.color_ramp = alpha_ramp
	_feather_process_mat = pm
