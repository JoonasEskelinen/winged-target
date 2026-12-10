class_name Drone3D
extends Target3D
## Erratic mid-air drone. A hit explodes, punches the camera, and chains nearby ducks.

const EXPLOSION_SCENE := preload("res://scenes/explosion_vfx.tscn")
const _PALETTE: Texture2D = preload("res://assets/drone_ColorPalette.png")
const DRONE_SCORE: int = 500

@export var explosion_radius: float = 9.5

@onready var _visual: Node3D = $Visual
@onready var _glow: OmniLight3D = $Visual/Glow
@onready var _beacon: MeshInstance3D = $Visual/Beacon

var _rotor_pivots: Array[Node3D] = []
var _beacon_material: StandardMaterial3D

var _speed: float = 5.0
var _base_y: float = 2.0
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
		_beacon_material = (_beacon.material_override as StandardMaterial3D).duplicate()
		_beacon.material_override = _beacon_material


func setup(start: Vector3, travel_direction: float, lane: float) -> void:
	super.setup(start, travel_direction, lane)
	_base_y = start.y
	_bob_t = randf() * TAU
	_travel_dir = travel_direction
	_speed = crossing_speed(randf_range(0.36, 0.52))
	_vx = _travel_dir * _speed
	_mode = 0
	_mode_time = randf_range(0.8, 1.4)


func take_hit(_from_blast: bool = false) -> bool:
	if dead:
		return false
	disable_hit_detection()
	GameManager.add_score(DRONE_SCORE)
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
	if _mode == 1:
		_vx = move_toward(_vx, 0.0, 12.0 * delta)
	elif _mode == 2:
		_vx = move_toward(_vx, -_travel_dir * _speed * 0.45, 14.0 * delta)
	else:
		_vx = move_toward(_vx, _travel_dir * _speed, 10.0 * delta)
	var bob := sin(_bob_t * 1.8) * 0.3 + sin(_bob_t * 3.3) * 0.06
	global_position.x += _vx * delta
	global_position.y = _base_y + bob
	global_position.z = lane_z
	_bank(delta)
	_spin_rotors(delta)
	_pulse_beacon()
	var exit_velocity := _vx if absf(_vx) > 0.2 else _travel_dir
	if past_exit(exit_velocity):
		queue_free()


func _bank(delta: float) -> void:
	var lean := clampf(-_vx / maxf(_speed, 0.01), -1.0, 1.0)
	var target_roll := deg_to_rad(18.0) * lean
	var target_pitch := sin(_bob_t * 1.7) * deg_to_rad(5.5)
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
				var source := mesh_instance.get_active_material(surface)
				var material := source.duplicate() as StandardMaterial3D if source is StandardMaterial3D else StandardMaterial3D.new()
				material.albedo_texture = _PALETTE
				material.albedo_color = Color.WHITE
				mesh_instance.set_surface_override_material(surface, material)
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
	var roll := randf()
	if roll < 0.22:
		_mode = 1
		_mode_time = randf_range(0.22, 0.55)
	elif roll < 0.38:
		_mode = 2
		_mode_time = randf_range(0.18, 0.32)
	else:
		_mode = 0
		_mode_time = randf_range(0.7, 1.5)


func _explode() -> void:
	var fx := EXPLOSION_SCENE.instantiate() as Node3D
	get_tree().current_scene.add_child(fx)
	fx.global_position = global_position
	_blast_ducks()


func _blast_ducks() -> void:
	var sphere := SphereShape3D.new()
	sphere.radius = explosion_radius
	var params := PhysicsShapeQueryParameters3D.new()
	params.shape = sphere
	params.transform = Transform3D(Basis.IDENTITY, global_position)
	params.collision_mask = GameManager.TARGET_LAYER
	params.collide_with_areas = true
	params.collide_with_bodies = true
	var excluded: Array[RID] = []
	excluded.append(get_rid())
	params.exclude = excluded
	var hits: Array = get_world_3d().direct_space_state.intersect_shape(params, 24)
	for hit_result in hits:
		var duck := (hit_result as Dictionary).get("collider") as Duck3D
		if duck:
			duck.take_hit(true)


func _punch_explosion() -> void:
	var rig := get_tree().root.find_child("CameraRig", true, false)
	if rig and rig.has_method("punch_explosion"):
		rig.punch_explosion()
	else:
		GameManager.request_shake(1.0)
