class_name Duck3D
extends Target3D
## Crosses its Z lane on a sine bob. On hit, drops with gravity and spin.

const FALL_GRAVITY: float = 17.0
const DESPAWN_Y: float = -10.0

@onready var _visual: Node3D = $Visual

var _speed: float = 8.0
var _base_y: float = 2.0
var _bob_amp: float = 0.35
var _bob_freq: float = 2.0
var _time: float = 0.0
var _velocity: Vector3 = Vector3.ZERO
var _spin: Vector3 = Vector3.ZERO


func _ready() -> void:
	super._ready()
	add_to_group("ducks")
	_enable_vertex_colors()


func setup(start: Vector3, travel_direction: float, lane: float) -> void:
	super.setup(start, travel_direction, lane)
	_base_y = start.y
	_time = randf() * TAU
	_bob_amp = randf_range(0.22, 0.48)
	_bob_freq = randf_range(1.6, 2.5)
	_speed = crossing_speed(randf_range(0.82, 1.05))
	_visual.rotation.y = PI if travel_direction < 0.0 else 0.0


func take_hit(from_blast: bool = false) -> bool:
	if dead:
		return false
	disable_hit_detection()
	var bonus := 50 if from_blast else 0
	GameManager.add_score(points_value() + bonus)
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
	else:
		_fly(delta)


func _fly(delta: float) -> void:
	_time += delta
	global_position.x += direction * _speed * delta
	global_position.y = _base_y + sin(_time * _bob_freq) * _bob_amp
	global_position.z = lane_z
	_visual.rotation.z = sin(_time * _bob_freq) * 0.12
	if past_exit(direction * _speed):
		queue_free()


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
