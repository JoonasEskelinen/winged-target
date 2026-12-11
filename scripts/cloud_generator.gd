@tool
extends Node3D
## Flat-shaded low-poly clouds high in the sky that drift smoothly and wrap at the horizon.

@export_range(4, 24, 1) var cloud_count: int = 12:
	set(value):
		cloud_count = clampi(value, 4, 24)
		_queue_rebuild()

@export var height_range: Vector2 = Vector2(28.0, 46.0):
	set(value):
		height_range = value
		_queue_rebuild()

@export var depth_range: Vector2 = Vector2(-45.0, -145.0):
	set(value):
		depth_range = value
		_queue_rebuild()

@export var drift_speed_range: Vector2 = Vector2(0.9, 2.2):
	set(value):
		drift_speed_range = value
		_queue_rebuild()

@export var cloud_seed: int = 19:
	set(value):
		cloud_seed = value
		_queue_rebuild()

var _rebuild_queued: bool = false
var _clouds: Array[Dictionary] = []
var _time: float = 0.0


func _ready() -> void:
	_queue_rebuild()


func _exit_tree() -> void:
	_rebuild_queued = false


func _process(delta: float) -> void:
	if Engine.is_editor_hint() or _clouds.is_empty():
		return
	_time += delta
	for entry in _clouds:
		var node: Node3D = entry["node"]
		var wrap_x: float = entry["wrap_half_x"]
		var speed: float = entry["speed"]
		var base_y: float = entry["base_y"]
		var phase: float = entry["bob_phase"]
		node.position.x += speed * delta
		if node.position.x > wrap_x:
			node.position.x = -wrap_x
		node.position.y = base_y + sin(_time * 0.25 + phase) * 0.22


func _queue_rebuild() -> void:
	if not is_inside_tree() or _rebuild_queued:
		return
	_rebuild_queued = true
	_rebuild.call_deferred()


func _rebuild() -> void:
	_rebuild_queued = false
	if not is_inside_tree():
		return
	_clouds.clear()
	for child in get_children():
		remove_child(child)
		child.free()

	var rng := RandomNumberGenerator.new()
	rng.seed = cloud_seed
	var mat := _cloud_material()

	var z_min := minf(depth_range.x, depth_range.y)
	var z_max := maxf(depth_range.x, depth_range.y)
	var y_min := minf(height_range.x, height_range.y)
	var y_max := maxf(height_range.x, height_range.y)
	var s_min := maxf(minf(drift_speed_range.x, drift_speed_range.y), 0.1)
	var s_max := maxf(maxf(drift_speed_range.x, drift_speed_range.y), s_min)

	for i in cloud_count:
		var t := (float(i) + rng.randf_range(0.15, 0.85)) / float(cloud_count)
		var z := lerpf(z_max, z_min, t)
		var wrap_half_x := absf(z - 6.0) * 1.65 + 24.0
		var x_frac := fposmod((float(i) * 0.6180339887 + rng.randf_range(-0.08, 0.08)), 1.0)
		var x := lerpf(-wrap_half_x, wrap_half_x, x_frac)
		var y := rng.randf_range(y_min, y_max)

		var puff_count := rng.randi_range(3, 5)
		var mesh := _build_cloud_mesh(rng, puff_count, mat)

		var cloud := MeshInstance3D.new()
		cloud.name = "Cloud%d" % i
		cloud.mesh = mesh
		cloud.position = Vector3(x, y, z)
		cloud.rotation.y = rng.randf_range(-0.22, 0.22)
		cloud.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		cloud.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
		add_child(cloud)

		var depth_factor := clampf(inverse_lerp(z_min, z_max, z), 0.25, 1.0)
		_clouds.append({
			"node": cloud,
			"base_y": y,
			"speed": rng.randf_range(s_min, s_max) * lerpf(0.75, 1.15, depth_factor),
			"wrap_half_x": wrap_half_x,
			"bob_phase": rng.randf_range(0.0, TAU),
		})


func _build_cloud_mesh(rng: RandomNumberGenerator, puff_count: int, mat: Material) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)

	# Central dome puff + flanking puffs create overlapping flat-shaded low-poly silhouettes.
	_append_puff(st, Vector3(0.0, 0.35, 0.0), Vector3(rng.randf_range(4.4, 6.2), rng.randf_range(2.3, 3.4), rng.randf_range(3.2, 4.8)), 7, 4)

	var side_puffs := puff_count - 1
	for p in side_puffs:
		var side := -1.0 if (p % 2 == 0) else 1.0
		var tier := floori(float(p) / 2.0) + 1
		var offset := Vector3(
			side * (3.2 * float(tier) + rng.randf_range(0.0, 1.6)),
			rng.randf_range(-0.7, 0.25),
			rng.randf_range(-1.4, 1.4)
		)
		var puff_scale := Vector3(
			rng.randf_range(3.2, 5.2),
			rng.randf_range(1.8, 2.8),
			rng.randf_range(2.6, 4.2)
		)
		_append_puff(st, offset, puff_scale, 6, 3)

	var mesh := st.commit()
	if mesh.get_surface_count() > 0:
		mesh.surface_set_material(0, mat)
	return mesh


func _append_puff(st: SurfaceTool, center: Vector3, puff_scale: Vector3, segments: int, rings: int) -> void:
	var sphere := SphereMesh.new()
	sphere.radius = 1.0
	sphere.height = 2.0
	sphere.radial_segments = segments
	sphere.rings = rings

	var arrays := sphere.get_mesh_arrays()
	var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var indices: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
	var xform := Transform3D(Basis.from_scale(puff_scale), center)

	for i in range(0, indices.size(), 3):
		var a := xform * verts[indices[i]]
		var b := xform * verts[indices[i + 1]]
		var c := xform * verts[indices[i + 2]]
		var normal := (c - a).cross(b - a)
		if normal.length_squared() <= 0.000001:
			continue
		normal = normal.normalized()
		var tri_center := (a + b + c) / 3.0
		if normal.dot(tri_center - center) < 0.0:
			normal = -normal
		st.set_normal(normal)
		st.add_vertex(a)
		st.set_normal(normal)
		st.add_vertex(b)
		st.set_normal(normal)
		st.add_vertex(c)


func _cloud_material() -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color.html("#f4f7fb")
	mat.roughness = 0.95
	mat.metallic = 0.0
	mat.specular_mode = BaseMaterial3D.SPECULAR_DISABLED
	return mat
