@tool
extends Node3D
## Flat-shaded low-poly clouds high in the sky. Kept few and soft so the stylized sky shader stays the main cloud layer.

@export var enabled: bool = false:
	set(value):
		enabled = value
		_queue_rebuild()

@export_range(2, 16, 1) var cloud_count: int = 6:
	set(value):
		cloud_count = clampi(value, 2, 16)
		_queue_rebuild()

@export var cloud_tint: Color = Color(0.93, 0.95, 0.98, 1):
	set(value):
		cloud_tint = value
		_queue_rebuild()

@export_range(0.15, 1.0, 0.01) var cloud_opacity: float = 0.62:
	set(value):
		cloud_opacity = clampf(value, 0.15, 1.0)
		_queue_rebuild()

@export var height_range: Vector2 = Vector2(42.0, 64.0):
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
var _suppress_rebuild: bool = false
var _cloud_mat: StandardMaterial3D
var _clouds: Array[Dictionary] = []
var _time: float = 0.0


func _ready() -> void:
	_queue_rebuild()


func apply_stage_look(count: int, tint: Color, opacity: float, height: Vector2) -> void:
	var clamped_count := clampi(count, 2, 16)
	var clamped_opacity := clampf(opacity, 0.15, 1.0)
	if not enabled:
		_suppress_rebuild = true
		cloud_count = clamped_count
		cloud_tint = tint
		cloud_opacity = clamped_opacity
		height_range = height
		_suppress_rebuild = false
		return
	var can_update_in_place := _cloud_mat != null and _clouds.size() >= clamped_count
	if can_update_in_place:
		_suppress_rebuild = true
	cloud_count = clamped_count
	cloud_tint = tint
	cloud_opacity = clamped_opacity
	height_range = height
	_suppress_rebuild = false
	if not can_update_in_place:
		return
	_cloud_mat.albedo_color = Color(cloud_tint.r, cloud_tint.g, cloud_tint.b, cloud_opacity)
	var y_min := minf(height_range.x, height_range.y)
	var y_max := maxf(height_range.x, height_range.y)
	for i in _clouds.size():
		var entry: Dictionary = _clouds[i]
		var node := entry["node"] as Node3D
		var height_u := float(entry["height_u"])
		var base_y := lerpf(y_min, y_max, height_u)
		entry["base_y"] = base_y
		if node != null and is_instance_valid(node):
			node.visible = (i < cloud_count)
			node.position.y = base_y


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
	if _suppress_rebuild or not is_inside_tree() or _rebuild_queued:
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
	if not enabled:
		return

	var rng := RandomNumberGenerator.new()
	rng.seed = cloud_seed
	if _cloud_mat == null:
		_cloud_mat = _cloud_material()
	else:
		_cloud_mat.albedo_color = Color(cloud_tint.r, cloud_tint.g, cloud_tint.b, cloud_opacity)
	var mat := _cloud_mat

	var z_min := minf(depth_range.x, depth_range.y)
	var z_max := maxf(depth_range.x, depth_range.y)
	var y_min := minf(height_range.x, height_range.y)
	var y_max := maxf(height_range.x, height_range.y)
	var s_min := maxf(minf(drift_speed_range.x, drift_speed_range.y), 0.1)
	var s_max := maxf(maxf(drift_speed_range.x, drift_speed_range.y), s_min)
	var pool_count := cloud_count if Engine.is_editor_hint() else maxi(cloud_count, 6)

	for i in pool_count:
		var t := (float(i) + rng.randf_range(0.15, 0.85)) / float(pool_count)
		var z := lerpf(z_max, z_min, t)
		var wrap_half_x := absf(z - 6.0) * 1.65 + 24.0
		var x_frac := fposmod((float(i) * 0.6180339887 + rng.randf_range(-0.08, 0.08)), 1.0)
		var x := lerpf(-wrap_half_x, wrap_half_x, x_frac)
		var height_u := rng.randf()
		var y := lerpf(y_min, y_max, height_u)

		var puff_count := rng.randi_range(3, 5)
		var mesh := _build_cloud_mesh(rng, puff_count, mat)

		var cloud := MeshInstance3D.new()
		cloud.name = "Cloud%d" % i
		cloud.mesh = mesh
		cloud.position = Vector3(x, y, z)
		cloud.rotation.y = rng.randf_range(-0.22, 0.22)
		cloud.visible = (i < cloud_count)
		cloud.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		cloud.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
		add_child(cloud)

		var depth_factor := clampf(inverse_lerp(z_min, z_max, z), 0.25, 1.0)
		_clouds.append({
			"node": cloud,
			"base_y": y,
			"height_u": height_u,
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
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.albedo_color = Color(cloud_tint.r, cloud_tint.g, cloud_tint.b, cloud_opacity)
	mat.roughness = 0.96
	mat.metallic = 0.0
	mat.specular_mode = BaseMaterial3D.SPECULAR_DISABLED
	mat.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
	return mat
