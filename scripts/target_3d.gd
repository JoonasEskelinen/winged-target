class_name Target3D
extends Area3D
## Shared hit volume for ducks and drones. Lives on physics layer 2.

var direction: float = 1.0
var lane_z: float = -20.0
var dead: bool = false


func _ready() -> void:
	collision_layer = GameManager.TARGET_LAYER
	collision_mask = 0
	monitoring = false
	monitorable = true
	add_to_group("targets")


func setup(start: Vector3, travel_direction: float, lane: float) -> void:
	direction = travel_direction
	lane_z = lane
	global_position = Vector3(start.x, start.y, lane)


func points_value() -> int:
	if lane_z <= -26.0:
		return 300
	if lane_z <= -18.0:
		return 200
	return 100


func take_hit(_from_blast: bool = false, _hit_position: Vector3 = Vector3.INF) -> bool:
	return false


func disable_hit_detection() -> void:
	dead = true
	set_deferred("monitorable", false)
	set_deferred("collision_layer", 0)
	var shape := get_node_or_null("CollisionShape3D") as CollisionShape3D
	if shape:
		shape.set_deferred("disabled", true)


func crossing_speed(speed_scale: float) -> float:
	var cam := get_viewport().get_camera_3d()
	var distance := absf(lane_z)
	if cam != null:
		distance = absf(lane_z - cam.global_position.z)
	return maxf(distance, 8.0) * speed_scale


func past_exit(velocity_x: float) -> bool:
	var cam := get_viewport().get_camera_3d()
	if cam == null:
		return false
	var limit := half_view_width(cam, global_position.z) + 3.5
	if absf(global_position.x) <= limit:
		return false
	if absf(velocity_x) >= 0.2 and signf(global_position.x) != signf(velocity_x):
		return false
	return true


static func half_view_width(cam: Camera3D, world_z: float) -> float:
	var distance := maxf(absf(world_z - cam.global_position.z), 0.25)
	var viewport_size := cam.get_viewport().get_visible_rect().size
	var aspect := 16.0 / 9.0
	if viewport_size.y > 0.0:
		aspect = viewport_size.x / maxf(viewport_size.y, 1.0)
	var half_angle := tan(deg_to_rad(cam.fov) * 0.5) * distance
	if cam.keep_aspect == Camera3D.KEEP_WIDTH:
		return half_angle
	return half_angle * aspect
