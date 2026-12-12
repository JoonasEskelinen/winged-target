extends Node3D
## Spawns ducks and the occasional drone on three Z lanes, just outside the camera frustum.

@export var lanes: Array[float] = [-12.0, -20.0, -28.0]
@export var duck_scene: PackedScene
@export var drone_scene: PackedScene
@export var max_alive: int = 7
@export var min_interval: float = 0.8
@export var max_interval: float = 1.45

const _OPEN_LANE_ALTITUDE := Vector2(2.0, 7.5)
const _BACK_LANE_ALTITUDE := Vector2(5.5, 9.5)
const _DRONE_OPEN_ALTITUDE := Vector2(4.0, 7.5)
const _DRONE_BACK_ALTITUDE := Vector2(6.2, 9.5)
const _FOREST_LINE_Z := -24.0
const _EXPLOSION_SCRIPT := preload("res://scripts/explosion_vfx.gd")

var _wait: float = 0.35
var _drone_lane_index: int = 0


func _ready() -> void:
	GameManager.round_restarted.connect(_on_round_restarted)
	if duck_scene == null:
		push_error("Spawner3D: assign duck_scene.")
		set_process(false)


func _process(delta: float) -> void:
	if GameManager.state != GameManager.RoundState.PLAYING:
		return
	_wait -= delta
	if _wait > 0.0:
		return
	var pace := maxf(GameManager.stage_speed_scale(), 0.5)
	_wait = randf_range(min_interval, max_interval) / pace
	if get_child_count() >= max_alive or lanes.is_empty() or duck_scene == null:
		return
	var spawn_drone := drone_scene != null and not _drone_alive() and randf() < GameManager.stage_drone_chance()
	if spawn_drone:
		_spawn(drone_scene, _next_drone_lane(), true)
	else:
		var lane: float = lanes[randi() % lanes.size()]
		_spawn(duck_scene, lane, false)


func _drone_alive() -> bool:
	for child in get_children():
		if child is Drone3D:
			return true
	return false


func _next_drone_lane() -> float:
	var lane: float = lanes[_drone_lane_index % lanes.size()]
	_drone_lane_index += 1
	return lane


func _spawn(scene: PackedScene, lane: float, high_flight: bool = false) -> void:
	var from_left := randf() < 0.5
	var edge := _edge(lane)
	var altitude := _drone_altitude(lane) if high_flight else _altitude(lane)
	var start := Vector3(-edge if from_left else edge, altitude, lane)
	var travel := 1.0 if from_left else -1.0
	var node := scene.instantiate()
	var target := node as Target3D
	if target == null:
		node.queue_free()
		push_error("Spawner3D expected a Target3D root.")
		return
	add_child(target)
	var pace := GameManager.stage_speed_scale()
	if target is Duck3D:
		var duck := target as Duck3D
		duck.swoop_chance = GameManager.stage_dive_chance()
		duck.swoop_speed = 16.0 * pace
	target.setup(start, travel, lane)
	if target is Duck3D:
		(target as Duck3D)._speed *= pace
	elif target is Drone3D:
		var drone := target as Drone3D
		drone._speed *= pace
		drone._vx = drone._travel_dir * drone._speed


func _edge(lane_z: float) -> float:
	var cam := get_viewport().get_camera_3d()
	if cam == null:
		return 18.0
	return Target3D.half_view_width(cam, lane_z) + 3.0


func _altitude(lane_z: float) -> float:
	# Front and middle lanes stay in front of the woods. The back lane clears the treetops.
	var band := _BACK_LANE_ALTITUDE if lane_z <= _FOREST_LINE_Z else _OPEN_LANE_ALTITUDE
	return randf_range(band.x, band.y)


func _drone_altitude(lane_z: float) -> float:
	var band := _DRONE_BACK_ALTITUDE if lane_z <= _FOREST_LINE_Z else _DRONE_OPEN_ALTITUDE
	return randf_range(band.x, band.y)


func _on_round_restarted() -> void:
	for child in get_children():
		child.queue_free()
	_wait = 0.35
	_drone_lane_index = 0


func prewarm_vfx(parent: Node3D) -> void:
	Duck3D.add_prewarm_nodes(parent)
	Drone3D.add_prewarm_nodes(parent)
	_EXPLOSION_SCRIPT.add_prewarm_nodes(parent)
