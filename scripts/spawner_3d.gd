extends Node3D
## Spawns ducks and the occasional drone on three Z lanes, just outside the camera frustum.

@export var lanes: Array[float] = [-12.0, -20.0, -28.0]
@export var duck_scene: PackedScene
@export var drone_scene: PackedScene
@export_range(0.0, 1.0, 0.01) var drone_chance: float = 0.18
@export var max_alive: int = 7
@export var min_interval: float = 0.8
@export var max_interval: float = 1.45

var _wait: float = 0.45


func _ready() -> void:
	if duck_scene == null:
		push_error("Spawner3D: assign duck_scene.")
		set_process(false)


func _process(delta: float) -> void:
	_wait -= delta
	if _wait > 0.0:
		return
	_wait = randf_range(min_interval, max_interval)
	if get_child_count() >= max_alive or lanes.is_empty() or duck_scene == null:
		return
	var lane: float = lanes[randi() % lanes.size()]
	var spawn_drone := drone_scene != null and not _drone_alive() and randf() < drone_chance
	var scene := drone_scene if spawn_drone else duck_scene
	_spawn(scene, lane)


func _drone_alive() -> bool:
	for child in get_children():
		if child is Drone3D:
			return true
	return false


func _spawn(scene: PackedScene, lane: float) -> void:
	var from_left := randf() < 0.5
	var edge := _edge(lane)
	var start := Vector3(-edge if from_left else edge, _altitude(lane), lane)
	var travel := 1.0 if from_left else -1.0
	var node := scene.instantiate()
	var target := node as Target3D
	if target == null:
		node.queue_free()
		push_error("Spawner3D expected a Target3D root.")
		return
	add_child(target)
	target.setup(start, travel, lane)


func _edge(lane_z: float) -> float:
	var cam := get_viewport().get_camera_3d()
	if cam == null:
		return 18.0
	return Target3D.half_view_width(cam, lane_z) + 3.0


func _altitude(lane_z: float) -> float:
	var cam := get_viewport().get_camera_3d()
	var cam_y := 1.75
	var cam_z := 6.0
	if cam:
		cam_y = cam.global_position.y
		cam_z = cam.global_position.z
	var distance := maxf(absf(lane_z - cam_z), 0.25)
	var angle := deg_to_rad(randf_range(4.0, 16.0))
	return cam_y + tan(angle) * distance
