@tool
extends Node3D
## Stylized 360-degree hunting valley: wrap-around multi-archetype forest, perimeter hills,
## glossy low-poly duck pond with reeds and sandy shoreline, and dense ground clutter.

const _VALLEY_CENTER_Z: float = -55.0
const _BLIND_SPOT := Vector2(0.0, 6.0)
const _POND_CENTER := Vector2(0.0, -37.0)
const _POND_RADII := Vector2(23.0, 10.5)
const _FRAME_TREES: Array[Vector3] = [
	Vector3(-32.0, 0.0, -18.0),
	Vector3(32.0, 0.0, -18.0),
	Vector3(-36.0, 0.0, -29.0),
	Vector3(36.0, 0.0, -29.0),
]

@export_range(0, 1200, 10) var tree_count: int = 620:
	set(value):
		tree_count = clampi(value, 0, 1200)
		_queue_rebuild()

@export var valley_half_width: float = 165.0:
	set(value):
		valley_half_width = maxf(value, 40.0)
		_queue_rebuild()

@export var valley_min_z: float = -155.0:
	set(value):
		valley_min_z = value
		_queue_rebuild()

@export var valley_max_z: float = 35.0:
	set(value):
		valley_max_z = value
		_queue_rebuild()

@export var tree_scale_range: Vector2 = Vector2(0.95, 1.48):
	set(value):
		tree_scale_range = value
		_queue_rebuild()

@export_range(0, 400, 5) var bush_count: int = 110:
	set(value):
		bush_count = clampi(value, 0, 400)
		_queue_rebuild()

@export_range(0, 200, 5) var boulder_count: int = 75:
	set(value):
		boulder_count = clampi(value, 0, 200)
		_queue_rebuild()

@export_range(0, 100, 2) var log_count: int = 28:
	set(value):
		log_count = clampi(value, 0, 100)
		_queue_rebuild()

@export_range(0, 1500, 25) var grass_count: int = 750:
	set(value):
		grass_count = clampi(value, 0, 1500)
		_queue_rebuild()

@export_range(0, 600, 10) var wildflower_count: int = 280:
	set(value):
		wildflower_count = clampi(value, 0, 600)
		_queue_rebuild()

@export_range(0, 350, 5) var reed_count: int = 165:
	set(value):
		reed_count = clampi(value, 0, 350)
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
static var _water_shader: Shader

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

	var trunk_mat := _mat(Color(0.38, 0.24, 0.13))
	var bark_mat := _mat(Color(0.29, 0.19, 0.11))
	var heartwood_mat := _mat(Color(0.55, 0.42, 0.28))
	var rock_mat := _mat(Color(0.42, 0.41, 0.38))
	var moss_mat := _mat(Color(0.23, 0.39, 0.16))
	var cattail_mat := _mat(Color(0.29, 0.17, 0.09))
	var lily_mat := _mat(Color(0.23, 0.47, 0.20))

	var pine_mat := _foliage_mat(Color(0.09, 0.27, 0.14), wind_sway_strength, 0.9, 2.8)
	var spruce_mat := _foliage_mat(Color(0.11, 0.34, 0.16), wind_sway_strength * 0.95, 0.65, 2.8)
	var leaf_green_mat := _foliage_mat(Color(0.22, 0.44, 0.17), wind_sway_strength * 0.90, 1.2, 2.5)
	var leaf_gold_mat := _foliage_mat(Color(0.76, 0.54, 0.18), wind_sway_strength * 0.90, 1.2, 2.5)
	var leaf_russet_mat := _foliage_mat(Color(0.64, 0.31, 0.15), wind_sway_strength * 0.90, 1.2, 2.5)
	var bush_mat := _foliage_mat(Color(0.26, 0.45, 0.18), wind_sway_strength * 0.36, 0.12, 0.7)
	var grass_mat := _foliage_mat(Color(0.29, 0.47, 0.17), wind_sway_strength * 0.44, 0.0, 0.45)
	var reed_mat := _foliage_mat(Color(0.29, 0.41, 0.18), wind_sway_strength * 0.68, 0.05, 1.3)
	var yellow_petal_mat := _foliage_mat(Color(0.96, 0.83, 0.28), wind_sway_strength * 0.40, 0.0, 0.40)
	var white_petal_mat := _foliage_mat(Color(0.98, 0.97, 0.93), wind_sway_strength * 0.40, 0.0, 0.40)

	_build_perimeter_hills()
	_build_pond()

	var tall_pines: Array[Transform3D] = []
	var spruces: Array[Transform3D] = []
	var leaves_green: Array[Transform3D] = []
	var leaves_gold: Array[Transform3D] = []
	var leaves_russet: Array[Transform3D] = []
	var tree_spots: Array[Vector2] = []

	for _i in tree_count:
		var spot := _sample_tree_spot(rng, tree_spots)
		if not spot.is_finite():
			continue
		var s := rng.randf_range(minf(tree_scale_range.x, tree_scale_range.y), maxf(tree_scale_range.x, tree_scale_range.y))
		var tilt := Vector2(rng.randf_range(-0.055, 0.055), rng.randf_range(-0.055, 0.055))
		var xform := _placed(spot, rng.randf_range(0.0, TAU), s, Vector3.ONE, tilt)
		var roll := rng.randf()
		if roll < 0.32:
			tall_pines.append(xform)
		elif roll < 0.60:
			spruces.append(xform)
		elif roll < 0.84:
			leaves_green.append(xform)
		elif roll < 0.94:
			leaves_gold.append(xform)
		else:
			leaves_russet.append(xform)

	for i in _FRAME_TREES.size():
		var fspot := _FRAME_TREES[i]
		var fx := _placed(fspot, rng.randf_range(-0.4, 0.4), rng.randf_range(1.12, 1.32))
		if i % 2 == 0:
			tall_pines.append(fx)
		else:
			leaves_green.append(fx)

	var bushes: Array[Transform3D] = []
	for _i in bush_count:
		var bspot := _sample_dry_spot(rng, true)
		bushes.append(_placed(bspot, rng.randf_range(0.0, TAU), rng.randf_range(0.8, 1.4)))

	var boulders: Array[Transform3D] = []
	for _i in boulder_count:
		var rspot := _sample_dry_spot(rng, false)
		var squash := Vector3(rng.randf_range(0.85, 1.45), rng.randf_range(0.60, 1.05), rng.randf_range(0.80, 1.35))
		boulders.append(_placed(rspot, rng.randf_range(0.0, TAU), rng.randf_range(0.85, 1.35), squash))

	var logs: Array[Transform3D] = []
	for _i in log_count:
		var lspot := _sample_dry_spot(rng, true)
		var lscale := Vector3(rng.randf_range(0.8, 1.35), rng.randf_range(0.85, 1.15), rng.randf_range(0.85, 1.15))
		logs.append(_placed(lspot, rng.randf_range(0.0, TAU), 1.0, lscale))

	var grass: Array[Transform3D] = []
	for _i in grass_count:
		var gspot := _sample_meadow_spot(rng)
		var gscale := Vector3(rng.randf_range(0.75, 1.35), rng.randf_range(0.70, 1.30), rng.randf_range(0.75, 1.35))
		grass.append(_placed(gspot, rng.randf_range(0.0, TAU), 1.0, gscale))

	var yellow_flowers: Array[Transform3D] = []
	var white_flowers: Array[Transform3D] = []
	var patch_centers := _generate_flower_patches(rng, 18)
	for i in wildflower_count:
		var center := patch_centers[i % patch_centers.size()]
		var ang := rng.randf_range(0.0, TAU)
		var rad := rng.randf_range(0.2, 4.2)
		var cand := Vector2(center.x + cos(ang) * rad, center.y + sin(ang) * rad)
		if not _is_dry_meadow(cand):
			continue
		var xf := _placed(Vector3(cand.x, 0.0, cand.y), rng.randf_range(0.0, TAU), rng.randf_range(0.85, 1.35))
		if i % 2 == 0:
			yellow_flowers.append(xf)
		else:
			white_flowers.append(xf)

	var reeds: Array[Transform3D] = []
	var shore_rocks: Array[Transform3D] = []
	var lily_pads: Array[Transform3D] = []
	_scatter_pond_props(rng, reeds, shore_rocks, lily_pads)

	_add_instances("TallPines", _tall_pine_mesh(trunk_mat, pine_mat), tall_pines, true)
	_add_instances("Spruces", _spruce_mesh(trunk_mat, spruce_mat), spruces, true)
	_add_instances("BroadleafGreen", _broadleaf_mesh(trunk_mat, leaf_green_mat), leaves_green, true)
	_add_instances("BroadleafGold", _broadleaf_mesh(trunk_mat, leaf_gold_mat), leaves_gold, true)
	_add_instances("BroadleafRusset", _broadleaf_mesh(trunk_mat, leaf_russet_mat), leaves_russet, true)
	_add_instances("Bushes", _bush_mesh(bush_mat, trunk_mat), bushes, true)
	_add_instances("Boulders", _boulder_mesh(rock_mat, moss_mat), boulders, true)
	_add_instances("FallenLogs", _log_mesh(bark_mat, heartwood_mat, moss_mat), logs, true)
	_add_instances("GrassTufts", _grass_mesh(grass_mat), grass, false)
	_add_instances("WildflowersYellow", _wildflower_mesh(reed_mat, yellow_petal_mat), yellow_flowers, false)
	_add_instances("WildflowersWhite", _wildflower_mesh(reed_mat, white_petal_mat), white_flowers, false)
	_add_instances("Reeds", _reed_mesh(reed_mat, cattail_mat), reeds, false)
	_add_instances("ShoreRocks", _shore_rock_mesh(rock_mat), shore_rocks, false)
	_add_instances("LilyPads", _lily_pad_mesh(lily_mat), lily_pads, false)


func _pond_scale_at(angle: float) -> float:
	return 1.0 + 0.10 * sin(angle * 2.0 + 0.6) + 0.07 * cos(angle * 3.0 - 0.4) + 0.04 * sin(angle * 5.0)


func _pond_point(angle: float, radial_scale: float, y: float) -> Vector3:
	var contour := _pond_scale_at(angle) * radial_scale
	return Vector3(
		_POND_CENTER.x + cos(angle) * _POND_RADII.x * contour,
		y,
		_POND_CENTER.y + sin(angle) * _POND_RADII.y * contour
	)


func _pond_norm_dist(pos: Vector2) -> float:
	var delta := pos - _POND_CENTER
	var angle := atan2(delta.y / _POND_RADII.y, delta.x / _POND_RADII.x)
	var contour := _pond_scale_at(angle)
	var nx := delta.x / (_POND_RADII.x * contour)
	var nz := delta.y / (_POND_RADII.y * contour)
	return sqrt(nx * nx + nz * nz)


func _inside_valley_ring(pos: Vector2) -> bool:
	if absf(pos.x) > valley_half_width or pos.y < valley_min_z or pos.y > valley_max_z:
		return false
	var nx := pos.x / 170.0
	var nz := (pos.y - _VALLEY_CENTER_Z) / 114.0
	return (nx * nx + nz * nz) <= 0.94


func _in_clearing_corridor(pos: Vector2) -> bool:
	if pos.distance_to(_BLIND_SPOT) < 12.5:
		return true
	if pos.y >= -6.0 and pos.y <= 18.0 and absf(pos.x) < 17.5:
		return true
	if pos.y >= -58.0 and pos.y < -6.0:
		var scallop := sin(pos.y * 0.14) * 3.8 + cos(pos.x * 0.11) * 2.2
		if absf(pos.x) < 32.0 + scallop:
			return true
	return _pond_norm_dist(pos) < 1.25


func _is_dry_meadow(pos: Vector2) -> bool:
	if not _inside_valley_ring(pos):
		return false
	if pos.distance_to(_BLIND_SPOT) < 4.0:
		return false
	return _pond_norm_dist(pos) >= 1.18


func _sample_tree_spot(rng: RandomNumberGenerator, occupied: Array[Vector2]) -> Vector3:
	for _attempt in 24:
		var cand := Vector2(
			rng.randf_range(-valley_half_width, valley_half_width),
			rng.randf_range(valley_min_z, valley_max_z)
		)
		if not _inside_valley_ring(cand) or _in_clearing_corridor(cand):
			continue
		var clear := true
		for other in occupied:
			if other.distance_to(cand) < 3.4:
				clear = false
				break
		if clear:
			occupied.append(cand)
			return Vector3(cand.x, 0.0, cand.y)
	return Vector3.INF


func _sample_dry_spot(rng: RandomNumberGenerator, prefer_margin: bool) -> Vector3:
	for _attempt in 20:
		var cand := Vector2(
			rng.randf_range(-135.0, 135.0),
			rng.randf_range(-130.0, 26.0)
		)
		if prefer_margin and _attempt < 12 and rng.randf() < 0.6:
			cand = Vector2(rng.randf_range(-56.0, 56.0), rng.randf_range(-78.0, 12.0))
		if _is_dry_meadow(cand):
			return Vector3(cand.x, 0.0, cand.y)
	return Vector3(38.0, 0.0, -24.0)


func _sample_meadow_spot(rng: RandomNumberGenerator) -> Vector3:
	for _attempt in 16:
		var focus_clearing := rng.randf() < 0.68
		var cand: Vector2
		if focus_clearing:
			cand = Vector2(rng.randf_range(-42.0, 42.0), rng.randf_range(-72.0, 14.0))
		else:
			cand = Vector2(rng.randf_range(-120.0, 120.0), rng.randf_range(-120.0, 24.0))
		if _is_dry_meadow(cand):
			return Vector3(cand.x, 0.0, cand.y)
	return Vector3(26.0, 0.0, -16.0)


func _generate_flower_patches(rng: RandomNumberGenerator, count: int) -> Array[Vector2]:
	var patches: Array[Vector2] = []
	for _i in count:
		var spot := _sample_meadow_spot(rng)
		patches.append(Vector2(spot.x, spot.z))
	return patches


func _scatter_pond_props(
	rng: RandomNumberGenerator,
	reeds: Array[Transform3D],
	shore_rocks: Array[Transform3D],
	lily_pads: Array[Transform3D]
) -> void:
	var clump_count := 18
	var clump_angles: Array[float] = []
	for c in clump_count:
		var base_ang := (TAU * float(c) / float(clump_count)) + rng.randf_range(-0.14, 0.14)
		# Keep a slight open view gap directly toward the front-center bank for clear water sightlines.
		if absf(wrapf(base_ang - PI * 0.5, -PI, PI)) < 0.22 and rng.randf() < 0.6:
			continue
		clump_angles.append(base_ang)

	for i in reed_count:
		if clump_angles.is_empty():
			break
		var ang := clump_angles[i % clump_angles.size()] + rng.randf_range(-0.11, 0.11)
		var radial := rng.randf_range(0.94, 1.12)
		var pt := _pond_point(ang, radial, 0.04)
		var rscale := Vector3(rng.randf_range(0.85, 1.3), rng.randf_range(0.82, 1.25), rng.randf_range(0.85, 1.3))
		reeds.append(_placed(pt, rng.randf_range(0.0, TAU), 1.0, rscale))

	for _i in 45:
		var ang := rng.randf_range(0.0, TAU)
		var radial := rng.randf_range(0.95, 1.16)
		var pt := _pond_point(ang, radial, 0.05)
		var s := Vector3(rng.randf_range(0.8, 1.6), rng.randf_range(0.55, 1.05), rng.randf_range(0.75, 1.45))
		shore_rocks.append(_placed(pt, rng.randf_range(0.0, TAU), rng.randf_range(0.75, 1.25), s))

	for _i in 28:
		var ang := rng.randf_range(0.0, TAU)
		var radial := rng.randf_range(0.50, 0.88)
		var pt := _pond_point(ang, radial, 0.095)
		lily_pads.append(_placed(pt, rng.randf_range(0.0, TAU), rng.randf_range(0.8, 1.35)))


func _build_perimeter_hills() -> void:
	_build_hill_ring(
		"InnerHills",
		44,
		Vector2(174.0, 118.0),
		Vector2(198.0, 140.0),
		9.5,
		11.5,
		Color(0.14, 0.27, 0.14),
		0.4
	)
	_build_hill_ring(
		"OuterRidges",
		52,
		Vector2(202.0, 142.0),
		Vector2(226.0, 162.0),
		18.0,
		22.0,
		Color(0.16, 0.25, 0.27),
		1.7
	)


func _build_hill_ring(
	node_name: String,
	segments: int,
	inner_radii: Vector2,
	outer_radii: Vector2,
	base_height: float,
	amp_height: float,
	color: Color,
	seed_phase: float
) -> void:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)

	var foot_ring := PackedVector3Array()
	var crest_ring := PackedVector3Array()
	for i in segments:
		var ang := TAU * float(i) / float(segments)
		var wave_r := 1.0 + 0.055 * sin(ang * 3.0 + seed_phase) + 0.035 * cos(ang * 5.0 - seed_phase)
		var foot := Vector3(
			cos(ang) * inner_radii.x * wave_r,
			-1.0,
			_VALLEY_CENTER_Z + sin(ang) * inner_radii.y * wave_r
		)
		var ridge_wave := 0.5 + 0.30 * sin(ang * 4.0 + seed_phase) + 0.20 * cos(ang * 7.0 - seed_phase * 1.4)
		# Keep the straight-ahead -Z horizon graceful so sky & clouds frame the targets cleanly.
		var front_dip := lerpf(1.0, 0.62, maxf(0.0, -sin(ang)))
		var peak_y := (base_height + amp_height * clampf(ridge_wave, 0.0, 1.0)) * front_dip
		var crest := Vector3(
			cos(ang) * outer_radii.x * wave_r,
			peak_y,
			_VALLEY_CENTER_Z + sin(ang) * outer_radii.y * wave_r
		)
		foot_ring.append(foot)
		crest_ring.append(crest)

	for i in segments:
		var j := (i + 1) % segments
		var a0 := foot_ring[i]
		var a1 := foot_ring[j]
		var b0 := crest_ring[i]
		var b1 := crest_ring[j]
		_emit_tri(st, a0, b1, a1, Vector3(0.0, 1.0, 0.0))
		_emit_tri(st, a0, b0, b1, Vector3(0.0, 1.0, 0.0))

	var mesh := st.commit()
	var mat := _mat(color)
	if mesh.get_surface_count() > 0:
		mesh.surface_set_material(0, mat)

	var mi := MeshInstance3D.new()
	mi.name = node_name
	mi.mesh = mesh
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
	add_child(mi)


func _build_pond() -> void:
	var segs := 36

	# 1. Sandy/earth shoreline rim around the pond perimeter.
	var shore_st := SurfaceTool.new()
	shore_st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var shore_scales := PackedFloat32Array([0.85, 1.03, 1.18])
	var shore_heights := PackedFloat32Array([-0.05, 0.16, 0.01])
	var shore_colors := PackedColorArray([
		Color.html("#7d6b52"),
		Color.html("#c2b280"),
		Color.html("#695b45"),
	])
	var shore_rings: Array[PackedVector3Array] = []
	for r in shore_scales.size():
		var ring := PackedVector3Array()
		for i in segs:
			var ang := TAU * float(i) / float(segs)
			var h_jitter := 0.03 * sin(ang * 5.0 + float(r)) if r == 1 else 0.0
			ring.append(_pond_point(ang, shore_scales[r], shore_heights[r] + h_jitter))
		shore_rings.append(ring)

	for r in shore_rings.size() - 1:
		var a := shore_rings[r]
		var b := shore_rings[r + 1]
		var ca := shore_colors[r]
		var cb := shore_colors[r + 1]
		for i in segs:
			var j := (i + 1) % segs
			_emit_colored_tri(shore_st, a[i], b[j], a[j], ca, cb, ca)
			_emit_colored_tri(shore_st, a[i], b[i], b[j], ca, cb, cb)

	var shore_mesh := shore_st.commit()
	var shore_mat := StandardMaterial3D.new()
	shore_mat.vertex_color_use_as_albedo = true
	shore_mat.roughness = 0.94
	shore_mat.metallic = 0.0
	shore_mat.specular_mode = BaseMaterial3D.SPECULAR_DISABLED
	if shore_mesh.get_surface_count() > 0:
		shore_mesh.surface_set_material(0, shore_mat)

	var shore_node := MeshInstance3D.new()
	shore_node.name = "PondShore"
	shore_node.mesh = shore_mesh
	shore_node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	shore_node.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
	add_child(shore_node)

	# 2. Faceted glossy water surface with gentle wave shimmer.
	var water_st := SurfaceTool.new()
	water_st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var water_scales := PackedFloat32Array([0.36, 0.72, 1.02])
	var water_rings: Array[PackedVector3Array] = []
	for r in water_scales.size():
		var ring := PackedVector3Array()
		for i in segs:
			var ang := TAU * float(i) / float(segs)
			var wobble := 0.05 * sin(ang * 7.0 + float(r) * 1.9) if r < 2 else 0.0
			ring.append(_pond_point(ang, water_scales[r] + wobble, 0.07))
		water_rings.append(ring)

	var center_pt := Vector3(_POND_CENTER.x, 0.07, _POND_CENTER.y)
	var inner_ring := water_rings[0]
	for i in segs:
		var j := (i + 1) % segs
		_emit_tri(water_st, center_pt, inner_ring[i], inner_ring[j], Vector3.UP)
	for r in water_rings.size() - 1:
		var a := water_rings[r]
		var b := water_rings[r + 1]
		for i in segs:
			var j := (i + 1) % segs
			_emit_tri(water_st, a[i], b[j], a[j], Vector3.UP)
			_emit_tri(water_st, a[i], b[i], b[j], Vector3.UP)

	var water_mesh := water_st.commit()
	var w_mat := _water_mat()
	if water_mesh.get_surface_count() > 0:
		water_mesh.surface_set_material(0, w_mat)

	var water_node := MeshInstance3D.new()
	water_node.name = "PondWater"
	water_node.mesh = water_mesh
	water_node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	water_node.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
	add_child(water_node)


func _emit_tri(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, up_hint: Vector3) -> void:
	var n := (c - a).cross(b - a)
	if n.length_squared() <= 0.000001:
		return
	n = n.normalized()
	if n.dot(up_hint) < 0.0:
		n = -n
	st.set_normal(n)
	st.add_vertex(a)
	st.set_normal(n)
	st.add_vertex(b)
	st.set_normal(n)
	st.add_vertex(c)


func _emit_colored_tri(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, ca: Color, cb: Color, cc: Color) -> void:
	var n := (c - a).cross(b - a)
	if n.length_squared() <= 0.000001:
		return
	n = n.normalized()
	if n.y < 0.0:
		n = -n
	st.set_normal(n)
	st.set_color(ca)
	st.add_vertex(a)
	st.set_normal(n)
	st.set_color(cb)
	st.add_vertex(b)
	st.set_normal(n)
	st.set_color(cc)
	st.add_vertex(c)


func _placed(
	spot: Vector3,
	yaw: float,
	uniform: float,
	extra_scale: Vector3 = Vector3.ONE,
	tilt: Vector2 = Vector2.ZERO
) -> Transform3D:
	var basis := Basis.from_euler(Vector3(tilt.x, yaw, tilt.y)).scaled(extra_scale * uniform)
	return Transform3D(basis, spot)


func _add_instances(node_name: String, mesh: ArrayMesh, xforms: Array[Transform3D], cast_shadows: bool) -> void:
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
	instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if cast_shadows else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	instance.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
	instance.extra_cull_margin = 4.0
	add_child(instance)


func _tall_pine_mesh(trunk_mat: Material, foliage_mat: Material) -> ArrayMesh:
	var mesh := ArrayMesh.new()
	_append(mesh, _cylinder(0.18, 0.11, 2.2, 6), _lift(1.1))
	_append(mesh, _cone(1.25, 1.85, 7), _lift(2.55))
	_append(mesh, _cone(0.92, 1.60, 7), _lift(3.50))
	_append(mesh, _cone(0.55, 1.35, 6), _lift(4.40))
	mesh.surface_set_material(0, trunk_mat)
	for s in range(1, mesh.get_surface_count()):
		mesh.surface_set_material(s, foliage_mat)
	return mesh


func _spruce_mesh(trunk_mat: Material, foliage_mat: Material) -> ArrayMesh:
	var mesh := ArrayMesh.new()
	_append(mesh, _cylinder(0.16, 0.10, 1.35, 6), _lift(0.675))
	_append(mesh, _cone(1.38, 1.55, 7), _lift(1.45))
	_append(mesh, _cone(1.08, 1.45, 7), _lift(2.25))
	_append(mesh, _cone(0.76, 1.30, 6), _lift(3.00))
	_append(mesh, _cone(0.45, 1.05, 6), _lift(3.75))
	mesh.surface_set_material(0, trunk_mat)
	for s in range(1, mesh.get_surface_count()):
		mesh.surface_set_material(s, foliage_mat)
	return mesh


func _broadleaf_mesh(trunk_mat: Material, foliage_mat: Material) -> ArrayMesh:
	var mesh := ArrayMesh.new()
	_append(mesh, _cylinder(0.17, 0.11, 1.65, 6), _lift(0.825))
	_append(mesh, _sphere(0.98, 8, 5), _lift(2.6))
	_append(mesh, _sphere(0.66, 7, 4), Transform3D(Basis.IDENTITY, Vector3(0.68, 2.48, 0.22)))
	_append(mesh, _sphere(0.62, 7, 4), Transform3D(Basis.IDENTITY, Vector3(-0.62, 2.38, -0.18)))
	_append(mesh, _sphere(0.54, 6, 4), Transform3D(Basis.IDENTITY, Vector3(0.10, 3.52, 0.05)))
	mesh.surface_set_material(0, trunk_mat)
	for surface in range(1, mesh.get_surface_count()):
		mesh.surface_set_material(surface, foliage_mat)
	return mesh


func _bush_mesh(foliage_mat: Material, twig_mat: Material) -> ArrayMesh:
	var mesh := ArrayMesh.new()
	var wedge := PrismMesh.new()
	wedge.size = Vector3(0.72, 0.34, 0.58)
	_append(mesh, wedge, _lift(0.17))
	_append(mesh, _sphere(0.36, 6, 4), Transform3D(Basis.IDENTITY, Vector3(0.0, 0.38, 0.0)))
	_append(mesh, _sphere(0.28, 6, 3), Transform3D(Basis.IDENTITY, Vector3(0.28, 0.32, 0.08)))
	_append(mesh, _sphere(0.25, 6, 3), Transform3D(Basis.IDENTITY, Vector3(-0.24, 0.29, -0.06)))
	mesh.surface_set_material(0, twig_mat)
	for s in range(1, mesh.get_surface_count()):
		mesh.surface_set_material(s, foliage_mat)
	return mesh


func _boulder_mesh(rock_mat: Material, moss_mat: Material) -> ArrayMesh:
	var mesh := ArrayMesh.new()
	var chunk := PrismMesh.new()
	chunk.size = Vector3(0.75, 0.40, 0.58)
	_append(mesh, _sphere(0.54, 6, 4), Transform3D(Basis.from_scale(Vector3(1.25, 0.72, 1.05)), Vector3(0.0, 0.34, 0.0)))
	_append(mesh, _sphere(0.32, 5, 3), Transform3D(Basis.IDENTITY, Vector3(0.38, 0.26, 0.12)))
	_append(mesh, chunk, Transform3D(Basis(Vector3.UP, 0.6), Vector3(-0.24, 0.16, 0.08)))
	_append(mesh, _sphere(0.42, 6, 3), Transform3D(Basis.from_scale(Vector3(1.12, 0.26, 0.94)), Vector3(-0.04, 0.63, 0.0)))
	for s in range(3):
		mesh.surface_set_material(s, rock_mat)
	mesh.surface_set_material(3, moss_mat)
	return mesh


func _log_mesh(bark_mat: Material, heartwood_mat: Material, moss_mat: Material) -> ArrayMesh:
	var mesh := ArrayMesh.new()
	var rot_x := Basis(Vector3.FORWARD, PI * 0.5)
	_append(mesh, _cylinder(0.23, 0.20, 3.3, 7), Transform3D(rot_x, Vector3(0.0, 0.19, 0.0)))
	_append(mesh, _cylinder(0.22, 0.22, 0.04, 7), Transform3D(rot_x, Vector3(-1.66, 0.19, 0.0)))
	_append(mesh, _cylinder(0.19, 0.19, 0.04, 7), Transform3D(rot_x, Vector3(1.66, 0.19, 0.0)))
	_append(mesh, _sphere(0.25, 6, 3), Transform3D(Basis.from_scale(Vector3(2.2, 0.34, 0.75)), Vector3(-0.35, 0.36, 0.02)))
	_append(mesh, _sphere(0.20, 5, 3), Transform3D(Basis.from_scale(Vector3(1.7, 0.30, 0.70)), Vector3(0.65, 0.34, -0.02)))
	mesh.surface_set_material(0, bark_mat)
	mesh.surface_set_material(1, heartwood_mat)
	mesh.surface_set_material(2, heartwood_mat)
	mesh.surface_set_material(3, moss_mat)
	mesh.surface_set_material(4, moss_mat)
	return mesh


func _grass_mesh(grass_mat: Material) -> ArrayMesh:
	var mesh := ArrayMesh.new()
	var blades: Array[Dictionary] = [
		{ "pos": Vector3(0.0, 0.18, 0.0), "tilt": Vector3(0.14, 0.2, 0.10), "h": 0.38 },
		{ "pos": Vector3(-0.08, 0.14, 0.05), "tilt": Vector3(-0.24, 1.3, 0.28), "h": 0.31 },
		{ "pos": Vector3(0.07, 0.15, -0.05), "tilt": Vector3(0.22, -1.1, -0.25), "h": 0.33 },
	]
	for b in blades:
		var tilt: Vector3 = b["tilt"]
		var pos: Vector3 = b["pos"]
		var height: float = b["h"]
		var basis := Basis.from_euler(tilt)
		_append(mesh, _cylinder(0.036, 0.005, height, 4), Transform3D(basis, pos))
	for s in mesh.get_surface_count():
		mesh.surface_set_material(s, grass_mat)
	return mesh


func _wildflower_mesh(stem_mat: Material, petal_mat: Material) -> ArrayMesh:
	var mesh := ArrayMesh.new()
	_append(mesh, _cylinder(0.016, 0.010, 0.28, 4), _lift(0.14))
	_append(mesh, _cylinder(0.022, 0.004, 0.16, 4), Transform3D(Basis.from_euler(Vector3(0.55, 0.3, 0.4)), Vector3(0.04, 0.09, 0.0)))
	_append(mesh, _cylinder(0.028, 0.085, 0.06, 5), _lift(0.30))
	mesh.surface_set_material(0, stem_mat)
	mesh.surface_set_material(1, stem_mat)
	mesh.surface_set_material(2, petal_mat)
	return mesh


func _reed_mesh(reed_mat: Material, cattail_mat: Material) -> ArrayMesh:
	var mesh := ArrayMesh.new()
	_append(mesh, _cylinder(0.024, 0.014, 1.25, 5), _lift(0.625))
	_append(mesh, _cylinder(0.034, 0.005, 1.38, 4), Transform3D(Basis.from_euler(Vector3(0.12, 0.4, 0.16)), Vector3(-0.09, 0.66, 0.04)))
	_append(mesh, _cylinder(0.032, 0.005, 1.15, 4), Transform3D(Basis.from_euler(Vector3(-0.14, 1.8, -0.15)), Vector3(0.09, 0.56, -0.05)))
	_append(mesh, _cylinder(0.044, 0.042, 0.24, 6), _lift(1.06))
	mesh.surface_set_material(0, reed_mat)
	mesh.surface_set_material(1, reed_mat)
	mesh.surface_set_material(2, reed_mat)
	mesh.surface_set_material(3, cattail_mat)
	return mesh


func _shore_rock_mesh(rock_mat: Material) -> ArrayMesh:
	var mesh := ArrayMesh.new()
	_append(mesh, _sphere(0.30, 5, 3), Transform3D(Basis.from_scale(Vector3(1.2, 0.65, 0.95)), Vector3(0.0, 0.14, 0.0)))
	_append(mesh, _sphere(0.18, 5, 3), Transform3D(Basis.from_scale(Vector3(1.0, 0.70, 1.15)), Vector3(0.24, 0.10, 0.10)))
	mesh.surface_set_material(0, rock_mat)
	mesh.surface_set_material(1, rock_mat)
	return mesh


func _lily_pad_mesh(lily_mat: Material) -> ArrayMesh:
	var mesh := ArrayMesh.new()
	_append(mesh, _cylinder(0.38, 0.36, 0.022, 7), Transform3D(Basis.IDENTITY, Vector3.ZERO))
	mesh.surface_set_material(0, lily_mat)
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


func _water_mat() -> ShaderMaterial:
	if _water_shader == null:
		var shader := Shader.new()
		shader.code = """
shader_type spatial;

uniform vec4 shallow_color : source_color = vec4(0.231, 0.510, 0.651, 1.0);
uniform vec4 deep_color : source_color = vec4(0.145, 0.365, 0.490, 1.0);
uniform vec2 pond_center = vec2(0.0, -37.0);
uniform vec2 pond_radii = vec2(23.0, 10.5);
varying vec3 v_world_pos;

void vertex() {
	vec3 world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	float w1 = sin(world_pos.x * 0.55 + TIME * 1.6 + world_pos.z * 0.25);
	float w2 = cos(world_pos.z * 0.72 - TIME * 1.25 + world_pos.x * 0.18);
	VERTEX.y += (w1 * 0.6 + w2 * 0.4) * 0.018;
	v_world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	vec3 fn = normalize(cross(dFdx(VERTEX), dFdy(VERTEX)));
	if (dot(fn, VIEW) < 0.0) {
		fn = -fn;
	}
	NORMAL = fn;
	vec2 d = (v_world_pos.xz - pond_center) / pond_radii;
	float radial = clamp(length(d), 0.0, 1.0);
	ALBEDO = mix(deep_color.rgb, shallow_color.rgb, radial * radial);
	ROUGHNESS = 0.09;
	SPECULAR = 0.85;
	METALLIC = 0.12;
}
"""
		_water_shader = shader
	var material := ShaderMaterial.new()
	material.shader = _water_shader
	material.set_shader_parameter("shallow_color", Color.html("#3b82a6"))
	material.set_shader_parameter("deep_color", Color.html("#255d7d"))
	material.set_shader_parameter("pond_center", _POND_CENTER)
	material.set_shader_parameter("pond_radii", _POND_RADII)
	return material
