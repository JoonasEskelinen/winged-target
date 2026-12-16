class_name Duck3D
extends Target3D
## Crosses its lane, climbing, diving, and weaving in depth. Dive-attack ducks lock on with
## a lens glint, weave evasively at high speed toward a close left/right pass by the camera,
## and streak past behind the player.

const FALL_GRAVITY: float = 17.0
const DESPAWN_Y: float = -10.0
const _CAMERA_Z := -9.5
const _HERO_NEAR_Z := -7.4
const _FAR_Z := -42.0
const _FOREST_Z := -24.0
const _PLUMAGE_SHADER: Shader = preload("res://shaders/duck_plumage.gdshader")

@export_group("Flight")
## Primary climb and dive distance, in meters.
@export_range(0.0, 8.0, 0.05) var vertical_amplitude: float = 2.8
## Speed of the primary altitude wave, and how fast the slower altitude shift catches up.
@export_range(0.15, 4.0, 0.05) var vertical_speed: float = 1.2
## How far the duck drifts forward and back from its lane, in meters.
@export_range(0.0, 8.0, 0.05) var depth_weave_amplitude: float = 2.75
## Speed of the depth weave.
@export_range(0.05, 3.0, 0.05) var depth_weave_speed: float = 0.42
## Chance that a front/mid-lane duck sweeps low across the foreground pond in a 3/4 view.
@export_range(0.0, 1.0, 0.05) var hero_arc_chance: float = 0.42

@export_group("Swoop")
## Chance that a spawned duck peels off its lane and dives at the camera.
@export_range(0.0, 1.0, 0.01) var swoop_chance: float = 0.3
## Dive speed toward the camera, in meters per second.
@export_range(8.0, 28.0, 0.5) var swoop_speed: float = 16.0
## Extra yaw on the child model so its beak matches the flight direction. 0 keeps the scene alignment.
@export_range(-180.0, 180.0, 1.0) var model_yaw_offset_deg: float = 0.0

const _TELEGRAPH_TIME := 0.28
const _GLINT_DURATION := 0.36
const _STREAK_MAX_POINTS := 14
## Authored model faces +X in Visual space. looking_at aims -Z, so yaw the basis by this much.
const _BEAK_TO_LOOK_YAW := PI * 0.5

@onready var _visual: Node3D = $Visual
@onready var _model: Node3D = $Visual/Model

static var _feather_mesh: BoxMesh
static var _feather_process_mat: ParticleProcessMaterial
static var _glint_star_mesh: ArrayMesh
static var _glint_star_mat: StandardMaterial3D
static var _streak_mat: StandardMaterial3D
static var _body_mat: ShaderMaterial
static var _shared_frame_mat: StandardMaterial3D
static var _idle_lens_mat: StandardMaterial3D
static var _dive_lens_mat: StandardMaterial3D
static var _idle_shine_mat: StandardMaterial3D
static var _dive_shine_mat: StandardMaterial3D
static var _shared_frame_mesh: ArrayMesh
static var _shared_lens_l_mesh: ArrayMesh
static var _shared_lens_r_mesh: ArrayMesh
static var _shared_shine_mesh: ArrayMesh

var _speed: float = 8.0
var _base_y: float = 2.0
var _time: float = 0.0
var _wave_phase: float = 0.0
var _weave_phase: float = 0.0
var _alt_current: float = 0.0
var _alt_goal: float = 0.0
var _alt_timer: float = 0.6
var _intro: float = 0.0
var _velocity: Vector3 = Vector3.ZERO
var _spin: Vector3 = Vector3.ZERO
var _body_meshes: Array[MeshInstance3D] = []
var _flap_phase: float = 0.0
var _flap_amp_cur: float = 1.0
var _wing_tuck_cur: float = 0.0
var _dead_shader_amt: float = 0.0
var _glide_timer: float = 1.5
var _gliding: bool = false
var _hero_arc: bool = false
var _hero_arc_z: float = -8.8
var _hero_arc_y: float = 3.2
var _hero_arc_center_x: float = 0.0
var _hero_arc_half_span: float = 12.0
var _flight_vel: Vector3 = Vector3.ZERO
var _prev_flight_vel: Vector3 = Vector3.ZERO
var _smoothed_bank: float = 0.0
var _dive_flare_scale: Vector3 = Vector3.ONE
var _swoop_armed: bool = false
var _swoop_stage: int = 0
var _stage_time: float = 0.0
var _dive_start_pos: Vector3 = Vector3.ZERO
var _dive_t: float = 0.0
var _swoop_vel: Vector3 = Vector3.ZERO
var _pass_dist: float = 1.6
var _pass_lat: float = 0.72
var _pass_up: float = 0.18
var _pass_world: Vector3 = Vector3(-0.7, 1.9, 4.4)
var _flyby_side: float = -1.0
var _flyby_exit_dir: Vector3 = Vector3(-0.35, 0.22, 0.91)
var _weave_dir: float = 1.0
var _weave_freq: float = 2.0
var _weave_amp: float = 0.7
var _weave_phase_dive: float = 0.0
var _bob_amp: float = 0.26
var _bob_freq: float = 2.4
var _juke_t: float = 0.5
var _juke_dir: float = -1.0
var _juke_amp: float = 0.45
var _juke_width: float = 0.14
var _closeup_glint_fired: bool = false
var _whoosh_played: bool = false
var _flyby_shaken: bool = false

var _shades_root: Node3D
var _lens_meshes: Array[MeshInstance3D] = []
var _shine_meshes: Array[MeshInstance3D] = []
var _using_dive_mats: bool = false
var _lens_glint: MeshInstance3D
var _glint_timer: float = 0.0
var _glint_boost: float = 1.0
var _dive_glow: float = 0.0

var _wing_streaks: MeshInstance3D
var _streak_mesh: ImmediateMesh
var _streak_l: Array[Vector3] = []
var _streak_r: Array[Vector3] = []
var _streaks_active: bool = false


func _ready() -> void:
	super._ready()
	add_to_group("ducks")
	_enable_vertex_colors()
	if _model:
		_model.rotate_y(deg_to_rad(model_yaw_offset_deg))
	_build_shades()
	_setup_wing_streaks()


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
	var spawn_yaw := PI if travel_direction < 0.0 else 0.0
	_visual.rotation = Vector3(0.0, spawn_yaw, 0.0)
	_visual.position = Vector3.ZERO
	_flap_phase = randf() * TAU
	_flap_amp_cur = 1.0
	_wing_tuck_cur = 0.0
	_dead_shader_amt = 0.0
	_gliding = false
	_glide_timer = randf_range(1.6, 3.0)
	_dive_flare_scale = Vector3.ONE
	_smoothed_bank = 0.0
	_flight_vel = Vector3(travel_direction * _speed, 0.0, 0.0)
	_prev_flight_vel = _flight_vel
	var tint := Vector4(
		randf_range(0.94, 1.06),
		randf_range(0.95, 1.05),
		randf_range(0.94, 1.06),
		randf_range(0.92, 1.12)
	)
	for mi in _body_meshes:
		mi.set_instance_shader_parameter(&"tint_state", tint)
	_arm_swoop(start)
	_arm_hero_arc(start)
	_visual.scale = Vector3.ONE * _distance_visual_scale()
	_push_wing_shader_state()


func take_hit(from_blast: bool = false, hit_position: Vector3 = Vector3.INF) -> bool:
	if dead:
		return false
	disable_hit_detection()
	_stop_dive_vfx()
	var impact_pos := hit_position if hit_position.is_finite() else global_position
	var cam := get_viewport().get_camera_3d()
	if cam and cam.global_position.distance_to(impact_pos) < 0.8:
		impact_pos = global_position
	var shot_distance: float = distance_to_camera(global_position)
	var points: int = points_for_distance(shot_distance)
	var is_dive := _swoop_stage > 0
	var is_long_shot: bool = not from_blast and shot_distance >= LONG_SHOT_DISTANCE
	var bonus: int = 50 if from_blast else 0
	var tag: String = "BOOM!" if from_blast else ("LONG SHOT!" if is_long_shot else "")
	var color: Color = Color(1.0, 0.96, 0.82)
	if from_blast:
		color = Color(1.0, 0.56, 0.22)
	elif is_long_shot:
		color = Color(1.0, 0.84, 0.30)
	elif shot_distance < CLOSE_SHOT_DISTANCE:
		color = Color(0.84, 0.88, 0.92)
	GameManager.register_kill(points + bonus, impact_pos, tag, color)
	_spawn_feathers(impact_pos, from_blast)
	AudioManager.play_duck_hit(from_blast)
	if is_dive and _swoop_vel.length_squared() > 0.1:
		_velocity = Vector3(_swoop_vel.x * 0.22, maxf(_swoop_vel.y * 0.15, 1.8), clampf(_swoop_vel.z * 0.18, -2.0, 2.2))
	else:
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
	_update_visual_scale(delta)
	_update_wing_animation(delta)
	_update_lens_highlight(delta)
	_update_glint(delta)
	_update_wing_streaks()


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
	if _hero_arc:
		var arc_u: float = clampf((global_position.x - _hero_arc_center_x) / maxf(_hero_arc_half_span, 1.0), -1.0, 1.0)
		var arc_w: float = pow(0.5 + 0.5 * cos(arc_u * PI), 1.35) * _intro
		desired_z = lerpf(desired_z, _hero_arc_z, arc_w)
		desired_y = lerpf(desired_y, _hero_arc_y + wave * 0.65, arc_w * 0.85)
	var prev_y := global_position.y
	var prev_z := global_position.z
	var z := _clamp_z(desired_z)
	var y := _clamp_flight_y(desired_y, z)
	var vx := direction * _speed
	global_position.x += vx * delta
	global_position.y = y
	global_position.z = z
	var vy := (y - prev_y) / maxf(delta, 0.0001)
	var vz := (z - prev_z) / maxf(delta, 0.0001)
	_flight_vel = Vector3(vx, vy, vz)
	var horiz_dir := Vector3(vx, 0.0, vz)
	if horiz_dir.length_squared() > 0.01:
		var fwd_h := horiz_dir.normalized()
		var right_h := fwd_h.cross(Vector3.UP)
		var accel_h := (_flight_vel - _prev_flight_vel) / maxf(delta, 0.0001)
		accel_h.y = 0.0
		var lateral_g: float = clampf(accel_h.dot(right_h), -14.0, 14.0)
		var target_bank: float = clampf(lateral_g * 0.048, deg_to_rad(-32.0), deg_to_rad(32.0))
		_smoothed_bank = lerpf(_smoothed_bank, target_bank, 1.0 - exp(-6.5 * delta))
	_prev_flight_vel = _flight_vel
	_orient_along(delta, _flight_vel, 7.2, _smoothed_bank)
	if past_exit(vx):
		queue_free()


func _arm_hero_arc(start: Vector3) -> void:
	_hero_arc = false
	if _swoop_armed or lane_z < -20.5 or randf() >= hero_arc_chance:
		return
	var hero_count: int = 0
	for node in get_tree().get_nodes_in_group("ducks"):
		var other := node as Duck3D
		if other != null and other != self and not other.dead and other._hero_arc:
			hero_count += 1
			if hero_count >= 2:
				return
	_hero_arc = true
	_hero_arc_z = randf_range(-10.0, -7.6)
	_hero_arc_y = randf_range(2.35, 4.35)
	_hero_arc_center_x = randf_range(-4.5, 4.5)
	_hero_arc_half_span = maxf(absf(start.x) * 0.72, 10.5)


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
	if absf(global_position.x) >= limit:
		return false
	for node in get_tree().get_nodes_in_group("ducks"):
		var other := node as Duck3D
		if other != null and other != self and not other.dead and other._swoop_stage > 0:
			return false
	return true


func _begin_telegraph() -> void:
	_swoop_stage = 1
	_stage_time = _TELEGRAPH_TIME
	_flyby_side = -1.0 if randf() < 0.5 else 1.0
	_pass_dist = randf_range(1.42, 1.78)
	if _flyby_side < 0.0:
		_pass_lat = randf_range(0.55, 0.85)
		_pass_up = randf_range(0.08, 0.22)
	else:
		_pass_lat = randf_range(0.65, 0.95)
		_pass_up = randf_range(0.18, 0.34)
	_weave_dir = -1.0 if randf() < 0.5 else 1.0
	_weave_freq = randf_range(1.55, 2.55)
	_weave_amp = randf_range(0.48, 0.92)
	_weave_phase_dive = randf_range(0.0, TAU)
	_bob_amp = randf_range(0.18, 0.34)
	_bob_freq = randf_range(1.9, 3.1)
	_juke_t = randf_range(0.36, 0.66)
	_juke_dir = -_weave_dir if randf() < 0.65 else _weave_dir
	_juke_amp = randf_range(0.32, 0.56)
	_juke_width = randf_range(0.11, 0.17)

	var cam := get_viewport().get_camera_3d()
	_pass_world = _compute_pass_world(cam)
	_flyby_exit_dir = _compute_flyby_exit_dir(cam)
	_dive_start_pos = global_position
	_dive_t = 0.0
	_swoop_vel = Vector3(direction * _speed * 0.45, 0.0, 2.0)
	_closeup_glint_fired = false
	_whoosh_played = false
	_flyby_shaken = false
	_streaks_active = true
	_set_dive_materials(true)
	_trigger_glint(1.0)
	AudioManager.play_lens_glint(false)


func _fly_swoop(delta: float) -> void:
	if _swoop_stage == 1:
		_swoop_telegraph(delta)
	elif _swoop_stage == 2:
		_swoop_dive(delta)
	else:
		_swoop_flyby(delta)


func _swoop_telegraph(delta: float) -> void:
	_stage_time -= delta
	var to_pass := _pass_world - global_position
	if to_pass.length_squared() > 0.01:
		var desired := to_pass.normalized() * (swoop_speed * 0.85)
		_swoop_vel = _swoop_vel.move_toward(desired, 38.0 * delta)
	global_position += _swoop_vel * delta
	force_update_transform()
	var cam := get_viewport().get_camera_3d()
	var eye_dir := (cam.global_position - global_position) if cam else _swoop_vel
	_orient_along(delta, eye_dir, 9.5, 0.0)
	if _stage_time <= 0.0:
		_swoop_stage = 2
		_stage_time = 0.0
		_dive_start_pos = global_position
		_dive_t = 0.0


func _swoop_dive(delta: float) -> void:
	_stage_time += delta
	var cam := get_viewport().get_camera_3d()
	if cam and _dive_t < 0.52:
		var follow := 1.0 - exp(-5.0 * delta)
		_pass_world = _pass_world.lerp(_compute_pass_world(cam), follow)
		_flyby_exit_dir = _flyby_exit_dir.lerp(_compute_flyby_exit_dir(cam), follow).normalized()

	var span := maxf(_dive_start_pos.distance_to(_pass_world), 4.0)
	var dive_spd := swoop_speed * lerpf(0.96, 1.24, _dive_t)
	_dive_t += (dive_spd * delta) / span

	var prev_pos := global_position
	var next_pos := _eval_dive_curve(minf(_dive_t, 1.0))
	global_position = next_pos
	force_update_transform()
	_swoop_vel = (next_pos - prev_pos) / maxf(delta, 0.0001)

	var cam_dist := cam.global_position.distance_to(global_position) if cam else (1.0 - _dive_t) * span + _pass_dist
	if not _closeup_glint_fired and (cam_dist <= 5.8 or _dive_t >= 0.70):
		_closeup_glint_fired = true
		_trigger_glint(1.25)
		AudioManager.play_lens_glint(true)
	if not _whoosh_played and cam_dist <= 4.8:
		_whoosh_played = true
		AudioManager.play_dive_whoosh()

	var dive_axis := _pass_world - _dive_start_pos
	dive_axis.y = 0.0
	var dive_right := dive_axis.cross(Vector3.UP).normalized() if dive_axis.length_squared() > 0.001 else Vector3.RIGHT
	var lat_vel := _swoop_vel.dot(dive_right)
	var weave_bank := clampf(lat_vel * 0.072, deg_to_rad(-34.0), deg_to_rad(34.0))
	var blend_out := smoothstep(0.88, 1.0, _dive_t)
	var eye_dir := (cam.global_position - global_position).normalized() if cam else Vector3.BACK
	var vel_dir := _swoop_vel.normalized() if _swoop_vel.length_squared() > 0.01 else eye_dir
	var face_dir := eye_dir.lerp(vel_dir, blend_out).normalized()
	var exit_bank := deg_to_rad(-26.0) * _flyby_side
	var roll_rad := lerpf(weave_bank, exit_bank, blend_out)
	_orient_along(delta, face_dir, 14.0, roll_rad)

	var flare_t := smoothstep(0.45, 0.95, _dive_t)
	_dive_flare_scale = Vector3.ONE.lerp(Vector3(0.98, 1.03, 1.05), flare_t)

	if _dive_t >= 1.0:
		var exit_tangent := _pass_world - _eval_dive_curve(0.98)
		if exit_tangent.length_squared() > 0.0001:
			_swoop_vel = exit_tangent.normalized() * dive_spd
		else:
			_swoop_vel = _flyby_exit_dir * dive_spd
		_swoop_stage = 3
		_stage_time = 0.0


func _eval_dive_curve(t: float) -> Vector3:
	var spine := _dive_start_pos.lerp(_pass_world, t)
	var dive_axis := _pass_world - _dive_start_pos
	dive_axis.y = 0.0
	var dive_right := dive_axis.cross(Vector3.UP).normalized() if dive_axis.length_squared() > 0.001 else Vector3.RIGHT
	var env := sin(t * PI) * smoothstep(0.98, 0.68, t)
	var wave := _weave_dir * sin(t * TAU * _weave_freq + _weave_phase_dive) * _weave_amp * env
	var juke_u := (t - _juke_t) / _juke_width
	var juke := _juke_dir * _juke_amp * exp(-juke_u * juke_u) * smoothstep(0.0, 0.14, t) * smoothstep(0.96, 0.72, t)
	var arc := -sin(t * PI) * 0.75 * smoothstep(0.95, 0.65, t)
	var bob := sin(t * TAU * _bob_freq + _weave_phase_dive * 0.7) * _bob_amp * env
	var pos := spine + dive_right * (wave + juke) + Vector3(0.0, arc + bob, 0.0)
	pos.y = maxf(pos.y, 1.30)
	return pos


func _swoop_flyby(delta: float) -> void:
	_stage_time += delta
	_dive_flare_scale = _dive_flare_scale.lerp(Vector3.ONE, 1.0 - exp(-12.0 * delta))
	var target_vel := _flyby_exit_dir * (swoop_speed * 1.42)
	_swoop_vel = _swoop_vel.move_toward(target_vel, 36.0 * delta)
	global_position += _swoop_vel * delta
	force_update_transform()

	var exit_bank := deg_to_rad(-26.0) * _flyby_side
	_orient_along(delta, _swoop_vel, 15.0, exit_bank)

	var cam := get_viewport().get_camera_3d()
	if not _flyby_shaken and cam:
		var cam_fwd := -cam.global_transform.basis.z
		if (global_position - cam.global_position).dot(cam_fwd) <= 0.45:
			_flyby_shaken = true
			GameManager.request_shake(0.20)

	if _cleared_camera() or _stage_time > 1.25:
		queue_free()


func _compute_pass_world(cam: Camera3D) -> Vector3:
	if cam == null:
		return Vector3(_flyby_side * _pass_lat, 1.75 + _pass_up, 6.0 - _pass_dist)
	var b := cam.global_transform.basis
	var target := cam.global_position + (-b.z) * _pass_dist + b.x * (_flyby_side * _pass_lat) + b.y * _pass_up
	target.y = maxf(target.y, 1.35)
	return target


func _compute_flyby_exit_dir(cam: Camera3D) -> Vector3:
	if cam == null:
		return Vector3(_flyby_side * 0.42, 0.24, 1.0).normalized()
	var b := cam.global_transform.basis
	return (b.z + b.x * (_flyby_side * 0.42) + b.y * 0.24).normalized()


func _orient_along(delta: float, forward: Vector3, sharpness: float, extra_bank: float = 0.0) -> void:
	if forward.length_squared() < 0.0004:
		return
	var dir := forward.normalized()
	var up := Vector3.UP
	if absf(dir.dot(up)) > 0.92:
		up = Vector3.RIGHT
	var look_basis := Basis.looking_at(dir, up)
	var target_basis := look_basis * Basis.from_euler(Vector3(0.0, _BEAK_TO_LOOK_YAW, 0.0))
	if absf(extra_bank) > 0.0001:
		target_basis = target_basis.rotated(dir, extra_bank)
	var saved_scale: Vector3 = _visual.scale
	var current_q := _visual.basis.orthonormalized().get_rotation_quaternion()
	var target_q := target_basis.get_rotation_quaternion()
	var weight := 1.0 - exp(-sharpness * delta)
	_visual.basis = Basis(current_q.slerp(target_q, weight)).scaled_local(saved_scale)


func _cleared_camera() -> bool:
	var cam := get_viewport().get_camera_3d()
	if cam == null:
		return global_position.y > 8.0 or global_position.z > 8.2
	var cam_fwd := -cam.global_transform.basis.z
	var to_duck := global_position - cam.global_position
	return to_duck.dot(cam_fwd) < -2.2 or global_position.y > cam.global_position.y + 8.0


func _clamp_z(z: float) -> float:
	return clampf(z, _FAR_Z, _HERO_NEAR_Z if _hero_arc else _CAMERA_Z)


func _clamp_flight_y(y: float, z: float) -> float:
	var deep := clampf(inverse_lerp(-15.0, _FOREST_Z, z), 0.0, 1.0)
	var floor_y := lerpf(2.15, 5.6, deep)
	var ceil_y := lerpf(11.0, 12.5, deep)
	return clampf(y, floor_y, ceil_y)


func _distance_visual_scale() -> float:
	var dist: float = distance_to_camera(global_position)
	var t: float = clampf((dist - 7.0) / 31.0, 0.0, 1.0)
	return lerpf(1.12, 1.65, t)


func _update_visual_scale(delta: float) -> void:
	if dead or _visual == null:
		return
	var target_scale: Vector3 = _dive_flare_scale * _distance_visual_scale()
	_visual.scale = _visual.scale.lerp(target_scale, 1.0 - exp(-10.0 * delta))


func _update_wing_animation(delta: float) -> void:
	if _visual == null:
		return
	if dead:
		_flap_amp_cur = move_toward(_flap_amp_cur, 0.0, delta * 8.0)
		_wing_tuck_cur = move_toward(_wing_tuck_cur, 0.0, delta * 6.0)
		_visual.position.y = lerpf(_visual.position.y, 0.0, 1.0 - exp(-10.0 * delta))
		_push_wing_shader_state()
		return
	var target_amp := 1.0
	var target_tuck := 0.0
	var flap_freq := 9.8
	if _swoop_stage == 1:
		flap_freq = 12.0
		target_amp = 0.72
		target_tuck = 0.25
	elif _swoop_stage == 2:
		flap_freq = 15.0
		target_amp = 0.20
		target_tuck = 0.88
	elif _swoop_stage == 3:
		flap_freq = 12.5
		target_amp = 0.85
		target_tuck = 0.15
	else:
		_glide_timer -= delta
		if _flight_vel.y > 0.55:
			if _gliding:
				_gliding = false
				_glide_timer = randf_range(1.6, 2.8)
		elif _glide_timer <= 0.0:
			_gliding = not _gliding
			_glide_timer = randf_range(0.65, 1.15) if _gliding else randf_range(1.6, 3.0)
		if _gliding:
			flap_freq = 5.5
			target_amp = 0.10
			target_tuck = 0.12
		else:
			flap_freq = clampf(9.2 + _flight_vel.y * 0.9, 8.2, 12.2)
			target_amp = 1.0
			target_tuck = 0.0
	var blend := 1.0 - exp(-9.0 * delta)
	_flap_amp_cur = lerpf(_flap_amp_cur, target_amp, blend)
	_wing_tuck_cur = lerpf(_wing_tuck_cur, target_tuck, blend)
	_flap_phase = fmod(_flap_phase + delta * flap_freq, TAU * 4.0)
	var heave: float = -sin(_flap_phase) * 0.052 * _flap_amp_cur
	_visual.position.y = lerpf(_visual.position.y, heave, 1.0 - exp(-14.0 * delta))
	_push_wing_shader_state()


func _push_wing_shader_state() -> void:
	var state_vec := Vector4(_flap_phase, _flap_amp_cur, _wing_tuck_cur, _dead_shader_amt)
	for mi in _body_meshes:
		mi.set_instance_shader_parameter(&"anim_state", state_vec)


func _animated_wingtip_local(side: float) -> Vector3:
	# Mirrors the vertex shader wing rotation around shoulder hinge (0.26, -0.02) in Model space,
	# then maps back through Model's (-0.64, +0.64, -0.64) transform into Visual space.
	const MX := -0.1875
	const MY := 0.53125
	const ABS_Z := 0.984375
	var u: float = clampf((ABS_Z - 0.27) / 0.73, 0.0, 1.0)
	var beat: float = (sin(_flap_phase) + sin(_flap_phase * 2.0 - 0.4) * 0.14) * 0.62 * _flap_amp_cur
	var tip_lag: float = sin(_flap_phase - 0.95) * 0.30 * _flap_amp_cur * (u * u)
	var total_angle: float = -0.52 + beat + tip_lag - 0.18 * _wing_tuck_cur
	var rel_z: float = ABS_Z - 0.26
	var rel_y: float = MY + 0.02
	var ca: float = cos(total_angle)
	var sa: float = sin(total_angle)
	var rot_z: float = rel_z * ca - rel_y * sa
	var rot_y: float = rel_z * sa + rel_y * ca
	var chord: float = clampf((MX + 0.10) * 2.5, -0.5, 1.0)
	var anim_y: float = -0.02 + rot_y + cos(_flap_phase) * 0.055 * _flap_amp_cur * chord * u
	var anim_x: float = MX + _wing_tuck_cur * 0.28 * u
	var anim_abs_z: float = 0.26 + rot_z
	return Vector3(-0.64 * anim_x, 0.64 * anim_y, side * 0.64 * anim_abs_z)


func _fall(delta: float) -> void:
	_velocity.y -= FALL_GRAVITY * delta
	global_position += _velocity * delta
	_visual.rotate_x(_spin.x * delta)
	_visual.rotate_y(_spin.y * delta)
	_visual.rotate_z(_spin.z * delta)
	if global_position.y < DESPAWN_Y:
		queue_free()


func _enable_vertex_colors() -> void:
	ensure_shared_resources()
	_body_meshes.clear()
	var model := _visual.get_node_or_null("Model")
	if model:
		_set_model_material(model, _body_mat)


func _set_model_material(node: Node, mat: Material) -> void:
	if node is MeshInstance3D:
		var mi := node as MeshInstance3D
		mi.material_override = mat
		_body_meshes.append(mi)
	for child in node.get_children():
		_set_model_material(child, mat)


func _darken() -> void:
	_dead_shader_amt = 1.0
	_push_wing_shader_state()


func _set_dive_materials(active: bool) -> void:
	if _using_dive_mats == active:
		return
	_using_dive_mats = active
	ensure_shared_resources()
	var target_lens: Material = _dive_lens_mat if active else _idle_lens_mat
	var target_shine: Material = _dive_shine_mat if active else _idle_shine_mat
	for mi in _lens_meshes:
		mi.material_override = target_lens
	for mi in _shine_meshes:
		mi.material_override = target_shine


func _build_shades() -> void:
	if _visual == null:
		return
	ensure_shared_resources()
	_lens_meshes.clear()
	_shine_meshes.clear()
	_using_dive_mats = false
	_shades_root = Node3D.new()
	_shades_root.name = "ShadesRoot"
	_visual.add_child(_shades_root)

	for side_idx in 2:
		var side := -1.0 if side_idx == 0 else 1.0
		var center := Vector3(0.474, 0.068, side * 0.074)
		var lens_xform := Transform3D(Basis.from_euler(Vector3(0.0, side * deg_to_rad(-18.0), deg_to_rad(12.0))), center)

		var lens_mi := MeshInstance3D.new()
		lens_mi.name = "LensL" if side_idx == 0 else "LensR"
		lens_mi.mesh = _shared_lens_l_mesh if side_idx == 0 else _shared_lens_r_mesh
		lens_mi.transform = lens_xform
		lens_mi.material_override = _idle_lens_mat
		lens_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_shades_root.add_child(lens_mi)
		_lens_meshes.append(lens_mi)

		var shine_mi := MeshInstance3D.new()
		shine_mi.name = "ShineL" if side_idx == 0 else "ShineR"
		shine_mi.mesh = _shared_shine_mesh
		shine_mi.transform = lens_xform * Transform3D(Basis.IDENTITY, Vector3(0.007, 0.0, 0.0))
		shine_mi.material_override = _idle_shine_mat
		shine_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_shades_root.add_child(shine_mi)
		_shine_meshes.append(shine_mi)

	var frame_mi := MeshInstance3D.new()
	frame_mi.name = "FrameMesh"
	frame_mi.mesh = _shared_frame_mesh
	frame_mi.material_override = _shared_frame_mat
	frame_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	_shades_root.add_child(frame_mi)

	_build_lens_glint()


static func _aviator_ring_points(side: float) -> PackedVector2Array:
	# Returns local (z_dir * z, y) points in the lens plane; mirrored cleanly across Z.
	return PackedVector2Array([
		Vector2(-side * 0.042, 0.032),
		Vector2(side * 0.015, 0.034),
		Vector2(side * 0.048, 0.022),
		Vector2(side * 0.050, -0.014),
		Vector2(side * 0.032, -0.036),
		Vector2(-side * 0.006, -0.036),
		Vector2(-side * 0.038, -0.016),
	])


static func _build_lens_polygon(pts: PackedVector2Array) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var apex := Vector3(0.0055, 0.0, 0.0)
	var n := pts.size()
	for i in n:
		var p0: Vector2 = pts[i]
		var p1: Vector2 = pts[(i + 1) % n]
		var v0 := Vector3(0.001, p0.y, p0.x)
		var v1 := Vector3(0.001, p1.y, p1.x)
		_emit_flat_tri(st, apex, v0, v1, Vector3.RIGHT)
	return st.commit()


static func _build_shine_slash_mesh() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var slash_specs: Array[PackedVector3Array] = [
		PackedVector3Array([
			Vector3(0.0, 0.022, -0.014),
			Vector3(0.0, 0.022, -0.003),
			Vector3(0.0, -0.022, 0.014),
			Vector3(0.0, -0.022, 0.003),
		]),
		PackedVector3Array([
			Vector3(0.0, 0.018, 0.005),
			Vector3(0.0, 0.018, 0.011),
			Vector3(0.0, -0.016, 0.024),
			Vector3(0.0, -0.016, 0.018),
		]),
	]
	for q in slash_specs:
		_emit_flat_tri(st, q[0], q[1], q[2], Vector3.RIGHT)
		_emit_flat_tri(st, q[0], q[2], q[3], Vector3.RIGHT)
	return st.commit()


static func _emit_frame_loop(st: SurfaceTool, xform: Transform3D, pts: PackedVector2Array, rim_w: float, depth: float) -> void:
	var n := pts.size()
	var back_x := -depth * 0.45
	var front_x := depth * 0.55
	for i in n:
		var a: Vector2 = pts[i]
		var b: Vector2 = pts[(i + 1) % n]
		var na := a.normalized() * rim_w
		var nb := b.normalized() * rim_w
		var ao := a + na
		var bo := b + nb

		var i_af := xform * Vector3(front_x, a.y, a.x)
		var i_bf := xform * Vector3(front_x, b.y, b.x)
		var o_af := xform * Vector3(front_x, ao.y, ao.x)
		var o_bf := xform * Vector3(front_x, bo.y, bo.x)
		var o_ab := xform * Vector3(back_x, ao.y, ao.x)
		var o_bb := xform * Vector3(back_x, bo.y, bo.x)
		var i_ab := xform * Vector3(back_x, a.y, a.x)
		var i_bb := xform * Vector3(back_x, b.y, b.x)

		var front_out := xform.basis.x
		var outer_out := (o_af + o_bf - (i_af + i_bf)).normalized()
		_emit_quad(st, i_af, o_af, o_bf, i_bf, front_out)
		_emit_quad(st, o_af, o_ab, o_bb, o_bf, outer_out)
		_emit_quad(st, i_ab, i_af, i_bf, i_bb, -outer_out)


static func _emit_temple_arm(st: SurfaceTool, side: float) -> void:
	var p0 := Vector3(0.452, 0.088, side * 0.150)
	var p1 := Vector3(0.382, 0.085, side * 0.144)
	var p2 := Vector3(0.300, 0.080, side * 0.120)
	var segs: Array[Vector3] = [p0, p1, p2]
	for s in segs.size() - 1:
		var a: Vector3 = segs[s]
		var b: Vector3 = segs[s + 1]
		var mid := (a + b) * 0.5
		var d := b - a
		var dir := d.normalized()
		var arm_basis := Basis.looking_at(dir, Vector3.UP)
		var box := BoxMesh.new()
		box.size = Vector3(0.009, 0.011, d.length() + 0.012)
		st.append_from(box, 0, Transform3D(arm_basis, mid))


static func _append_shade_box(st: SurfaceTool, pos: Vector3, box_size: Vector3, euler: Vector3) -> void:
	var box := BoxMesh.new()
	box.size = box_size
	st.append_from(box, 0, Transform3D(Basis.from_euler(euler), pos))


static func _emit_quad(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, d: Vector3, hint: Vector3) -> void:
	_emit_flat_tri(st, a, b, c, hint)
	_emit_flat_tri(st, a, c, d, hint)


static func _emit_flat_tri(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, hint: Vector3) -> void:
	var n := (c - a).cross(b - a)
	if n.length_squared() <= 0.0000001:
		return
	n = n.normalized()
	if n.dot(hint) < 0.0:
		var tmp := b
		b = c
		c = tmp
		n = -n
	st.set_normal(n)
	st.add_vertex(a)
	st.set_normal(n)
	st.add_vertex(b)
	st.set_normal(n)
	st.add_vertex(c)


func _build_lens_glint() -> void:
	_ensure_glint_resources()
	_lens_glint = MeshInstance3D.new()
	_lens_glint.name = "LensGlint"
	_lens_glint.mesh = _glint_star_mesh
	_lens_glint.material_override = _glint_star_mat
	_lens_glint.position = Vector3(0.470, 0.102, 0.112)
	_lens_glint.visible = false
	_lens_glint.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_lens_glint.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
	_shades_root.add_child(_lens_glint)


func _trigger_glint(boost: float = 1.0) -> void:
	_glint_timer = _GLINT_DURATION
	_glint_boost = boost
	if _lens_glint:
		_lens_glint.visible = true


func _update_lens_highlight(delta: float) -> void:
	if _dive_lens_mat == null:
		return
	if dead or _swoop_stage == 0:
		_set_dive_materials(false)
		_dive_glow = 0.0
		return
	_set_dive_materials(true)
	var target_glow := 0.60
	if _swoop_stage == 2:
		target_glow = lerpf(0.76, 1.0, clampf(_dive_t, 0.0, 1.0))
	elif _swoop_stage == 3:
		target_glow = 0.90
	_dive_glow = move_toward(_dive_glow, target_glow, delta * 5.8)

	var pulse := 0.5 + 0.5 * sin(_time * 14.0 + _glint_timer * 18.0)
	var energy := lerpf(0.08, 2.25 + pulse * 0.45, _dive_glow)
	_dive_lens_mat.metallic = lerpf(0.72, 0.96, _dive_glow)
	_dive_lens_mat.roughness = lerpf(0.14, 0.04, _dive_glow)
	_dive_lens_mat.rim = lerpf(0.45, 1.0, _dive_glow)
	_dive_lens_mat.albedo_color = Color(0.10, 0.14, 0.20).lerp(Color(0.95, 0.68, 0.22), _dive_glow * 0.72)
	_dive_lens_mat.emission = Color(1.0, 0.72, 0.20).lerp(Color(1.0, 0.90, 0.52), _dive_glow * pulse)
	_dive_lens_mat.emission_energy_multiplier = energy
	if _dive_shine_mat:
		_dive_shine_mat.albedo_color.a = lerpf(0.24, 0.90, _dive_glow)


func _update_glint(delta: float) -> void:
	if _lens_glint == null:
		return
	if dead or _glint_timer <= 0.0:
		_lens_glint.visible = false
		return
	_glint_timer = maxf(_glint_timer - delta, 0.0)
	var u := 1.0 - (_glint_timer / _GLINT_DURATION)
	var envelope := sin(PI * pow(clampf(u, 0.0, 1.0), 0.55))
	var cam := get_viewport().get_camera_3d()
	if cam:
		var dist := maxf(cam.global_position.distance_to(_lens_glint.global_position), 0.5)
		var size_mul := clampf(dist * 0.065, 0.48, 2.2) * _glint_boost * envelope
		_lens_glint.visible = size_mul > 0.01
		_lens_glint.look_at(cam.global_position, cam.global_transform.basis.y)
		_lens_glint.rotate_object_local(Vector3.FORWARD, lerpf(-0.35, 1.05, u))
		_lens_glint.scale = Vector3.ONE * size_mul
	else:
		_lens_glint.scale = Vector3.ONE * envelope


func _setup_wing_streaks() -> void:
	_ensure_streak_material()
	_streak_mesh = ImmediateMesh.new()
	_wing_streaks = MeshInstance3D.new()
	_wing_streaks.name = "WingStreaks"
	_wing_streaks.mesh = _streak_mesh
	_wing_streaks.material_override = _streak_mat
	_wing_streaks.top_level = true
	_wing_streaks.global_transform = Transform3D.IDENTITY
	_wing_streaks.custom_aabb = AABB(Vector3(-80.0, -40.0, -80.0), Vector3(160.0, 100.0, 160.0))
	_wing_streaks.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_wing_streaks.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
	add_child(_wing_streaks)


func _update_wing_streaks() -> void:
	if _streak_mesh == null or _visual == null:
		return
	_streak_mesh.clear_surfaces()
	var show_dive: bool = _streaks_active and _swoop_stage > 0
	var show_hero: bool = _hero_arc and _swoop_stage == 0 and absf(global_position.x - _hero_arc_center_x) < _hero_arc_half_span * 0.85
	if dead or (not show_dive and not show_hero):
		_streak_l.clear()
		_streak_r.clear()
		return

	var wl := _visual.to_global(_animated_wingtip_local(-1.0))
	var wr := _visual.to_global(_animated_wingtip_local(1.0))
	_streak_l.append(wl)
	_streak_r.append(wr)
	if _streak_l.size() > _STREAK_MAX_POINTS:
		_streak_l.remove_at(0)
		_streak_r.remove_at(0)

	var cam := get_viewport().get_camera_3d()
	var cam_pos := cam.global_position if cam else Vector3(0.0, 1.75, 6.0)
	var speed_alpha := 0.34
	var width_scale := 0.65
	if show_dive:
		width_scale = 1.0
		speed_alpha = 0.42 if _swoop_stage == 1 else clampf(_swoop_vel.length() / maxf(swoop_speed, 1.0), 0.35, 1.1)

	_emit_streak_ribbon(_streak_l, cam_pos, speed_alpha, width_scale)
	_emit_streak_ribbon(_streak_r, cam_pos, speed_alpha, width_scale)


func _emit_streak_ribbon(points: Array[Vector3], cam_pos: Vector3, alpha_scale: float, width_scale: float = 1.0) -> void:
	if points.size() < 2:
		return
	_streak_mesh.surface_begin(Mesh.PRIMITIVE_TRIANGLE_STRIP)
	var count := points.size()
	for i in count:
		var pt: Vector3 = points[i]
		var tangent: Vector3
		if i == 0:
			var next_pt: Vector3 = points[1]
			tangent = next_pt - pt
		else:
			var prev_pt: Vector3 = points[i - 1]
			tangent = pt - prev_pt
		if tangent.length_squared() < 0.00001:
			tangent = Vector3.FORWARD
		var to_cam := (cam_pos - pt).normalized()
		var side := tangent.cross(to_cam)
		if side.length_squared() < 0.00001:
			side = Vector3.RIGHT
		side = side.normalized()
		var t := float(i) / float(count - 1)
		var half_w := lerpf(0.002, 0.044, t) * width_scale
		var alpha := pow(t, 1.35) * 0.45 * alpha_scale
		var col := Color(0.95, 0.985, 1.0, alpha)
		_streak_mesh.surface_set_color(col)
		_streak_mesh.surface_add_vertex(pt + side * half_w)
		_streak_mesh.surface_set_color(col)
		_streak_mesh.surface_add_vertex(pt - side * half_w)
	_streak_mesh.surface_end()


func _stop_dive_vfx() -> void:
	_streaks_active = false
	_glint_timer = 0.0
	_dive_glow = 0.0
	_dive_flare_scale = Vector3.ONE
	_set_dive_materials(false)
	if _lens_glint:
		_lens_glint.visible = false
	if _streak_mesh:
		_streak_mesh.clear_surfaces()
	_streak_l.clear()
	_streak_r.clear()


static func ensure_shared_resources() -> void:
	if _body_mat != null:
		return
	var bmat := ShaderMaterial.new()
	bmat.shader = _PLUMAGE_SHADER
	_body_mat = bmat

	var fmat := StandardMaterial3D.new()
	fmat.albedo_color = Color.html("#151922")
	fmat.metallic = 0.88
	fmat.roughness = 0.22
	fmat.rim_enabled = true
	fmat.rim = 0.28
	fmat.rim_tint = 0.6
	_shared_frame_mat = fmat

	var l_idle := StandardMaterial3D.new()
	l_idle.albedo_color = Color(0.10, 0.14, 0.20, 1.0)
	l_idle.metallic = 0.72
	l_idle.roughness = 0.14
	l_idle.rim_enabled = true
	l_idle.rim = 0.45
	l_idle.rim_tint = 0.85
	l_idle.emission_enabled = true
	l_idle.emission = Color(1.0, 0.72, 0.22)
	l_idle.emission_energy_multiplier = 0.08
	_idle_lens_mat = l_idle

	_dive_lens_mat = l_idle.duplicate() as StandardMaterial3D

	var s_idle := StandardMaterial3D.new()
	s_idle.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	s_idle.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	s_idle.albedo_color = Color(1.0, 0.96, 0.84, 0.24)
	s_idle.cull_mode = BaseMaterial3D.CULL_DISABLED
	_idle_shine_mat = s_idle

	_dive_shine_mat = s_idle.duplicate() as StandardMaterial3D

	# Measured duck_color.glb eye sockets in Visual space:
	# nose bridge max X = 0.462, inner cheek/ridge = 0.476 @ Z=+-0.035, temple widens to |Z|=0.139 @ X=0.41.
	var frame_st := SurfaceTool.new()
	frame_st.begin(Mesh.PRIMITIVE_TRIANGLES)
	_append_shade_box(frame_st, Vector3(0.490, 0.078, 0.0), Vector3(0.011, 0.010, 0.056), Vector3.ZERO)
	_append_shade_box(frame_st, Vector3(0.480, 0.102, 0.0), Vector3(0.010, 0.008, 0.068), Vector3.ZERO)

	var pts_l := _aviator_ring_points(-1.0)
	var pts_r := _aviator_ring_points(1.0)
	var xform_l := Transform3D(Basis.from_euler(Vector3(0.0, deg_to_rad(18.0), deg_to_rad(12.0))), Vector3(0.474, 0.068, -0.074))
	var xform_r := Transform3D(Basis.from_euler(Vector3(0.0, deg_to_rad(-18.0), deg_to_rad(12.0))), Vector3(0.474, 0.068, 0.074))
	_emit_frame_loop(frame_st, xform_l, pts_l, 0.0065, 0.009)
	_emit_frame_loop(frame_st, xform_r, pts_r, 0.0065, 0.009)
	_emit_temple_arm(frame_st, -1.0)
	_emit_temple_arm(frame_st, 1.0)

	_shared_frame_mesh = frame_st.commit()
	_shared_lens_l_mesh = _build_lens_polygon(pts_l)
	_shared_lens_r_mesh = _build_lens_polygon(pts_r)
	_shared_shine_mesh = _build_shine_slash_mesh()


static func add_prewarm_nodes(parent: Node3D) -> void:
	ensure_shared_resources()
	_ensure_glint_resources()
	_ensure_streak_material()
	_ensure_feather_resources()

	var mats: Array[Material] = [
		_body_mat,
		_shared_frame_mat,
		_idle_lens_mat,
		_dive_lens_mat,
		_idle_shine_mat,
		_dive_shine_mat,
		_glint_star_mat,
		_streak_mat,
	]
	var quad := BoxMesh.new()
	quad.size = Vector3.ONE
	for mat in mats:
		var mi := MeshInstance3D.new()
		mi.mesh = quad
		mi.material_override = mat
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if mat == _body_mat else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		parent.add_child(mi)

	var feathers := GPUParticles3D.new()
	feathers.amount = 1
	feathers.lifetime = 0.08
	feathers.one_shot = true
	feathers.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	feathers.process_material = _feather_process_mat
	feathers.draw_pass_1 = _feather_mesh
	parent.add_child(feathers)
	feathers.emitting = true
	feathers.restart()


static func _ensure_glint_resources() -> void:
	if _glint_star_mesh != null and _glint_star_mat != null:
		return
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	mat.no_depth_test = true
	mat.albedo_color = Color(1.0, 0.96, 0.78, 0.96)
	_glint_star_mat = mat

	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	# Vertical & horizontal primary rays + shorter 45 deg diagonal spikes in XY facing +Z.
	_add_star_ray(st, Vector2(0.0, 1.0), 0.13, 0.015)
	_add_star_ray(st, Vector2(1.0, 0.0), 0.13, 0.015)
	_add_star_ray(st, Vector2(0.707, 0.707), 0.068, 0.011)
	_add_star_ray(st, Vector2(-0.707, 0.707), 0.068, 0.011)
	var mesh := st.commit()
	_glint_star_mesh = mesh


static func _add_star_ray(st: SurfaceTool, axis: Vector2, half_len: float, half_w: float) -> void:
	var perp := Vector2(-axis.y, axis.x) * half_w
	var a := Vector3(-axis.x * half_len, -axis.y * half_len, 0.0)
	var b := Vector3(perp.x, perp.y, 0.0)
	var c := Vector3(axis.x * half_len, axis.y * half_len, 0.0)
	var d := Vector3(-perp.x, -perp.y, 0.0)
	st.set_normal(Vector3.BACK)
	st.add_vertex(a)
	st.set_normal(Vector3.BACK)
	st.add_vertex(b)
	st.set_normal(Vector3.BACK)
	st.add_vertex(c)
	st.set_normal(Vector3.BACK)
	st.add_vertex(a)
	st.set_normal(Vector3.BACK)
	st.add_vertex(c)
	st.set_normal(Vector3.BACK)
	st.add_vertex(d)


static func _ensure_streak_material() -> void:
	if _streak_mat != null:
		return
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.vertex_color_use_as_albedo = true
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	_streak_mat = mat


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
