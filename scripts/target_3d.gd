class_name Target3D
extends Area3D
## Shared hit volume for ducks and drones. Lives on physics layer 2.

const DEFAULT_CAMERA_POS := Vector3(0.0, 1.75, 6.0)
const MIN_SCORE_DISTANCE: float = 4.0
const MAX_SCORE_DISTANCE: float = 46.0
const MIN_DISTANCE_POINTS: int = 50
const MAX_DISTANCE_POINTS: int = 500
const DISTANCE_SCORE_CURVE: float = 1.45
const DISTANCE_SCORE_STEP: int = 10
const LONG_SHOT_DISTANCE: float = 34.0
const CLOSE_SHOT_DISTANCE: float = 12.0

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


func distance_to_camera(world_pos: Vector3 = Vector3.INF) -> float:
	var target_pos: Vector3 = world_pos if world_pos.is_finite() else global_position
	var vp: Viewport = get_viewport() if is_inside_tree() else null
	var cam: Camera3D = vp.get_camera_3d() if vp != null else null
	var origin: Vector3 = cam.global_position if cam != null else DEFAULT_CAMERA_POS
	return origin.distance_to(target_pos)


static func points_for_distance(distance: float) -> int:
	var t: float = clampf((distance - MIN_SCORE_DISTANCE) / (MAX_SCORE_DISTANCE - MIN_SCORE_DISTANCE), 0.0, 1.0)
	var raw: float = lerpf(float(MIN_DISTANCE_POINTS), float(MAX_DISTANCE_POINTS), pow(t, DISTANCE_SCORE_CURVE))
	return roundi(raw / float(DISTANCE_SCORE_STEP)) * DISTANCE_SCORE_STEP


func points_value() -> int:
	return points_for_distance(distance_to_camera(global_position))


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
	var limit := half_view_width(cam, global_position.z, 68.0) + 3.5
	if absf(global_position.x) <= limit:
		return false
	if absf(velocity_x) >= 0.2 and signf(global_position.x) != signf(velocity_x):
		return false
	return true


static func half_view_width(cam: Camera3D, world_z: float, min_fov: float = 0.0) -> float:
	var distance := maxf(absf(world_z - cam.global_position.z), 0.25)
	var viewport_size := cam.get_viewport().get_visible_rect().size
	var aspect := 16.0 / 9.0
	if viewport_size.y > 0.0:
		aspect = viewport_size.x / maxf(viewport_size.y, 1.0)
	var effective_fov := maxf(cam.fov, min_fov)
	var half_angle := tan(deg_to_rad(effective_fov) * 0.5) * distance
	if cam.keep_aspect == Camera3D.KEEP_WIDTH:
		return half_angle
	return half_angle * aspect
