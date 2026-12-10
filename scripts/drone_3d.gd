class_name Drone3D
extends Target3D
## Slow erratic flier. A hit explodes, shakes the camera, and chains into nearby ducks.

const EXPLOSION_SCENE := preload("res://scenes/explosion_vfx.tscn")
const DRONE_SCORE: int = 500

@export var explosion_radius: float = 9.5

@onready var _rotor_a: Node3D = $Visual/RotorA
@onready var _rotor_b: Node3D = $Visual/RotorB
@onready var _glow: OmniLight3D = $Visual/Glow

var _rotor_pivots: Array[Node3D] = []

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
	_mount_model_rotors()
	_enable_body_glow()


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
	GameManager.request_shake(0.9)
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
	global_position.x += _vx * delta
	global_position.y = _base_y + sin(_bob_t * 2.2) * 0.22
	global_position.z = lane_z
	if _rotor_a:
		_rotor_a.rotate_y(delta * 26.0)
	if _rotor_b:
		_rotor_b.rotate_y(-delta * 32.0)
	var spin_sign := 1.0
	for pivot in _rotor_pivots:
		pivot.rotate_y(delta * 28.0 * spin_sign)
		spin_sign = -spin_sign
	if _glow:
		_glow.light_energy = 2.3 + sin(_bob_t * 5.0) * 0.55
	var exit_velocity := _vx if absf(_vx) > 0.2 else _travel_dir
	if past_exit(exit_velocity):
		queue_free()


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


func _enable_body_glow() -> void:
	var body := get_node_or_null("Visual/Model/Body") as MeshInstance3D
	if body == null:
		return
	var source := body.get_active_material(0)
	if source is StandardMaterial3D:
		var mat := (source as StandardMaterial3D).duplicate() as StandardMaterial3D
		mat.emission_enabled = true
		mat.emission = Color(0.25, 0.95, 1.0)
		mat.emission_energy_multiplier = 1.8
		body.set_surface_override_material(0, mat)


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
	var space := get_world_3d().direct_space_state
	var hits: Array = space.intersect_shape(params, 24)
	for hit_result in hits:
		var duck := (hit_result as Dictionary).get("collider") as Duck3D
		if duck:
			duck.take_hit(true)
