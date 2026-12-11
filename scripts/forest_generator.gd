@tool
extends Node3D
## Stylized forest. Positions are world-space, so keep this node at the origin.
## The shot lane (Z > -24) stays open except for a few edge framing trees.

const _CLEAR_Z: float = -24.0
const _FRAME_SPOTS: Array[Vector3] = [
	Vector3(-16.0, 0.0, -14.0),
	Vector3(16.0, 0.0, -14.0),
	Vector3(19.5, 0.0, -14.0),
]

@export_range(0, 600, 1) var tree_count: int = 180:
	set(value):
		tree_count = clampi(value, 0, 600)
		_queue_rebuild()

## Closest trees, in world Z. Pulled back to -24 so the foreground stays shootable.
@export var min_z: float = -25.0:
	set(value):
		min_z = value
		_queue_rebuild()

## Farthest trees, in world Z.
@export var max_z: float = -90.0:
	set(value):
		max_z = value
		_queue_rebuild()

## Half-width of the woods on X.
@export var spread_x: float = 75.0:
	set(value):
		spread_x = maxf(value, 1.0)
		_queue_rebuild()

## Random scale for pines and broadleaf trees. 1.0 tops out around Y = 3.9.
@export var tree_scale_range: Vector2 = Vector2(0.95, 1.32):
	set(value):
		tree_scale_range = value
		_queue_rebuild()

@export_range(0, 400, 1) var bush_count: int = 80:
	set(value):
		bush_count = clampi(value, 0, 400)
		_queue_rebuild()

@export_range(0, 200, 1) var boulder_count: int = 40:
	set(value):
		boulder_count = clampi(value, 0, 200)
		_queue_rebuild()

## 0 hides them. Spots are the side frames at Z = -14.
@export_range(0, 3, 1) var frame_tree_count: int = 3:
	set(value):
		frame_tree_count = clampi(value, 0, 3)
		_queue_rebuild()

@export var forest_seed: int = 7:
	set(value):
		forest_seed = value
		_queue_rebuild()

@export_range(0.0, 0.3, 0.005) var wind_sway_strength: float = 0.09:
	set(value):
		wind_sway_strength = maxf(value, 0.0)
		_queue_rebuild()

@export_range(0.1, 4.0, 0.05) var wind_sway_speed: float = 1.35:
	set(value):
		wind_sway_speed = maxf(value, 0.1)
		_queue_rebuild()

static var _foliage_shader: Shader

var _rebuild_queued: bool = false


func _ready() -> void:
	_queue_rebuild()


func _exit_tree() -> void:
	_rebuild_queued = false


func _queue_rebuild() -> void:
	if not is_inside_tree() or _rebuild_queued:
		return
	_rebuild_queued = true
	_rebuild.call_deferred()


func _rebuild() -> void:
	_rebuild_queued = false
	if not is_inside_tree():
		return
	var leftover := get_children()
	for child in leftover:
		remove_child(child)
		child.free()

	var rng := RandomNumberGenerator.new()
	rng.seed = forest_seed
	var pine_mat := _foliage_mat(Color(0.09, 0.28, 0.14), wind_sway_strength, 0.9, 2.6)
	var leaf_mat := _foliage_mat(Color(0.2, 0.42, 0.16), wind_sway_strength * 0.92, 1.2, 2.4)
	var bush_mat := _foliage_mat(Color(0.28, 0.46, 0.18), wind_sway_strength * 0.35, 0.12, 0.65)
	var trunk_mat := _mat(Color(0.4, 0.24, 0.12))
	var rock_mat := _mat(Color(0.46, 0.43, 0.38))

	var pines: Array[Transform3D] = []
	var leaves: Array[Transform3D] = []
	var occupied: Array[Vector2] = []
	for _i in tree_count:
		var scale := rng.randf_range(_scale_min(), _scale_max())
		var spot := _sample_spot(rng, occupied, 3.1)
		var xform := _placed(spot, rng.randf_range(0.0, TAU), scale)
		if rng.randf() < 0.56:
			pines.append(xform)
		else:
			leaves.append(xform)

	for frame_index in frame_tree_count:
		var spot := _FRAME_SPOTS[frame_index]
		var xform := _placed(spot, rng.randf_range(-0.4, 0.4), rng.randf_range(1.12, 1.28))
		if frame_index == 1:
			leaves.append(xform)
		else:
			pines.append(xform)

	var bushes: Array[Transform3D] = []
	for _i in bush_count:
		var spot := _sample_spot(rng, occupied, 1.6)
		bushes.append(_placed(spot, rng.randf_range(0.0, TAU), rng.randf_range(0.75, 1.35)))

	var rocks: Array[Transform3D] = []
	for _i in boulder_count:
		var spot := _sample_spot(rng, occupied, 2.0)
		var yaw := rng.randf_range(0.0, TAU)
		var squash := Vector3(rng.randf_range(0.85, 1.45), rng.randf_range(0.55, 0.95), rng.randf_range(0.8, 1.35))
		rocks.append(_placed(spot, yaw, 1.0, squash))

	_add_instances("Pines", _pine_mesh(trunk_mat, pine_mat), pines)
	_add_instances("Broadleaf", _broadleaf_mesh(trunk_mat, leaf_mat), leaves)
	_add_instances("Bushes", _bush_mesh(bush_mat, trunk_mat), bushes)
	_add_instances("Boulders", _boulder_mesh(rock_mat), rocks)


func _scale_min() -> float:
	return minf(tree_scale_range.x, tree_scale_range.y)


func _scale_max() -> float:
	return maxf(tree_scale_range.x, tree_scale_range.y)


func _z_bounds() -> Vector2:
	var close_edge := minf(min_z, _CLEAR_Z)
	return Vector2(minf(close_edge, max_z), maxf(close_edge, max_z))


func _sample_spot(rng: RandomNumberGenerator, occupied: Array[Vector2], spacing: float) -> Vector3:
	var bounds := _z_bounds()
	var half_x := maxf(spread_x, 1.0)
	var chosen := Vector2(rng.randf_range(-half_x, half_x), rng.randf_range(bounds.x, bounds.y))
	for _attempt in 10:
		var candidate := Vector2(rng.randf_range(-half_x, half_x), rng.randf_range(bounds.x, bounds.y))
		var clear := true
		for other in occupied:
			if other.distance_to(candidate) < spacing:
				clear = false
				break
		if clear:
			chosen = candidate
			break
	occupied.append(chosen)
	return Vector3(chosen.x, 0.0, chosen.y)


func _placed(spot: Vector3, yaw: float, uniform: float, extra_scale: Vector3 = Vector3.ONE) -> Transform3D:
	var basis := Basis(Vector3.UP, yaw).scaled(extra_scale * uniform)
	return Transform3D(basis, spot)


func _add_instances(node_name: String, mesh: ArrayMesh, xforms: Array[Transform3D]) -> void:
	if xforms.is_empty():
		return
	var multi := MultiMesh.new()
	multi.transform_format = MultiMesh.TRANSFORM_3D
	multi.mesh = mesh
	multi.instance_count = xforms.size()
	for index in xforms.size():
		multi.set_instance_transform(index, xforms[index])
	var instance := MultiMeshInstance3D.new()
	instance.name = node_name
	instance.multimesh = multi
	instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	instance.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
	instance.extra_cull_margin = 4.0
	add_child(instance)


func _pine_mesh(trunk_mat: Material, foliage_mat: Material) -> ArrayMesh:
	var mesh := ArrayMesh.new()
	_append(mesh, _cylinder(0.16, 0.11, 1.25, 6), _lift(0.625))
	_append(mesh, _cone(1.15, 1.65, 7), _lift(1.675))
	_append(mesh, _cone(0.82, 1.4, 7), _lift(2.4))
	_append(mesh, _cone(0.48, 1.15, 6), _lift(3.125))
	mesh.surface_set_material(0, trunk_mat)
	mesh.surface_set_material(1, foliage_mat)
	mesh.surface_set_material(2, foliage_mat)
	mesh.surface_set_material(3, foliage_mat)
	return mesh


func _broadleaf_mesh(trunk_mat: Material, foliage_mat: Material) -> ArrayMesh:
	var mesh := ArrayMesh.new()
	_append(mesh, _cylinder(0.15, 0.1, 1.5, 6), _lift(0.75))
	_append(mesh, _sphere(0.92, 8, 5), _lift(2.45))
	_append(mesh, _sphere(0.62, 7, 4), Transform3D(Basis.IDENTITY, Vector3(0.62, 2.35, 0.18)))
	_append(mesh, _sphere(0.58, 7, 4), Transform3D(Basis.IDENTITY, Vector3(-0.55, 2.28, -0.16)))
	_append(mesh, _sphere(0.5, 6, 4), Transform3D(Basis.IDENTITY, Vector3(0.08, 3.35, 0.05)))
	mesh.surface_set_material(0, trunk_mat)
	for surface in range(1, mesh.get_surface_count()):
		mesh.surface_set_material(surface, foliage_mat)
	return mesh


func _bush_mesh(foliage_mat: Material, twig_mat: Material) -> ArrayMesh:
	var mesh := ArrayMesh.new()
	var wedge := PrismMesh.new()
	wedge.size = Vector3(0.72, 0.34, 0.58)
	_append(mesh, wedge, _lift(0.17))
	_append(mesh, _sphere(0.34, 6, 4), Transform3D(Basis.IDENTITY, Vector3(0.0, 0.36, 0.0)))
	_append(mesh, _sphere(0.26, 6, 3), Transform3D(Basis.IDENTITY, Vector3(0.28, 0.3, 0.08)))
	mesh.surface_set_material(0, twig_mat)
	mesh.surface_set_material(1, foliage_mat)
	mesh.surface_set_material(2, foliage_mat)
	return mesh


func _boulder_mesh(rock_mat: Material) -> ArrayMesh:
	var mesh := ArrayMesh.new()
	var chunk := PrismMesh.new()
	chunk.size = Vector3(0.7, 0.38, 0.55)
	_append(mesh, _sphere(0.52, 6, 4), Transform3D(Basis.from_scale(Vector3(1.25, 0.72, 1.05)), Vector3(0.0, 0.36, 0.0)))
	_append(mesh, _sphere(0.3, 5, 3), Transform3D(Basis.IDENTITY, Vector3(0.38, 0.28, 0.12)))
	_append(mesh, chunk, Transform3D(Basis(Vector3.UP, 0.6), Vector3(-0.22, 0.16, 0.08)))
	for surface in mesh.get_surface_count():
		mesh.surface_set_material(surface, rock_mat)
	return mesh


func _append(target: ArrayMesh, source: Mesh, xform: Transform3D) -> void:
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	tool.append_from(source, 0, xform)
	tool.commit(target)


func _cylinder(bottom_radius: float, top_radius: float, height: float, sides: int) -> CylinderMesh:
	var mesh := CylinderMesh.new()
	mesh.bottom_radius = bottom_radius
	mesh.top_radius = top_radius
	mesh.height = height
	mesh.radial_segments = sides
	mesh.rings = 1
	return mesh


func _cone(radius: float, height: float, sides: int) -> CylinderMesh:
	return _cylinder(radius, 0.03, height, sides)


func _sphere(radius: float, segments: int, rings: int) -> SphereMesh:
	var mesh := SphereMesh.new()
	mesh.radius = radius
	mesh.height = radius * 2.0
	mesh.radial_segments = segments
	mesh.rings = rings
	return mesh


func _lift(height: float) -> Transform3D:
	return Transform3D(Basis.IDENTITY, Vector3(0.0, height, 0.0))


func _mat(color: Color) -> StandardMaterial3D:
	var material := StandardMaterial3D.new()
	material.albedo_color = color
	material.roughness = 1.0
	material.metallic = 0.0
	material.specular_mode = BaseMaterial3D.SPECULAR_DISABLED
	return material


func _foliage_mat(color: Color, sway_strength: float, height_start: float, height_span: float) -> ShaderMaterial:
	if _foliage_shader == null:
		var shader := Shader.new()
		shader.code = """
shader_type spatial;
render_mode specular_disabled;

uniform vec4 albedo_color : source_color = vec4(0.2, 0.42, 0.16, 1.0);
uniform float sway_strength = 0.09;
uniform float sway_speed = 1.35;
uniform float height_start = 0.9;
uniform float height_span = 2.6;

void vertex() {
	vec3 world_origin = MODEL_MATRIX[3].xyz;
	float h = clamp((VERTEX.y - height_start) / max(height_span, 0.01), 0.0, 1.0);
	float weight = h * h;
	float phase = world_origin.x * 0.13 + world_origin.z * 0.09 + VERTEX.x * 0.35;
	float gust = sin(TIME * sway_speed + phase) * 0.68 + sin(TIME * sway_speed * 1.9 + phase * 1.4) * 0.32;
	vec3 world_wind = vec3(
		gust * sway_strength * weight,
		0.0,
		sin(TIME * sway_speed * 0.8 + phase) * sway_strength * 0.28 * weight
	);
	VERTEX += inverse(mat3(MODEL_MATRIX)) * world_wind;
}

void fragment() {
	ALBEDO = albedo_color.rgb;
	ROUGHNESS = 1.0;
	METALLIC = 0.0;
}
"""
		_foliage_shader = shader
	var material := ShaderMaterial.new()
	material.shader = _foliage_shader
	material.set_shader_parameter("albedo_color", color)
	material.set_shader_parameter("sway_strength", sway_strength)
	material.set_shader_parameter("sway_speed", wind_sway_speed)
	material.set_shader_parameter("height_start", height_start)
	material.set_shader_parameter("height_span", height_span)
	return material
