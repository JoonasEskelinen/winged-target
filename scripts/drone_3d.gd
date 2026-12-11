class_name Drone3D
extends Target3D
## Erratic mid-air drone. A hit explodes, punches the camera, and chains nearby ducks.

const EXPLOSION_SCENE := preload("res://scenes/explosion_vfx.tscn")
const _PALETTE: Texture2D = preload("res://assets/drone_ColorPalette.png")
const DRONE_SCORE: int = 500

@export var explosion_radius: float = 9.5

@export_group("Flight")
## How far a waypoint may climb or dive from the spawn altitude, in meters.
@export_range(0.0, 8.0, 0.05) var vertical_amplitude: float = 2.4
## How quickly the drone changes altitude. Darting multiplies this.
@export_range(0.15, 4.0, 0.05) var vertical_speed: float = 1.15
## How far a waypoint may push in or pull back from the spawn lane, in meters.
@export_range(0.0, 8.0, 0.05) var depth_weave_amplitude: float = 3.25
## How quickly the drone changes depth. Darting multiplies this.
@export_range(0.05, 4.0, 0.05) var depth_weave_speed: float = 1.05

const _CAMERA_Z := -9.5
const _FAR_Z := -42.0
const _FOREST_Z := -24.0

@onready var _visual: Node3D = $Visual
@onready var _glow: OmniLight3D = $Visual/Glow
@onready var _beacon: MeshInstance3D = $Visual/Beacon

static var _palette_mats: Dictionary = {}
static var _shared_beacon_mat: StandardMaterial3D
static var _blast_sphere: SphereShape3D

var _rotor_pivots: Array[Node3D] = []
var _beacon_material: StandardMaterial3D

var _speed: float = 5.0
var _base_y: float = 2.0
var _flight_y: float = 2.0
var _flight_z: float = -20.0
var _target_y: float = 2.0
var _target_z: float = -20.0
var _bob_t: float = 0.0
var _vx: float = 0.0
var _travel_dir: float = 1.0
var _mode: int = 0
var _mode_time: float = 0.8


func _ready() -> void:
	super._ready()
	add_to_group("drones")
	_apply_palette()
	_mount_model_rotors()
	if _beacon and _beacon.material_override is StandardMaterial3D:
		if _shared_beacon_mat == null:
			_shared_beacon_mat = (_beacon.material_override as StandardMaterial3D).duplicate() as StandardMaterial3D
		_beacon_material = _shared_beacon_mat
		_beacon.material_override = _beacon_material


func setup(start: Vector3, travel_direction: float, lane: float) -> void:
	super.setup(start, travel_direction, lane)
	_base_y = start.y
	_flight_y = start.y
	_flight_z = lane
	_bob_t = randf() * TAU
	_travel_dir = travel_direction
	_speed = crossing_speed(randf_range(0.36, 0.52))
	_vx = _travel_dir * _speed
	_mode = 0
	_mode_time = randf_range(0.85, 1.45)
	_choose_waypoint()


func take_hit(_from_blast: bool = false, hit_position: Vector3 = Vector3.INF) -> bool:
	if dead:
		return false
	disable_hit_detection()
	var impact_pos := hit_position if hit_position.is_finite() else global_position
	GameManager.register_kill(DRONE_SCORE, impact_pos, "BOOM!", Color(1.0, 0.52, 0.18))
	_punch_explosion()
	_explode()
	queue_free()
	return true


func _physics_process(delta: float) -> void:
	if dead:
		return
	_bob_t += delta
	_mode_time -= delta
	if _mode_time <= 0.0:
		_pick_mode()
	var depth_scale := 0.0
	if _mode == 1:
		_vx = move_toward(_vx, 0.0, 12.0 * delta)
	elif _mode == 2:
		_vx = move_toward(_vx, _travel_dir * _speed * 1.15, 16.0 * delta)
		depth_scale = 2.4
	else:
		_vx = move_toward(_vx, _travel_dir * _speed, 10.0 * delta)
		depth_scale = 1.0
	var prev_y := _flight_y
	var prev_z := _flight_z
	var y_step := vertical_amplitude * vertical_speed * depth_scale * delta
	var z_step := depth_weave_amplitude * depth_weave_speed * depth_scale * delta
	var goal_y := _target_y
	var goal_z := _target_z
	if _mode == 0:
		goal_y += sin(_bob_t * vertical_speed * 0.65) * vertical_amplitude * 0.28
		goal_z += sin(_bob_t * depth_weave_speed * 0.55 + 1.3) * depth_weave_amplitude * 0.22
	_flight_z = _clamp_z(move_toward(_flight_z, goal_z, z_step))
	_flight_y = _clamp_flight_y(move_toward(_flight_y, goal_y, y_step), _flight_z)
	var bob := sin(_bob_t * 1.8) * 0.1 + sin(_bob_t * 3.3) * 0.035
	if _mode == 1:
		bob *= 1.8
	global_position.x += _vx * delta
	global_position.y = _clamp_flight_y(_flight_y + bob, _flight_z)
	global_position.z = _flight_z
	var vy := (_flight_y - prev_y) / maxf(delta, 0.0001)
	var vz := (_flight_z - prev_z) / maxf(delta, 0.0001)
	_bank(delta, vy, vz)
	_spin_rotors(delta)
	_pulse_beacon()
	var exit_velocity := _vx if absf(_vx) > 0.2 else _travel_dir
	if past_exit(exit_velocity):
		queue_free()


func _bank(delta: float, velocity_y: float, velocity_z: float) -> void:
	var lean := clampf(-_vx / maxf(_speed, 0.01), -1.0, 1.0)
	var target_roll := deg_to_rad(20.0) * lean
	# Nose points +Z. Positive pitch tips that nose down, into +Z motion and out of a climb.
	var target_pitch := clampf(-velocity_y * 0.1 + velocity_z * 0.08, deg_to_rad(-16.0), deg_to_rad(16.0))
	var blend := 1.0 - exp(-7.0 * delta)
	_visual.rotation.z = lerp_angle(_visual.rotation.z, target_roll, blend)
	_visual.rotation.x = lerp_angle(_visual.rotation.x, target_pitch, blend)


func _spin_rotors(delta: float) -> void:
	var spin_sign := 1.0
	for pivot in _rotor_pivots:
		pivot.rotate_y(delta * 28.0 * spin_sign)
		spin_sign = -spin_sign


func _pulse_beacon() -> void:
	var wave := sin(_bob_t * 6.8) * 0.5 + 0.5
	var pulse := clampf(wave, 0.0, 1.0)
	pulse *= pulse
	if _glow:
		_glow.light_energy = lerpf(0.3, 7.5, pulse)
	if _beacon:
		_beacon.scale = Vector3.ONE * lerpf(0.8, 1.28, pulse)
	if _beacon_material:
		_beacon_material.emission_energy_multiplier = lerpf(1.4, 12.0, pulse)


func _apply_palette() -> void:
	var model := get_node_or_null("Visual/Model")
	if model:
		_paint_meshes(model)


func _paint_meshes(node: Node) -> void:
	if node is MeshInstance3D:
		var mesh_instance := node as MeshInstance3D
		var source_mesh := mesh_instance.mesh
		if source_mesh:
			for surface in source_mesh.get_surface_count():
				mesh_instance.set_surface_override_material(surface, _get_cached_surface_material(mesh_instance, surface))
	for child in node.get_children():
		_paint_meshes(child)


func _mount_model_rotors() -> void:
	var model := get_node_or_null("Visual/Model")
	if model == null:
		return
	var rotors: Array[MeshInstance3D] = []
	for child in model.get_children():
		if child is MeshInstance3D and str(child.name).begins_with("Rotor"):
			rotors.append(child)
	for mesh in rotors:
		var pivot := Node3D.new()
		pivot.name = "%sHub" % mesh.name
		pivot.position = mesh.get_aabb().get_center()
		model.add_child(pivot)
		mesh.reparent(pivot)
		_rotor_pivots.append(pivot)


func _pick_mode() -> void:
	# Cruise, pause in place, then dart to a new altitude and depth.
	if _mode == 0:
		_mode = 1
		_mode_time = randf_range(0.34, 0.68)
		_choose_waypoint()
	elif _mode == 1:
		_mode = 2
		_mode_time = randf_range(0.32, 0.56)
	else:
		_mode = 0
		_mode_time = randf_range(0.85, 1.55)


func _choose_waypoint() -> void:
	var y := _base_y + randf_range(-vertical_amplitude, vertical_amplitude)
	var z := lane_z + randf_range(-depth_weave_amplitude, depth_weave_amplitude)
	z = _clamp_z(z)
	_target_z = z
	_target_y = _clamp_flight_y(y, z)


func _clamp_z(z: float) -> float:
	return clampf(z, _FAR_Z, _CAMERA_Z)


func _clamp_flight_y(y: float, z: float) -> float:
	var deep := clampf(inverse_lerp(-18.0, _FOREST_Z, z), 0.0, 1.0)
	var floor_y := lerpf(3.6, 6.2, deep)
	var ceil_y := lerpf(11.5, 13.0, deep)
	return clampf(y, floor_y, ceil_y)


func _explode() -> void:
	var fx := EXPLOSION_SCENE.instantiate() as Node3D
	get_tree().current_scene.add_child(fx)
	fx.global_position = global_position
	_blast_ducks()


func _blast_ducks() -> void:
	if _blast_sphere == null:
		_blast_sphere = SphereShape3D.new()
		_blast_sphere.radius = explosion_radius
	var params := PhysicsShapeQueryParameters3D.new()
	params.shape = _blast_sphere
	params.transform = Transform3D(Basis.IDENTITY, global_position)
	params.collision_mask = GameManager.TARGET_LAYER
	params.collide_with_areas = true
	params.collide_with_bodies = true
	var excluded: Array[RID] = []
	excluded.append(get_rid())
	params.exclude = excluded
	var hits: Array = get_world_3d().direct_space_state.intersect_shape(params, 24)
	for hit_result: Variant in hits:
		var hit_dict := hit_result as Dictionary
		if hit_dict.is_empty():
			continue
		var duck: Duck3D = hit_dict.get("collider") as Duck3D
		if duck:
			duck.take_hit(true)


func _punch_explosion() -> void:
	var rig := get_tree().root.find_child("CameraRig", true, false)
	if rig and rig.has_method("punch_explosion"):
		rig.punch_explosion()
	else:
		GameManager.request_shake(1.0)


static func ensure_shared_resources() -> void:
	if not _palette_mats.is_empty() and _shared_beacon_mat != null:
		return
	var drone_scene := load("res://scenes/drone_3d.tscn") as PackedScene
	if drone_scene == null:
		return
	var tmp := drone_scene.instantiate()
	if _shared_beacon_mat == null:
		var beacon := tmp.get_node_or_null("Visual/Beacon") as MeshInstance3D
		if beacon and beacon.material_override is StandardMaterial3D:
			_shared_beacon_mat = (beacon.material_override as StandardMaterial3D).duplicate() as StandardMaterial3D
	var model := tmp.get_node_or_null("Visual/Model")
	if model and _palette_mats.is_empty():
		_cache_model_materials(model)
	tmp.free()


static func _cache_model_materials(node: Node) -> void:
	if node is MeshInstance3D:
		var mesh_instance := node as MeshInstance3D
		var source_mesh := mesh_instance.mesh
		if source_mesh:
			for surface in source_mesh.get_surface_count():
				_get_cached_surface_material(mesh_instance, surface)
	for child in node.get_children():
		_cache_model_materials(child)


static func _get_cached_surface_material(mesh_instance: MeshInstance3D, surface: int) -> Material:
	var cached: Material = _palette_mats.get(surface, null)
	if cached != null:
		return cached
	var source := mesh_instance.get_active_material(surface)
	var mat := source.duplicate() as StandardMaterial3D if source is StandardMaterial3D else StandardMaterial3D.new()
	mat.albedo_texture = _PALETTE
	mat.albedo_color = Color.WHITE
	_palette_mats[surface] = mat
	return mat


static func add_prewarm_nodes(parent: Node3D) -> void:
	ensure_shared_resources()
	var quad := BoxMesh.new()
	quad.size = Vector3.ONE
	for key: Variant in _palette_mats.keys():
		var mat: Material = _palette_mats[key]
		if mat:
			var mi := MeshInstance3D.new()
			mi.mesh = quad
			mi.material_override = mat
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			parent.add_child(mi)
	if _shared_beacon_mat:
		var bmi := MeshInstance3D.new()
		bmi.mesh = quad
		bmi.material_override = _shared_beacon_mat
		bmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		parent.add_child(bmi)
