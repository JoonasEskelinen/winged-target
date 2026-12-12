@tool
extends Node3D
## Stylized 360-degree hunting valley: sculpted low-poly terrain, foreground cove pond with
## weathered wooden pier, bobbing decoys, reeds, sky/cloud reflections, wrap-around multi-archetype
## forest, perimeter hills, dense foreground foliage, and ambient pond insects.

const _VALLEY_CENTER_Z: float = -55.0
const _BLIND_SPOT := Vector2(0.0, 6.0)
const _POND_CENTER := Vector2(0.0, -22.5)
const _POND_RADII := Vector2(20.0, 10.6)
const _WATER_Y: float = -0.22
const _PIER_ANGLE: float = 2.12
const _PIER_LENGTH: float = 5.2
const _PIER_WIDTH: float = 1.85
const _FRAME_TREES: Array[Vector3] = [
	Vector3(-34.0, 0.0, -16.0),
	Vector3(34.0, 0.0, -16.0),
	Vector3(-38.0, 0.0, -29.0),
	Vector3(38.0, 0.0, -29.0),
]
const _MAX_TILT_RAD: float = 0.05236
const _SMALL_FOLIAGE_VISIBILITY_END: float = 75.0
const _NATURE_DIR := "res://assets/nature/glTF/"
const _PATH_TREE_BIRCH := _NATURE_DIR + "CommonTree_3.gltf"
const _PATH_TREE_ALDER := _NATURE_DIR + "CommonTree_5.gltf"
const _PATH_PINE_SPRUCE := _NATURE_DIR + "Pine_2.gltf"
const _PATH_PINE_SCOTS := _NATURE_DIR + "Pine_4.gltf"
const _PATH_PINE_FOREST := _NATURE_DIR + "Pine_5.gltf"
const _PATH_BUSH := _NATURE_DIR + "Bush_Common_Flowers.gltf"
const _PATH_FERN := _NATURE_DIR + "Fern_1.gltf"
const _PATH_GRASS_SHORT := _NATURE_DIR + "Grass_Common_Short.gltf"
const _PATH_GRASS_WISPY := _NATURE_DIR + "Grass_Wispy_Short.gltf"
const _PATH_WILDFLOWER := _NATURE_DIR + "Flower_4_Group.gltf"
const _PATH_ROCK_A := _NATURE_DIR + "Rock_Medium_1.gltf"
const _PATH_ROCK_B := _NATURE_DIR + "Rock_Medium_2.gltf"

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

@export_range(0, 400, 5) var bush_count: int = 135:
	set(value):
		bush_count = clampi(value, 0, 400)
		_queue_rebuild()

@export_range(0, 200, 5) var boulder_count: int = 95:
	set(value):
		boulder_count = clampi(value, 0, 200)
		_queue_rebuild()

@export_range(0, 100, 2) var log_count: int = 34:
	set(value):
		log_count = clampi(value, 0, 100)
		_queue_rebuild()

@export_range(0, 2500, 25) var grass_count: int = 1350:
	set(value):
		grass_count = clampi(value, 0, 2500)
		_queue_rebuild()

@export_range(0, 600, 10) var fern_count: int = 240:
	set(value):
		fern_count = clampi(value, 0, 600)
		_queue_rebuild()

@export_range(0, 800, 10) var wildflower_count: int = 420:
	set(value):
		wildflower_count = clampi(value, 0, 800)
		_queue_rebuild()

@export_range(0, 450, 5) var reed_count: int = 220:
	set(value):
		reed_count = clampi(value, 0, 450)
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

const _COL_SILT := Color(0.2196, 0.2902, 0.2588)
const _COL_WET_SHORE := Color(0.4314, 0.3647, 0.2784)
const _COL_SAND := Color(0.7216, 0.6510, 0.4941)
const _COL_BANK_GRASS := Color(0.2275, 0.3922, 0.1647)
const _COL_MEADOW := Color(0.2431, 0.4118, 0.1725)
const _COL_SUNLIT_GRASS := Color(0.3176, 0.4667, 0.2000)
const _COL_MOSS_SHADE := Color(0.1843, 0.3294, 0.1451)
const _COL_WARM_EARTH := Color(0.3569, 0.3373, 0.2118)

static var _foliage_shader: Shader
static var _textured_cutout_wind_shader: Shader
static var _textured_opaque_wind_shader: Shader
static var _water_shader: Shader
static var _pier_cached: bool = false
static var _pier_p0_2d: Vector2 = Vector2.ZERO
static var _pier_p1_2d: Vector2 = Vector2.ZERO

var _rebuild_queued: bool = false
var _decoys: Array[Dictionary] = []
var _insects: Array[Dictionary] = []
var _anim_time: float = 0.0


func _ready() -> void:
	_queue_rebuild()


func _exit_tree() -> void:
	_rebuild_queued = false
	_decoys.clear()
	_insects.clear()


func _process(delta: float) -> void:
	if Engine.is_editor_hint():
		return
	if _decoys.is_empty() and _insects.is_empty():
		return
	_anim_time += delta
	for entry in _decoys:
		var node: Node3D = entry["node"]
		var base_pos: Vector3 = entry["base_pos"]
		var base_yaw: float = entry["base_yaw"]
		var phase: float = entry["phase"]
		var bob := sin(_anim_time * 1.45 + phase) * 0.022 + cos(_anim_time * 0.92 + phase * 1.7) * 0.008
		node.position = Vector3(
			base_pos.x + sin(_anim_time * 0.45 + phase) * 0.04,
			base_pos.y + bob,
			base_pos.z + cos(_anim_time * 0.38 + phase * 1.3) * 0.04
		)
		node.rotation = Vector3(
			sin(_anim_time * 1.25 + phase * 0.9) * 0.052,
			base_yaw + sin(_anim_time * 0.34 + phase) * 0.14,
			cos(_anim_time * 1.6 + phase * 1.1) * 0.048
		)

	for entry in _insects:
		var root: Node3D = entry["node"]
		var center: Vector3 = entry["center"]
		var radii: Vector2 = entry["radii"]
		var speed: float = entry["speed"]
		var phase: float = entry["phase"]
		var bob_amp: float = entry["bob_amp"]
		var flap_speed: float = entry["flap_speed"]
		var flap_amp: float = entry["flap_amp"]
		var wing_l: Node3D = entry["wing_l"]
		var wing_r: Node3D = entry["wing_r"]

		var t := _anim_time * speed + phase
		var pos := Vector3(
			center.x + sin(t) * radii.x,
			center.y + sin(t * 2.1 + phase * 0.7) * bob_amp,
			center.z + sin(t * 2.0 + 0.5) * radii.y
		)
		var vel := Vector3(
			cos(t) * radii.x * speed,
			cos(t * 2.1 + phase * 0.7) * bob_amp * speed * 2.1,
			cos(t * 2.0 + 0.5) * radii.y * speed * 2.0
		)
		root.position = pos
		if Vector2(vel.x, vel.z).length_squared() > 0.0001:
			root.rotation.y = atan2(-vel.x, -vel.z)
		root.rotation.x = clampf(vel.y * 0.25, -0.35, 0.35)
		var flap := sin(_anim_time * flap_speed + phase) * flap_amp
		wing_l.rotation.z = flap
		wing_r.rotation.z = -flap


func _queue_rebuild() -> void:
	if not is_inside_tree() or _rebuild_queued:
		return
	_rebuild_queued = true
	_rebuild.call_deferred()


func _rebuild() -> void:
	_rebuild_queued = false
	if not is_inside_tree():
		return
	_decoys.clear()
	_insects.clear()
	var leftover := get_children()
	for child in leftover:
		remove_child(child)
		child.free()

	var rng := RandomNumberGenerator.new()
	rng.seed = forest_seed

	var bark_mat := _mat(Color(0.29, 0.19, 0.11))
	var heartwood_mat := _mat(Color(0.55, 0.42, 0.28))
	var pebble_mat := _mat(Color(0.47, 0.45, 0.42), 0.88)
	var moss_mat := _mat(Color(0.23, 0.39, 0.16))
	var cattail_mat := _mat(Color(0.29, 0.17, 0.09))
	var lily_mat := _mat(Color(0.23, 0.47, 0.20))
	var reed_mat := _foliage_mat(Color(0.29, 0.42, 0.18), wind_sway_strength * 0.68, 0.05, 1.3)

	_build_terrain()
	_build_perimeter_hills()
	_build_pond_water()
	_build_wooden_pier()
	_build_decoys(rng)

	var scots_pines: Array[Transform3D] = []
	var nordic_spruces: Array[Transform3D] = []
	var forest_pines: Array[Transform3D] = []
	var birch_green: Array[Transform3D] = []
	var alder_green: Array[Transform3D] = []
	var birch_gold: Array[Transform3D] = []
	var autumn_russet: Array[Transform3D] = []
	var near_tree_bases: Array[Vector2] = []
	var tree_grid: Dictionary = {}

	var min_tree_s := minf(tree_scale_range.x, tree_scale_range.y)
	var max_tree_s := maxf(tree_scale_range.x, tree_scale_range.y)
	for _i in tree_count:
		var spot := _sample_tree_spot(rng, tree_grid)
		if not spot.is_finite():
			continue
		var tree_s := rng.randf_range(min_tree_s, max_tree_s)
		var tilt := _random_tilt(rng, _MAX_TILT_RAD)
		var yaw := rng.randf_range(0.0, TAU)
		var roll := rng.randf()
		if roll < 0.22:
			scots_pines.append(_placed(spot, yaw, tree_s * 0.56, Vector3.ONE, tilt))
		elif roll < 0.42:
			nordic_spruces.append(_placed(spot, yaw, tree_s * 0.68, Vector3.ONE, tilt))
		elif roll < 0.60:
			forest_pines.append(_placed(spot, yaw, tree_s * 0.62, Vector3.ONE, tilt))
		elif roll < 0.76:
			birch_green.append(_placed(spot, yaw, tree_s * 0.56, Vector3.ONE, tilt))
		elif roll < 0.86:
			alder_green.append(_placed(spot, yaw, tree_s * 0.68, Vector3.ONE, tilt))
		elif roll < 0.95:
			birch_gold.append(_placed(spot, yaw, tree_s * 0.55, Vector3.ONE, tilt))
		else:
			autumn_russet.append(_placed(spot, yaw, tree_s * 0.66, Vector3.ONE, tilt))
		var spot_2d := Vector2(spot.x, spot.z)
		if spot_2d.distance_to(_BLIND_SPOT) <= 78.0:
			near_tree_bases.append(spot_2d)

	for i in _FRAME_TREES.size():
		var ft: Vector3 = _FRAME_TREES[i]
		var fspot := Vector3(ft.x, terrain_height_at(ft.x, ft.z) - 0.12, ft.z)
		var fscale := rng.randf_range(1.04, 1.18)
		var ftilt := _random_tilt(rng, _MAX_TILT_RAD)
		var fyaw := rng.randf_range(0.0, TAU)
		if i % 2 == 0:
			scots_pines.append(_placed(fspot, fyaw, fscale * 0.56, Vector3.ONE, ftilt))
		elif i == 1:
			birch_green.append(_placed(fspot, fyaw, fscale * 0.56, Vector3.ONE, ftilt))
		else:
			birch_gold.append(_placed(fspot, fyaw, fscale * 0.55, Vector3.ONE, ftilt))
		var f2d := Vector2(ft.x, ft.z)
		if f2d.distance_to(_BLIND_SPOT) <= 78.0:
			near_tree_bases.append(f2d)

	var boulders_a: Array[Transform3D] = []
	var boulders_b: Array[Transform3D] = []
	var boulder_spots: Array[Vector2] = []
	var hero_boulders: Array[Vector2] = [
		Vector2(-14.8, -11.5),
		Vector2(14.5, -12.8),
		Vector2(-7.8, -4.5),
		Vector2(8.6, -5.2),
		Vector2(-19.5, -24.0),
		Vector2(19.2, -23.5),
	]
	for i in hero_boulders.size():
		var hb: Vector2 = hero_boulders[i]
		var use_a := (i % 2 == 0)
		var y_off := -0.14 if use_a else -0.22
		var hpos := Vector3(hb.x, terrain_height_at(hb.x, hb.y) + y_off, hb.y)
		var squash := Vector3(rng.randf_range(0.88, 1.22), rng.randf_range(0.70, 0.98), rng.randf_range(0.88, 1.22))
		var hxf := _placed(hpos, rng.randf_range(0.0, TAU), rng.randf_range(0.48, 0.72), squash, _random_tilt(rng, _MAX_TILT_RAD))
		if use_a:
			boulders_a.append(hxf)
		else:
			boulders_b.append(hxf)
		boulder_spots.append(hb)

	for i in boulder_count:
		var roll := rng.randf()
		var r2d: Vector2
		if roll < 0.35 and not near_tree_bases.is_empty():
			r2d = _sample_clustered_dry_2d(rng, near_tree_bases, 1.6, 3.6)
		elif roll < 0.65:
			r2d = _sample_shore_bank_2d(rng, 1.16, 1.42)
		else:
			r2d = _sample_dry_spot_2d(rng, true)
		var use_a := (i % 2 == 0)
		var y_off := -0.14 if use_a else -0.22
		var rpos := Vector3(r2d.x, terrain_height_at(r2d.x, r2d.y) + y_off, r2d.y)
		var squash := Vector3(rng.randf_range(0.85, 1.25), rng.randf_range(0.68, 1.02), rng.randf_range(0.85, 1.25))
		var rxf := _placed(rpos, rng.randf_range(0.0, TAU), rng.randf_range(0.42, 0.76), squash, _random_tilt(rng, _MAX_TILT_RAD))
		if use_a:
			boulders_a.append(rxf)
		else:
			boulders_b.append(rxf)
		if r2d.distance_to(_BLIND_SPOT) <= 68.0:
			boulder_spots.append(r2d)

	var bushes: Array[Transform3D] = []
	for _i in bush_count:
		var roll := rng.randf()
		var b2d: Vector2
		if roll < 0.45 and not near_tree_bases.is_empty():
			b2d = _sample_clustered_dry_2d(rng, near_tree_bases, 1.5, 3.4)
		elif roll < 0.70:
			b2d = _sample_shore_bank_2d(rng, 1.18, 1.44)
		else:
			b2d = _sample_dry_spot_2d(rng, true)
		var bpos := Vector3(b2d.x, terrain_height_at(b2d.x, b2d.y) - 0.04, b2d.y)
		var bsquash := Vector3(rng.randf_range(0.90, 1.15), rng.randf_range(0.85, 1.15), rng.randf_range(0.90, 1.15))
		bushes.append(_placed(bpos, rng.randf_range(0.0, TAU), rng.randf_range(0.62, 1.05), bsquash, _random_tilt(rng, _MAX_TILT_RAD)))

	var near_trees_66: Array[Vector2] = []
	for t2d in near_tree_bases:
		if t2d.distance_to(_BLIND_SPOT) <= 65.0:
			near_trees_66.append(t2d)

	var ferns: Array[Transform3D] = []
	for _i in fern_count:
		var roll := rng.randf()
		var f2d: Vector2
		if roll < 0.45 and not near_trees_66.is_empty():
			f2d = _sample_clustered_dry_2d(rng, near_trees_66, 1.1, 3.2, 68.0)
		elif roll < 0.70 and not boulder_spots.is_empty():
			f2d = _sample_clustered_dry_2d(rng, boulder_spots, 1.0, 2.3, 68.0)
		elif roll < 0.86:
			f2d = _sample_shore_bank_2d(rng, 1.14, 1.38, 68.0)
		else:
			f2d = _sample_meadow_spot_2d(rng, true, 68.0)
		var fpos := Vector3(f2d.x, terrain_height_at(f2d.x, f2d.y) - 0.04, f2d.y)
		var fsquash := Vector3(rng.randf_range(0.90, 1.12), rng.randf_range(0.85, 1.15), rng.randf_range(0.90, 1.12))
		ferns.append(_placed(fpos, rng.randf_range(0.0, TAU), rng.randf_range(0.42, 0.74), fsquash, _random_tilt(rng, _MAX_TILT_RAD)))

	var grass_short: Array[Transform3D] = []
	var grass_wispy: Array[Transform3D] = []
	for _i in grass_count:
		var roll := rng.randf()
		var g2d: Vector2
		var prefer_wispy := false
		if roll < 0.30:
			if not near_trees_66.is_empty() and (boulder_spots.is_empty() or rng.randf() < 0.65):
				g2d = _sample_clustered_dry_2d(rng, near_trees_66, 0.8, 2.4, 68.0)
			elif not boulder_spots.is_empty():
				g2d = _sample_clustered_dry_2d(rng, boulder_spots, 0.8, 2.1, 68.0)
			else:
				g2d = _sample_meadow_spot_2d(rng, true, 68.0)
			prefer_wispy = rng.randf() < 0.30
		elif roll < 0.60:
			g2d = _sample_shore_bank_2d(rng, 1.13, 1.42, 68.0)
			prefer_wispy = rng.randf() < 0.65
		else:
			g2d = _sample_meadow_spot_2d(rng, true, 68.0)
			prefer_wispy = rng.randf() < 0.15
		var gpos := Vector3(g2d.x, terrain_height_at(g2d.x, g2d.y) - 0.05, g2d.y)
		var gyaw := rng.randf_range(0.0, TAU)
		var gtilt := _random_tilt(rng, _MAX_TILT_RAD)
		if prefer_wispy:
			var wscale := Vector3(rng.randf_range(0.48, 0.82), rng.randf_range(0.42, 0.72), rng.randf_range(0.48, 0.82))
			grass_wispy.append(_placed(gpos, gyaw, 1.0, wscale, gtilt))
		else:
			var sscale := Vector3(rng.randf_range(0.55, 0.95), rng.randf_range(0.34, 0.58), rng.randf_range(0.55, 0.95))
			grass_short.append(_placed(gpos, gyaw, 1.0, sscale, gtilt))

	var wildflowers: Array[Transform3D] = []
	var flower_clumps: int = maxi(1, roundi(float(wildflower_count) * 0.5)) if wildflower_count > 0 else 0
	var patch_centers := _generate_flower_patches(rng, 22, 62.0)
	for i in flower_clumps:
		var center: Vector2 = patch_centers[i % patch_centers.size()]
		var ang := rng.randf_range(0.0, TAU)
		var rad := rng.randf_range(0.2, 3.6)
		var cand := Vector2(center.x + cos(ang) * rad, center.y + sin(ang) * rad)
		if not _is_dry_meadow(cand) or cand.distance_to(_BLIND_SPOT) > 66.0:
			continue
		var y := terrain_height_at(cand.x, cand.y) - 0.04
		var fl_scale := Vector3(rng.randf_range(0.90, 1.12), rng.randf_range(0.88, 1.12), rng.randf_range(0.90, 1.12))
		wildflowers.append(_placed(Vector3(cand.x, y, cand.y), rng.randf_range(0.0, TAU), rng.randf_range(0.20, 0.34), fl_scale, _random_tilt(rng, _MAX_TILT_RAD)))

	var logs: Array[Transform3D] = []
	var hero_logs: Array[Vector3] = [
		Vector3(-9.2, 0.0, -7.8),
		Vector3(10.8, 0.0, -9.2),
		Vector3(16.4, 0.0, -17.5),
	]
	for hl in hero_logs:
		var lpos := Vector3(hl.x, terrain_height_at(hl.x, hl.z) - 0.06, hl.z)
		logs.append(_placed(lpos, rng.randf_range(-0.6, 0.6), 1.0, Vector3(0.95, 0.95, 0.95)))
	for _i in log_count:
		var l2d := _sample_dry_spot_2d(rng, true)
		var lpos := Vector3(l2d.x, terrain_height_at(l2d.x, l2d.y) - 0.06, l2d.y)
		var lscale := Vector3(rng.randf_range(0.8, 1.35), rng.randf_range(0.85, 1.15), rng.randf_range(0.85, 1.15))
		logs.append(_placed(lpos, rng.randf_range(0.0, TAU), 1.0, lscale))

	var reeds: Array[Transform3D] = []
	var shore_rocks_a: Array[Transform3D] = []
	var shore_rocks_b: Array[Transform3D] = []
	var shore_pebbles: Array[Transform3D] = []
	var lily_pads: Array[Transform3D] = []
	_scatter_pond_props(rng, reeds, shore_rocks_a, shore_rocks_b, shore_pebbles, lily_pads)

	_add_instances("TallScotsPines", _prepare_tree_mesh(_PATH_PINE_SCOTS, 0.95), scots_pines, true)
	_add_instances("NordicSpruces", _prepare_tree_mesh(_PATH_PINE_SPRUCE, 0.90), nordic_spruces, true)
	_add_instances("ForestPines", _prepare_tree_mesh(_PATH_PINE_FOREST, 0.92), forest_pines, true)
	_add_instances("BirchGreen", _prepare_tree_mesh(_PATH_TREE_BIRCH, 0.90), birch_green, true)
	_add_instances("AlderGreen", _prepare_tree_mesh(_PATH_TREE_ALDER, 0.88), alder_green, true)
	_add_instances("BirchGold", _prepare_tree_mesh(_PATH_TREE_BIRCH, 0.90, Color(0.84, 0.62, 0.18), 0.92), birch_gold, true)
	_add_instances("AutumnRusset", _prepare_tree_mesh(_PATH_TREE_ALDER, 0.88, Color(0.70, 0.32, 0.14), 0.90), autumn_russet, true)

	_add_instances("Bushes", _prepare_foliage_mesh(_PATH_BUSH, true, 0.36, 0.65, false), bushes, true, 115.0)
	_add_instances("MossyBouldersA", _prepare_rock_mesh(_PATH_ROCK_A), boulders_a, true)
	_add_instances("MossyBouldersB", _prepare_rock_mesh(_PATH_ROCK_B), boulders_b, true)
	_add_instances("FallenLogs", _log_mesh(bark_mat, heartwood_mat, moss_mat), logs, true)

	_add_instances("GrassShort", _prepare_foliage_mesh(_PATH_GRASS_SHORT, false, 0.45, 0.55, true), grass_short, false, _SMALL_FOLIAGE_VISIBILITY_END)
	_add_instances("GrassWispy", _prepare_foliage_mesh(_PATH_GRASS_WISPY, false, 0.48, 0.55, true), grass_wispy, false, _SMALL_FOLIAGE_VISIBILITY_END)
	_add_instances("Ferns", _prepare_foliage_mesh(_PATH_FERN, true, 0.38, 0.50, true), ferns, false, _SMALL_FOLIAGE_VISIBILITY_END)
	_add_instances("Wildflowers", _prepare_foliage_mesh(_PATH_WILDFLOWER, true, 0.40, 0.60, true), wildflowers, false, _SMALL_FOLIAGE_VISIBILITY_END)
	_add_instances("Reeds", _reed_mesh(reed_mat, cattail_mat), reeds, false, _SMALL_FOLIAGE_VISIBILITY_END)
	_add_instances("ShoreRocksA", _prepare_rock_mesh(_PATH_ROCK_A), shore_rocks_a, false, _SMALL_FOLIAGE_VISIBILITY_END)
	_add_instances("ShoreRocksB", _prepare_rock_mesh(_PATH_ROCK_B), shore_rocks_b, false, _SMALL_FOLIAGE_VISIBILITY_END)
	_add_instances("ShorePebbles", _pebble_mesh(pebble_mat), shore_pebbles, false, _SMALL_FOLIAGE_VISIBILITY_END)
	_add_instances("LilyPads", _lily_pad_mesh(lily_mat), lily_pads, false, _SMALL_FOLIAGE_VISIBILITY_END)

	_build_ambient_insects(rng)


static func _pond_scale_at(angle: float) -> float:
	return (
		1.0
		+ 0.11 * sin(angle * 2.0 + 0.55)
		+ 0.08 * cos(angle * 3.0 - 0.75)
		+ 0.055 * sin(angle * 4.0 + 1.2)
		- 0.04 * cos(angle * 5.0 - 0.3)
	)


static func _pond_point(angle: float, radial_scale: float, y: float) -> Vector3:
	var contour := _pond_scale_at(angle) * radial_scale
	return Vector3(
		_POND_CENTER.x + cos(angle) * _POND_RADII.x * contour,
		y,
		_POND_CENTER.y + sin(angle) * _POND_RADII.y * contour
	)


static func _pond_norm_dist(pos: Vector2) -> float:
	var delta := pos - _POND_CENTER
	var angle := atan2(delta.y / _POND_RADII.y, delta.x / _POND_RADII.x)
	var contour := _pond_scale_at(angle)
	var nx := delta.x / (_POND_RADII.x * contour)
	var nz := delta.y / (_POND_RADII.y * contour)
	return sqrt(nx * nx + nz * nz)


static func _dist_to_segment_2d(p: Vector2, a: Vector2, b: Vector2) -> float:
	var ab := b - a
	var len_sq := ab.length_squared()
	if len_sq <= 0.00001:
		return p.distance_to(a)
	var t := clampf((p - a).dot(ab) / len_sq, 0.0, 1.0)
	return p.distance_to(a + ab * t)


static func _pier_endpoints() -> Array[Vector3]:
	var bank := _pond_point(_PIER_ANGLE, 1.18, 0.0)
	var target := _pond_point(_PIER_ANGLE, 0.45, 0.0)
	var dir := (target - bank)
	dir.y = 0.0
	dir = dir.normalized()
	var tip := bank + dir * _PIER_LENGTH
	return [bank, tip]


static func _near_pier(pos: Vector2, margin: float) -> bool:
	if not _pier_cached:
		var pts: Array[Vector3] = _pier_endpoints()
		var p0: Vector3 = pts[0]
		var p1: Vector3 = pts[1]
		_pier_p0_2d = Vector2(p0.x, p0.z)
		_pier_p1_2d = Vector2(p1.x, p1.z)
		_pier_cached = true
	return _dist_to_segment_2d(pos, _pier_p0_2d, _pier_p1_2d) < (_PIER_WIDTH * 0.5 + margin)


static func terrain_height_at(x: float, z: float) -> float:
	var p := Vector2(x, z)
	var stand_dist := _dist_to_segment_2d(p, Vector2(0.0, -1.2), Vector2(0.0, 6.8))
	var stand_blend := smoothstep(4.5, 11.5, stand_dist)
	if stand_blend <= 0.001:
		return 0.0

	var roll_small := 0.48 * sin(x * 0.048 + 0.4) * cos(z * 0.052 - 0.3)
	var roll_med := 0.55 * sin((x * 0.025 + z * 0.031) + 1.1) + 0.32 * cos(x * 0.075 - z * 0.068)
	var corridor_damp := 1.0
	if z >= -58.0 and z <= 12.0 and absf(x) < 34.0:
		corridor_damp = lerpf(0.32, 1.0, smoothstep(14.0, 34.0, absf(x)))

	var nx := x / 172.0
	var nz := (z - _VALLEY_CENTER_Z) / 118.0
	var valley_r := sqrt(nx * nx + nz * nz)
	var bowl_rise := smoothstep(0.68, 1.15, valley_r) * 4.4

	var meadow_h := (roll_small + roll_med) * corridor_damp + bowl_rise

	var d := _pond_norm_dist(p)
	var base_h := meadow_h
	if d <= 0.74:
		base_h = -0.82
	elif d <= 0.94:
		base_h = lerpf(-0.82, -0.36, smoothstep(0.74, 0.94, d))
	elif d <= 1.00:
		base_h = lerpf(-0.36, _WATER_Y, smoothstep(0.94, 1.00, d))
	elif d <= 1.15:
		base_h = lerpf(_WATER_Y, 0.06, smoothstep(1.00, 1.15, d))
	elif d <= 1.48:
		var bank_h := lerpf(0.06, 0.14, smoothstep(1.15, 1.32, d))
		base_h = lerpf(bank_h, meadow_h, smoothstep(1.15, 1.48, d))

	return base_h * stand_blend


func _inside_valley_ring(pos: Vector2) -> bool:
	if absf(pos.x) > valley_half_width or pos.y < valley_min_z or pos.y > valley_max_z:
		return false
	var nx := pos.x / 170.0
	var nz := (pos.y - _VALLEY_CENTER_Z) / 114.0
	return (nx * nx + nz * nz) <= 0.94


func _in_clearing_corridor(pos: Vector2) -> bool:
	if pos.distance_to(_BLIND_SPOT) < 12.5:
		return true
	if pos.y >= -6.0 and pos.y <= 18.0 and absf(pos.x) < 18.0:
		return true
	if pos.y >= -58.0 and pos.y < -6.0:
		var scallop := sin(pos.y * 0.14) * 3.8 + cos(pos.x * 0.11) * 2.2
		if absf(pos.x) < 31.0 + scallop:
			return true
	if _near_pier(pos, 3.2):
		return true
	return _pond_norm_dist(pos) < 1.32


func _is_dry_meadow(pos: Vector2) -> bool:
	if not _inside_valley_ring(pos):
		return false
	if pos.distance_to(_BLIND_SPOT) < 4.2:
		return false
	if _near_pier(pos, 1.95):
		return false
	return _pond_norm_dist(pos) >= 1.16


func _sample_tree_spot(rng: RandomNumberGenerator, occupied_grid: Dictionary) -> Vector3:
	for _attempt in 24:
		var cand := Vector2(
			rng.randf_range(-valley_half_width, valley_half_width),
			rng.randf_range(valley_min_z, valley_max_z)
		)
		if not _inside_valley_ring(cand) or _in_clearing_corridor(cand):
			continue
		var cx := floori(cand.x * 0.25)
		var cz := floori(cand.y * 0.25)
		var clear := true
		for dz in range(-1, 2):
			if not clear:
				break
			for dx in range(-1, 2):
				var key := Vector2i(cx + dx, cz + dz)
				if not occupied_grid.has(key):
					continue
				var cell_list: Array = occupied_grid[key]
				for other_var: Variant in cell_list:
					var other: Vector2 = other_var as Vector2
					if other.distance_squared_to(cand) < 14.44:
						clear = false
						break
				if not clear:
					break
		if clear:
			var cell := Vector2i(cx, cz)
			if not occupied_grid.has(cell):
				occupied_grid[cell] = []
			var bucket: Array = occupied_grid[cell]
			bucket.append(cand)
			var y := terrain_height_at(cand.x, cand.y) - 0.12
			return Vector3(cand.x, y, cand.y)
	return Vector3.INF


func _sample_dry_spot_2d(rng: RandomNumberGenerator, prefer_margin: bool) -> Vector2:
	for _attempt in 24:
		var cand: Vector2
		if prefer_margin and _attempt < 15 and rng.randf() < 0.72:
			cand = Vector2(rng.randf_range(-44.0, 44.0), rng.randf_range(-52.0, 10.0))
		else:
			cand = Vector2(rng.randf_range(-132.0, 132.0), rng.randf_range(-128.0, 26.0))
		if _is_dry_meadow(cand):
			return cand
	return Vector2(34.0, -20.0)


func _sample_meadow_spot_2d(
	rng: RandomNumberGenerator,
	foreground_heavy: bool = true,
	max_blind_dist: float = 0.0
) -> Vector2:
	for _attempt in 24:
		var roll := rng.randf()
		var cand: Vector2
		if max_blind_dist > 0.0:
			if roll < 0.60:
				cand = Vector2(rng.randf_range(-34.0, 34.0), rng.randf_range(-42.0, 8.0))
			else:
				cand = Vector2(rng.randf_range(-54.0, 54.0), rng.randf_range(-58.0, 16.0))
		elif foreground_heavy and roll < 0.56:
			cand = Vector2(rng.randf_range(-34.0, 34.0), rng.randf_range(-42.0, 8.0))
		elif roll < 0.84:
			cand = Vector2(rng.randf_range(-52.0, 52.0), rng.randf_range(-74.0, 16.0))
		else:
			cand = Vector2(rng.randf_range(-120.0, 120.0), rng.randf_range(-120.0, 24.0))
		if max_blind_dist > 0.0 and cand.distance_to(_BLIND_SPOT) > max_blind_dist:
			continue
		if _is_dry_meadow(cand):
			return cand
	return Vector2(24.0, -14.0)


func _sample_clustered_dry_2d(
	rng: RandomNumberGenerator,
	anchors: Array[Vector2],
	min_r: float,
	max_r: float,
	max_blind_dist: float = 0.0
) -> Vector2:
	if not anchors.is_empty():
		for _attempt in 18:
			var cluster_anchor: Vector2 = anchors[rng.randi() % anchors.size()]
			var ang := rng.randf_range(0.0, TAU)
			var rad := rng.randf_range(min_r, max_r)
			var cand := Vector2(cluster_anchor.x + cos(ang) * rad, cluster_anchor.y + sin(ang) * rad)
			if max_blind_dist > 0.0 and cand.distance_to(_BLIND_SPOT) > max_blind_dist:
				continue
			if _is_dry_meadow(cand):
				return cand
	return _sample_meadow_spot_2d(rng, true, max_blind_dist) if max_blind_dist > 0.0 else _sample_dry_spot_2d(rng, true)


func _sample_shore_bank_2d(
	rng: RandomNumberGenerator,
	min_radial: float,
	max_radial: float,
	max_blind_dist: float = 0.0
) -> Vector2:
	for _attempt in 18:
		var ang := rng.randf_range(0.0, TAU)
		var radial := rng.randf_range(min_radial, max_radial)
		var pt := _pond_point(ang, radial, 0.0)
		var cand := Vector2(pt.x, pt.z)
		if max_blind_dist > 0.0 and cand.distance_to(_BLIND_SPOT) > max_blind_dist:
			continue
		if _is_dry_meadow(cand):
			return cand
	return _sample_meadow_spot_2d(rng, true, max_blind_dist) if max_blind_dist > 0.0 else _sample_dry_spot_2d(rng, true)


func _generate_flower_patches(rng: RandomNumberGenerator, patch_count: int, max_blind_dist: float) -> Array[Vector2]:
	var patches: Array[Vector2] = []
	for _i in patch_count:
		if rng.randf() < 0.30:
			patches.append(_sample_shore_bank_2d(rng, 1.16, 1.40, max_blind_dist))
		else:
			patches.append(_sample_meadow_spot_2d(rng, true, max_blind_dist))
	return patches


func _scatter_pond_props(
	rng: RandomNumberGenerator,
	reeds: Array[Transform3D],
	shore_rocks_a: Array[Transform3D],
	shore_rocks_b: Array[Transform3D],
	shore_pebbles: Array[Transform3D],
	lily_pads: Array[Transform3D]
) -> void:
	var clump_count := 20
	var clump_angles: Array[float] = []
	for c in clump_count:
		var base_ang := (TAU * float(c) / float(clump_count)) + rng.randf_range(-0.12, 0.12)
		# Keep the view corridor straight out over the cove open.
		if absf(wrapf(base_ang - PI * 0.5, -PI, PI)) < 0.24 and rng.randf() < 0.65:
			continue
		clump_angles.append(base_ang)

	var placed_reeds := 0
	var attempts := 0
	while placed_reeds < reed_count and attempts < reed_count * 4 and not clump_angles.is_empty():
		attempts += 1
		var ang: float = clump_angles[attempts % clump_angles.size()] + rng.randf_range(-0.12, 0.12)
		var radial := rng.randf_range(0.91, 1.12)
		var pt := _pond_point(ang, radial, 0.0)
		if _near_pier(Vector2(pt.x, pt.z), 1.5):
			continue
		pt.y = minf(terrain_height_at(pt.x, pt.z), _WATER_Y - 0.04) - 0.05
		var rscale := Vector3(rng.randf_range(0.85, 1.3), rng.randf_range(0.82, 1.25), rng.randf_range(0.85, 1.3))
		reeds.append(_placed(pt, rng.randf_range(0.0, TAU), 1.0, rscale))
		placed_reeds += 1

	var placed_rocks := 0
	attempts = 0
	while placed_rocks < 60 and attempts < 180:
		attempts += 1
		var ang := rng.randf_range(0.0, TAU)
		var radial := rng.randf_range(0.96, 1.18)
		var pt := _pond_point(ang, radial, 0.0)
		if _near_pier(Vector2(pt.x, pt.z), 1.4):
			continue
		var use_a := (placed_rocks % 2 == 0)
		var y_off := -0.10 if use_a else -0.14
		pt.y = terrain_height_at(pt.x, pt.z) + y_off
		var rsquash := Vector3(rng.randf_range(0.90, 1.30), rng.randf_range(0.55, 0.88), rng.randf_range(0.90, 1.30))
		var rxf := _placed(pt, rng.randf_range(0.0, TAU), rng.randf_range(0.18, 0.34), rsquash, _random_tilt(rng, _MAX_TILT_RAD))
		if use_a:
			shore_rocks_a.append(rxf)
		else:
			shore_rocks_b.append(rxf)
		placed_rocks += 1

	var placed_pebbles := 0
	attempts = 0
	while placed_pebbles < 115 and attempts < 280:
		attempts += 1
		var ang := rng.randf_range(0.0, TAU)
		var radial := rng.randf_range(0.97, 1.15)
		var pt := _pond_point(ang, radial, 0.0)
		if _near_pier(Vector2(pt.x, pt.z), 1.3):
			continue
		pt.y = terrain_height_at(pt.x, pt.z) - 0.02
		var pscale := Vector3(rng.randf_range(0.75, 1.5), rng.randf_range(0.45, 0.85), rng.randf_range(0.75, 1.4))
		shore_pebbles.append(_placed(pt, rng.randf_range(0.0, TAU), rng.randf_range(0.65, 1.25), pscale))
		placed_pebbles += 1

	var placed_lilies := 0
	attempts = 0
	while placed_lilies < 34 and attempts < 120:
		attempts += 1
		var ang := rng.randf_range(0.0, TAU)
		var radial := rng.randf_range(0.44, 0.89)
		var pt := _pond_point(ang, radial, _WATER_Y + 0.012)
		if _near_pier(Vector2(pt.x, pt.z), 1.5):
			continue
		lily_pads.append(_placed(pt, rng.randf_range(0.0, TAU), rng.randf_range(0.78, 1.32)))
		placed_lilies += 1


func _build_terrain() -> void:
	var xs := PackedFloat32Array([-235.0, -195.0, -155.0, -120.0, -90.0, -68.0, -50.0, -38.0])
	for ix in range(-32, 33, 2):
		xs.append(float(ix))
	xs.append_array(PackedFloat32Array([38.0, 50.0, 68.0, 90.0, 120.0, 155.0, 195.0, 235.0]))

	var zs := PackedFloat32Array([-225.0, -185.0, -150.0, -120.0, -95.0, -75.0, -60.0, -48.0])
	for iz in range(-40, 11, 2):
		zs.append(float(iz))
	zs.append_array(PackedFloat32Array([16.0, 26.0, 42.0, 70.0, 115.0, 175.0]))

	var nx := xs.size()
	var nz := zs.size()
	var grid: Array[Vector3] = []
	grid.resize(nx * nz)
	var grid_colors := PackedColorArray()
	grid_colors.resize(nx * nz)

	for iz in nz:
		var bz: float = zs[iz]
		for ix in nx:
			var bx: float = xs[ix]
			var jx := 0.0
			var jz := 0.0
			var edge := (ix <= 1 or ix >= nx - 2 or iz <= 1 or iz >= nz - 2)
			var in_blind_pad := _dist_to_segment_2d(Vector2(bx, bz), Vector2(0.0, -1.2), Vector2(0.0, 6.8)) <= 7.0
			if not edge and not in_blind_pad:
				jx = sin(bx * 1.37 + bz * 0.91) * 0.25
				jz = cos(bx * 0.83 - bz * 1.49) * 0.25
			var vx := bx + jx
			var vz := bz + jz
			var idx := iz * nx + ix
			var vpos := Vector3(vx, terrain_height_at(vx, vz), vz)
			grid[idx] = vpos
			grid_colors[idx] = _terrain_base_color(vpos)

	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)

	for iz in nz - 1:
		for ix in nx - 1:
			var i00 := iz * nx + ix
			var i10 := i00 + 1
			var i01 := (iz + 1) * nx + ix
			var i11 := i01 + 1
			if (ix + iz) % 2 == 0:
				_emit_terrain_tri(st, grid[i00], grid[i10], grid[i11], grid_colors[i00], grid_colors[i10], grid_colors[i11])
				_emit_terrain_tri(st, grid[i00], grid[i11], grid[i01], grid_colors[i00], grid_colors[i11], grid_colors[i01])
			else:
				_emit_terrain_tri(st, grid[i00], grid[i10], grid[i01], grid_colors[i00], grid_colors[i10], grid_colors[i01])
				_emit_terrain_tri(st, grid[i10], grid[i11], grid[i01], grid_colors[i10], grid_colors[i11], grid_colors[i01])

	var mesh := st.commit()
	var mat := StandardMaterial3D.new()
	mat.vertex_color_use_as_albedo = true
	mat.roughness = 0.96
	mat.metallic = 0.0
	mat.specular_mode = BaseMaterial3D.SPECULAR_DISABLED
	if mesh.get_surface_count() > 0:
		mesh.surface_set_material(0, mat)

	var terrain := MeshInstance3D.new()
	terrain.name = "Terrain"
	terrain.mesh = mesh
	terrain.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	terrain.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
	add_child(terrain)

	var body := StaticBody3D.new()
	body.name = "TerrainBody"
	body.collision_layer = 1
	body.collision_mask = 0
	body.add_to_group("terrain_ground")
	var col := CollisionShape3D.new()
	col.shape = mesh.create_trimesh_shape()
	body.add_child(col)
	terrain.add_child(body)


func _emit_terrain_tri(
	st: SurfaceTool,
	a: Vector3,
	b: Vector3,
	c: Vector3,
	ca: Color,
	cb: Color,
	cc: Color
) -> void:
	var centroid := (a + b + c) / 3.0
	var jitter := 0.028 * sin(centroid.x * 0.71 + centroid.z * 1.13)
	_emit_colored_tri(st, a, b, c, _apply_facet_jitter(ca, jitter), _apply_facet_jitter(cb, jitter), _apply_facet_jitter(cc, jitter))


func _apply_facet_jitter(col: Color, facet_jitter: float) -> Color:
	return Color(
		clampf(col.r + facet_jitter, 0.0, 1.0),
		clampf(col.g + facet_jitter * 1.05, 0.0, 1.0),
		clampf(col.b + facet_jitter * 0.7, 0.0, 1.0)
	)


func _terrain_base_color(v: Vector3) -> Color:
	var d := _pond_norm_dist(Vector2(v.x, v.z))
	if d < 0.88:
		return _COL_SILT
	if d < 1.01:
		return _COL_SILT.lerp(_COL_WET_SHORE, smoothstep(0.88, 1.01, d))
	if d < 1.14:
		return _COL_WET_SHORE.lerp(_COL_SAND, smoothstep(1.01, 1.14, d))
	if d < 1.32:
		return _COL_SAND.lerp(_COL_BANK_GRASS, smoothstep(1.14, 1.32, d))
	var sun_wave := 0.5 + 0.5 * sin(v.x * 0.085 + 0.7) * cos(v.z * 0.092 - 0.5)
	var forest_blend := smoothstep(26.0, 74.0, maxf(absf(v.x), absf(v.z + 25.0) * 0.75))
	var base := _COL_BANK_GRASS.lerp(_COL_MEADOW, smoothstep(1.32, 1.65, d))
	base = base.lerp(_COL_SUNLIT_GRASS, sun_wave * 0.55)
	base = base.lerp(_COL_MOSS_SHADE, forest_blend * 0.52)
	var soil_patch := smoothstep(0.55, 0.92, sin(v.x * 0.14 - 0.9) * sin(v.z * 0.12 + 0.4))
	return base.lerp(_COL_WARM_EARTH, soil_patch * 0.28 * forest_blend)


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
		var fx := cos(ang) * inner_radii.x * wave_r
		var fz := _VALLEY_CENTER_Z + sin(ang) * inner_radii.y * wave_r
		var foot := Vector3(fx, terrain_height_at(fx, fz) - 2.5, fz)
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
		var a0: Vector3 = foot_ring[i]
		var a1: Vector3 = foot_ring[j]
		var b0: Vector3 = crest_ring[i]
		var b1: Vector3 = crest_ring[j]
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


func _build_pond_water() -> void:
	var segs := 48
	var water_st := SurfaceTool.new()
	water_st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var water_scales := PackedFloat32Array([0.22, 0.46, 0.70, 0.90, 1.07])
	var water_rings: Array[PackedVector3Array] = []
	for r in water_scales.size():
		var ring := PackedVector3Array()
		for i in segs:
			var ang := TAU * float(i) / float(segs)
			var wobble := 0.03 * sin(ang * 7.0 + float(r) * 1.9) if r < water_scales.size() - 1 else 0.0
			ring.append(_pond_point(ang, water_scales[r] + wobble, _WATER_Y))
		water_rings.append(ring)

	var center_pt := Vector3(_POND_CENTER.x, _WATER_Y, _POND_CENTER.y)
	var inner_ring: PackedVector3Array = water_rings[0]
	for i in segs:
		var j := (i + 1) % segs
		_emit_tri(water_st, center_pt, inner_ring[i], inner_ring[j], Vector3.UP)
	for r in water_rings.size() - 1:
		var a: PackedVector3Array = water_rings[r]
		var b: PackedVector3Array = water_rings[r + 1]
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

	var water_body := StaticBody3D.new()
	water_body.name = "PondWaterBody"
	water_body.collision_layer = 1
	water_body.collision_mask = 0
	water_body.add_to_group("pond_water")
	var water_col := CollisionShape3D.new()
	water_col.shape = water_mesh.create_trimesh_shape()
	water_body.add_child(water_col)
	water_node.add_child(water_body)


func _build_wooden_pier() -> void:
	var pts: Array[Vector3] = _pier_endpoints()
	var bank: Vector3 = pts[0]
	var tip: Vector3 = pts[1]
	var fwd := Vector3(tip.x - bank.x, 0.0, tip.z - bank.z)
	var total_len := fwd.length()
	fwd /= maxf(total_len, 0.001)
	var yaw := atan2(fwd.x, fwd.z)

	var deck_y := _WATER_Y + 0.36
	var weathered_mat := _mat(Color.html("#6f5f4d"), 0.90)
	var bleached_mat := _mat(Color.html("#877763"), 0.88)
	var piling_mat := _mat(Color.html("#43392e"), 0.94)
	var iron_mat := _mat(Color.html("#3b3430"), 0.65)
	var rope_mat := _mat(Color.html("#b39b6e"), 0.95)

	var mesh := ArrayMesh.new()

	# Surface 0: weathered structural wood (stringers, cross-joists, crate)
	var struct_st := SurfaceTool.new()
	struct_st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for sx in PackedFloat32Array([-_PIER_WIDTH * 0.38, _PIER_WIDTH * 0.38]):
		_append_box(struct_st, Vector3(sx, deck_y - 0.075, total_len * 0.5), Vector3(0.11, 0.12, total_len - 0.16), Vector3.ZERO)
	for j in 5:
		var jz := lerpf(0.25, total_len - 0.25, float(j) / 4.0)
		_append_box(struct_st, Vector3(0.0, deck_y - 0.135, jz), Vector3(_PIER_WIDTH * 0.90, 0.09, 0.11), Vector3.ZERO)
	# Small weathered wooden supply/decoy crate near front-left corner of pier
	_append_box(struct_st, Vector3(-0.56, deck_y + 0.19, total_len - 1.15), Vector3(0.46, 0.32, 0.36), Vector3(0.0, 0.18, 0.0))
	struct_st.commit(mesh)

	# Surface 1: bleached deck planks & shore ramp
	var plank_st := SurfaceTool.new()
	plank_st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var plank_count := 17
	var step := total_len / float(plank_count)
	for p in plank_count:
		var pz := (float(p) + 0.5) * step
		var wobble_y := sin(float(p) * 2.1) * 0.005
		var wobble_yaw := cos(float(p) * 3.7) * 0.018
		var pw := _PIER_WIDTH + sin(float(p) * 1.9) * 0.05
		var pt := step * 0.84
		_append_box(plank_st, Vector3(0.0, deck_y + wobble_y, pz), Vector3(pw, 0.055, pt), Vector3(0.0, wobble_yaw, 0.0))
	# Shore ramp plank gently meeting the bank earth
	_append_box(plank_st, Vector3(0.0, deck_y - 0.05, -0.34), Vector3(_PIER_WIDTH * 0.92, 0.055, 0.72), Vector3(-0.18, 0.0, 0.0))
	plank_st.commit(mesh)

	# Surface 2: dark wet pilings & mooring bollard anchored into pond bed
	var piling_st := SurfaceTool.new()
	piling_st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var piling_bottom := -1.15
	for row in 4:
		var rz := lerpf(0.55, total_len - 0.25, float(row) / 3.0)
		for side in PackedFloat32Array([-_PIER_WIDTH * 0.44, _PIER_WIDTH * 0.44]):
			var top := deck_y + (0.28 if row == 3 and side > 0.0 else (0.14 if row >= 2 else 0.02))
			var ph := top - piling_bottom
			var tilt := Vector3(sin(float(row) * 2.4 + side) * 0.025, float(row) * 0.3, cos(float(row) * 1.9 - side) * 0.025)
			_append_cylinder(piling_st, 0.095, 0.088, ph, 7, Transform3D(Basis.from_euler(tilt), Vector3(side, piling_bottom + ph * 0.5, rz)))
	piling_st.commit(mesh)

	# Surface 3: iron cleat on mooring bollard
	var iron_st := SurfaceTool.new()
	iron_st.begin(Mesh.PRIMITIVE_TRIANGLES)
	_append_box(iron_st, Vector3(_PIER_WIDTH * 0.34, deck_y + 0.04, total_len - 0.35), Vector3(0.06, 0.045, 0.22), Vector3.ZERO)
	iron_st.commit(mesh)

	# Surface 4: coiled dock rope around tall front-right bollard & deck coil
	var rope_st := SurfaceTool.new()
	rope_st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var bollard_x := _PIER_WIDTH * 0.44
	var bollard_z := total_len - 0.25
	for wrap_idx in 2:
		_append_cylinder(rope_st, 0.115, 0.115, 0.038, 8, _lift_at(Vector3(bollard_x, deck_y + 0.10 + float(wrap_idx) * 0.042, bollard_z)))
	_append_cylinder(rope_st, 0.18, 0.16, 0.05, 8, _lift_at(Vector3(_PIER_WIDTH * 0.22, deck_y + 0.052, total_len - 0.55)))
	rope_st.commit(mesh)

	if mesh.get_surface_count() >= 5:
		mesh.surface_set_material(0, weathered_mat)
		mesh.surface_set_material(1, bleached_mat)
		mesh.surface_set_material(2, piling_mat)
		mesh.surface_set_material(3, iron_mat)
		mesh.surface_set_material(4, rope_mat)

	var pier := MeshInstance3D.new()
	pier.name = "WoodenPier"
	pier.mesh = mesh
	pier.position = Vector3(bank.x, 0.0, bank.z)
	pier.rotation.y = yaw
	pier.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	pier.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
	add_child(pier)

	var body := StaticBody3D.new()
	body.name = "WoodenPierBody"
	body.collision_layer = 1
	body.collision_mask = 0
	body.add_to_group("wood_pier")
	var col := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(_PIER_WIDTH + 0.15, 0.34, total_len + 0.75)
	col.shape = box
	col.position = Vector3(0.0, deck_y - 0.14, (total_len - 0.35) * 0.5)
	body.add_child(col)
	pier.add_child(body)


func _build_decoys(rng: RandomNumberGenerator) -> void:
	var drake_mesh := _decoy_mesh(true)
	var hen_mesh := _decoy_mesh(false)
	var spots: Array[Dictionary] = [
		{ "pos": Vector2(-6.8, -17.2), "yaw": 2.45, "drake": true },
		{ "pos": Vector2(-4.9, -18.8), "yaw": 1.92, "drake": false },
		{ "pos": Vector2(5.4, -16.8), "yaw": -2.35, "drake": true },
		{ "pos": Vector2(7.6, -19.2), "yaw": -1.78, "drake": false },
	]
	for i in spots.size():
		var spec: Dictionary = spots[i]
		var p2: Vector2 = spec["pos"]
		var base_yaw: float = spec["yaw"]
		var is_drake: bool = spec["drake"]
		var base_pos := Vector3(p2.x, _WATER_Y + 0.015, p2.y)
		var decoy := MeshInstance3D.new()
		decoy.name = "Decoy%d" % i
		decoy.mesh = drake_mesh if is_drake else hen_mesh
		decoy.position = base_pos
		decoy.rotation.y = base_yaw
		decoy.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
		decoy.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
		add_child(decoy)
		_decoys.append({
			"node": decoy,
			"base_pos": base_pos,
			"base_yaw": base_yaw,
			"phase": rng.randf_range(0.0, TAU),
		})


func _decoy_mesh(is_drake: bool) -> ArrayMesh:
	var mesh := ArrayMesh.new()
	var hull_mat := _mat(Color.html("#6e675d") if is_drake else Color.html("#7a634c"), 0.85)
	var chest_mat := _mat(Color.html("#6c3b28") if is_drake else Color.html("#634f3d"), 0.85)
	var head_mat := _mat(Color.html("#1d4d32") if is_drake else Color.html("#5a4736"), 0.82)
	var bill_mat := _mat(Color.html("#bfa442") if is_drake else Color.html("#a8874a"), 0.78)
	var accent_mat := _mat(Color.html("#eef2ea") if is_drake else Color.html("#3d3025"), 0.86)

	var hull_st := SurfaceTool.new()
	hull_st.begin(Mesh.PRIMITIVE_TRIANGLES)
	_append_sphere_to(hull_st, 1.0, 7, 4, Transform3D(Basis.from_scale(Vector3(0.16, 0.115, 0.25)), Vector3(0.0, 0.05, -0.02)))
	var tail := PrismMesh.new()
	tail.size = Vector3(0.12, 0.09, 0.16)
	hull_st.append_from(tail, 0, Transform3D(Basis(Vector3.RIGHT, -1.2), Vector3(0.0, 0.11, 0.22)))
	hull_st.commit(mesh)

	var chest_st := SurfaceTool.new()
	chest_st.begin(Mesh.PRIMITIVE_TRIANGLES)
	_append_sphere_to(chest_st, 1.0, 6, 4, Transform3D(Basis.from_scale(Vector3(0.135, 0.11, 0.13)), Vector3(0.0, 0.09, -0.17)))
	_append_cylinder(chest_st, 0.068, 0.056, 0.12, 6, Transform3D(Basis(Vector3.RIGHT, 0.22), Vector3(0.0, 0.20, -0.21)))
	chest_st.commit(mesh)

	var head_st := SurfaceTool.new()
	head_st.begin(Mesh.PRIMITIVE_TRIANGLES)
	_append_sphere_to(head_st, 1.0, 7, 4, Transform3D(Basis.from_scale(Vector3(0.068, 0.066, 0.082)), Vector3(0.0, 0.275, -0.24)))
	head_st.commit(mesh)

	var bill_st := SurfaceTool.new()
	bill_st.begin(Mesh.PRIMITIVE_TRIANGLES)
	_append_box(bill_st, Vector3(0.0, 0.26, -0.335), Vector3(0.052, 0.026, 0.095), Vector3(0.12, 0.0, 0.0))
	bill_st.commit(mesh)

	var accent_st := SurfaceTool.new()
	accent_st.begin(Mesh.PRIMITIVE_TRIANGLES)
	if is_drake:
		_append_cylinder(accent_st, 0.064, 0.060, 0.024, 6, Transform3D(Basis(Vector3.RIGHT, 0.20), Vector3(0.0, 0.225, -0.22)))
	else:
		_append_box(accent_st, Vector3(0.0, 0.14, 0.04), Vector3(0.24, 0.04, 0.22), Vector3.ZERO)
	accent_st.commit(mesh)

	mesh.surface_set_material(0, hull_mat)
	mesh.surface_set_material(1, chest_mat)
	mesh.surface_set_material(2, head_mat)
	mesh.surface_set_material(3, bill_mat)
	mesh.surface_set_material(4, accent_mat)
	return mesh


func _build_ambient_insects(rng: RandomNumberGenerator) -> void:
	var df_body_mat := _mat(Color.html("#26828e"), 0.55)
	var bf_body_mat := _mat(Color.html("#3d2e22"), 0.85)
	var df_wing_mat := StandardMaterial3D.new()
	df_wing_mat.albedo_color = Color(0.82, 0.95, 1.0, 0.62)
	df_wing_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	df_wing_mat.roughness = 0.25
	df_wing_mat.cull_mode = BaseMaterial3D.CULL_DISABLED

	var bf_gold_mat := _mat(Color.html("#f2d26b"), 0.82)
	bf_gold_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	var bf_amber_mat := _mat(Color.html("#e89c45"), 0.82)
	bf_amber_mat.cull_mode = BaseMaterial3D.CULL_DISABLED

	var df_body_mesh := _cylinder(0.012, 0.008, 0.16, 5)
	var df_wing_l_mesh := _insect_wing_mesh(0.11, 0.036, true, df_wing_mat)
	var df_wing_r_mesh := _insect_wing_mesh(0.11, 0.036, false, df_wing_mat)

	var bf_body_mesh := _cylinder(0.011, 0.009, 0.08, 4)
	var bf_gold_l_mesh := _insect_wing_mesh(0.095, 0.075, true, bf_gold_mat)
	var bf_gold_r_mesh := _insect_wing_mesh(0.095, 0.075, false, bf_gold_mat)
	var bf_amber_l_mesh := _insect_wing_mesh(0.095, 0.075, true, bf_amber_mat)
	var bf_amber_r_mesh := _insect_wing_mesh(0.095, 0.075, false, bf_amber_mat)

	var configs: Array[Dictionary] = [
		{ "pos": Vector3(-12.5, 0.78, -14.2), "radii": Vector2(2.4, 1.6), "dragonfly": true, "speed": 0.95 },
		{ "pos": Vector3(-6.2, 0.62, -12.6), "radii": Vector2(2.8, 1.5), "dragonfly": true, "speed": 1.05 },
		{ "pos": Vector3(8.5, 0.72, -13.2), "radii": Vector2(3.1, 1.7), "dragonfly": true, "speed": 0.88 },
		{ "pos": Vector3(14.8, 0.85, -17.5), "radii": Vector2(2.5, 1.9), "dragonfly": true, "speed": 1.02 },
		{ "pos": Vector3(-5.2, 0.92, -6.2), "radii": Vector2(1.9, 1.3), "dragonfly": false, "speed": 0.58 },
		{ "pos": Vector3(6.4, 0.84, -7.4), "radii": Vector2(2.2, 1.4), "dragonfly": false, "speed": 0.52 },
		{ "pos": Vector3(-13.8, 0.96, -9.8), "radii": Vector2(1.8, 1.5), "dragonfly": false, "speed": 0.62 },
	]

	for i in configs.size():
		var cfg: Dictionary = configs[i]
		var is_df: bool = cfg["dragonfly"]
		var center: Vector3 = cfg["pos"]
		var root := Node3D.new()
		root.name = "AmbientInsect%d" % i
		root.position = center
		add_child(root)

		var body := MeshInstance3D.new()
		body.mesh = df_body_mesh if is_df else bf_body_mesh
		body.rotation.x = PI * 0.5
		body.material_override = df_body_mat if is_df else bf_body_mat
		body.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		body.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
		root.add_child(body)

		var wing_l := MeshInstance3D.new()
		var wing_r := MeshInstance3D.new()
		if is_df:
			wing_l.mesh = df_wing_l_mesh
			wing_r.mesh = df_wing_r_mesh
		elif i % 2 == 0:
			wing_l.mesh = bf_gold_l_mesh
			wing_r.mesh = bf_gold_r_mesh
		else:
			wing_l.mesh = bf_amber_l_mesh
			wing_r.mesh = bf_amber_r_mesh
		wing_l.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		wing_r.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		wing_l.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
		wing_r.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
		root.add_child(wing_l)
		root.add_child(wing_r)

		_insects.append({
			"node": root,
			"center": center,
			"radii": cfg["radii"],
			"speed": cfg["speed"],
			"phase": rng.randf_range(0.0, TAU),
			"bob_amp": 0.16 if is_df else 0.24,
			"flap_speed": 28.0 if is_df else 13.0,
			"flap_amp": 0.48 if is_df else 0.72,
			"wing_l": wing_l,
			"wing_r": wing_r,
		})


func _insect_wing_mesh(span: float, chord: float, is_left: bool, mat: Material) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var sign_x := -1.0 if is_left else 1.0
	var root_f := Vector3(0.0, 0.0, -chord * 0.35)
	var root_b := Vector3(0.0, 0.0, chord * 0.35)
	var tip_f := Vector3(sign_x * span, 0.01, -chord * 0.55)
	var tip_b := Vector3(sign_x * span * 0.85, 0.01, chord * 0.45)
	_emit_tri(st, root_f, tip_f, tip_b, Vector3.UP)
	_emit_tri(st, root_f, tip_b, root_b, Vector3.UP)
	var mesh := st.commit()
	if mesh.get_surface_count() > 0:
		mesh.surface_set_material(0, mat)
	return mesh


func _emit_tri(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, up_hint: Vector3) -> void:
	var n := (c - a).cross(b - a)
	if n.length_squared() <= 0.000001:
		return
	n = n.normalized()
	if n.dot(up_hint) < 0.0:
		var tmp := b
		b = c
		c = tmp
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
		var tmp := b
		b = c
		c = tmp
		var tmp_c := cb
		cb = cc
		cc = tmp_c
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
	var rot_basis := Basis.from_euler(Vector3(tilt.x, yaw, tilt.y))
	var xform_basis := rot_basis * Basis.from_scale(extra_scale * uniform)
	return Transform3D(xform_basis, spot)


func _random_tilt(rng: RandomNumberGenerator, max_rad: float = _MAX_TILT_RAD) -> Vector2:
	return Vector2(rng.randf_range(-max_rad, max_rad), rng.randf_range(-max_rad, max_rad))


func _add_instances(
	node_name: String,
	mesh: Mesh,
	xforms: Array[Transform3D],
	cast_shadows: bool,
	visibility_end: float = 0.0
) -> void:
	if mesh == null or xforms.is_empty():
		return
	var multi := MultiMesh.new()
	multi.transform_format = MultiMesh.TRANSFORM_3D
	multi.mesh = mesh
	multi.instance_count = xforms.size()
	var buf := PackedFloat32Array()
	buf.resize(xforms.size() * 12)
	var offset_idx := 0
	for xf in xforms:
		var b := xf.basis
		var o := xf.origin
		buf[offset_idx] = b.x.x
		buf[offset_idx + 1] = b.y.x
		buf[offset_idx + 2] = b.z.x
		buf[offset_idx + 3] = o.x
		buf[offset_idx + 4] = b.x.y
		buf[offset_idx + 5] = b.y.y
		buf[offset_idx + 6] = b.z.y
		buf[offset_idx + 7] = o.y
		buf[offset_idx + 8] = b.x.z
		buf[offset_idx + 9] = b.y.z
		buf[offset_idx + 10] = b.z.z
		buf[offset_idx + 11] = o.z
		offset_idx += 12
	multi.buffer = buf
	var mm_inst := MultiMeshInstance3D.new()
	mm_inst.name = node_name
	mm_inst.multimesh = multi
	mm_inst.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if cast_shadows else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mm_inst.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
	mm_inst.extra_cull_margin = 4.0
	if visibility_end > 0.0:
		mm_inst.visibility_range_end = visibility_end
	add_child(mm_inst)


func _find_first_mesh_instance(node: Node) -> MeshInstance3D:
	if node is MeshInstance3D:
		var mi := node as MeshInstance3D
		if mi.mesh != null:
			return mi
	for child in node.get_children():
		var found := _find_first_mesh_instance(child)
		if found != null:
			return found
	return null


func _extract_gltf_mesh(path: String) -> Mesh:
	if not ResourceLoader.exists(path):
		return null
	var packed := load(path) as PackedScene
	if packed == null:
		return null
	var root_node := packed.instantiate()
	if root_node == null:
		return null
	var mesh_inst := _find_first_mesh_instance(root_node)
	if mesh_inst == null or mesh_inst.mesh == null:
		root_node.free()
		return null
	var dup_mesh := mesh_inst.mesh.duplicate(false) as Mesh
	if dup_mesh != null:
		for surf_idx in dup_mesh.get_surface_count():
			var mat := mesh_inst.get_active_material(surf_idx)
			if mat != null:
				dup_mesh.surface_set_material(surf_idx, mat)
	root_node.free()
	return dup_mesh


func _prepare_opaque_standard_mat(src_mat: Material, target_roughness: float) -> StandardMaterial3D:
	var mat: StandardMaterial3D
	if src_mat is StandardMaterial3D:
		mat = (src_mat as StandardMaterial3D).duplicate(false) as StandardMaterial3D
	else:
		mat = StandardMaterial3D.new()
		if src_mat is BaseMaterial3D:
			var base := src_mat as BaseMaterial3D
			mat.albedo_color = base.albedo_color
			mat.albedo_texture = base.albedo_texture
			mat.normal_enabled = base.normal_enabled
			mat.normal_texture = base.normal_texture
			mat.cull_mode = base.cull_mode
	mat.vertex_color_use_as_albedo = false
	mat.transparency = BaseMaterial3D.TRANSPARENCY_DISABLED
	mat.roughness = target_roughness
	mat.metallic = 0.0
	if target_roughness >= 0.96:
		mat.specular_mode = BaseMaterial3D.SPECULAR_DISABLED
	return mat


func _prepare_tree_mesh(
	path: String,
	sway_mult: float,
	recolor_target: Color = Color.WHITE,
	recolor_amount: float = 0.0
) -> Mesh:
	var mesh := _extract_gltf_mesh(path)
	if mesh == null:
		return null
	var aabb := mesh.get_aabb()
	var h_start := aabb.position.y + aabb.size.y * 0.25
	var h_span := maxf(aabb.size.y * 0.75, 0.5)
	for surf_idx in mesh.get_surface_count():
		var src_mat := mesh.surface_get_material(surf_idx)
		var mat_name := src_mat.resource_name.to_lower() if src_mat != null else ""
		var has_normal := (src_mat is BaseMaterial3D) and (src_mat as BaseMaterial3D).normal_enabled
		if "bark" in mat_name or has_normal:
			mesh.surface_set_material(surf_idx, _prepare_opaque_standard_mat(src_mat, 0.94))
		else:
			var cutout := 0.25
			var tex: Texture2D = null
			var tint := Color.WHITE
			if src_mat is BaseMaterial3D:
				var base := src_mat as BaseMaterial3D
				cutout = maxf(base.alpha_scissor_threshold, 0.25)
				tex = base.albedo_texture
				tint = base.albedo_color
			var sm := ShaderMaterial.new()
			sm.shader = _get_textured_cutout_wind_shader()
			if tex != null:
				sm.set_shader_parameter("albedo_tex", tex)
			sm.set_shader_parameter("albedo_tint", tint)
			sm.set_shader_parameter("recolor_target", recolor_target)
			sm.set_shader_parameter("recolor_amount", recolor_amount)
			sm.set_shader_parameter("alpha_cutoff", cutout)
			sm.set_shader_parameter("roughness_val", 0.94)
			sm.set_shader_parameter("root_ao_strength", 0.0)
			sm.set_shader_parameter("sway_strength", wind_sway_strength * sway_mult)
			sm.set_shader_parameter("sway_speed", wind_sway_speed)
			sm.set_shader_parameter("height_start", h_start)
			sm.set_shader_parameter("height_span", h_span)
			sm.set_shader_parameter("flutter_freq", 0.35)
			mesh.surface_set_material(surf_idx, sm)
	return mesh


func _prepare_foliage_mesh(
	path: String,
	use_cutout: bool,
	sway_mult: float,
	flutter_freq: float,
	apply_root_ao: bool
) -> Mesh:
	var mesh := _extract_gltf_mesh(path)
	if mesh == null:
		return null
	var aabb := mesh.get_aabb()
	var h_start := maxf(aabb.position.y, 0.0)
	var h_span := maxf(aabb.end.y - h_start, 0.2)
	for surf_idx in mesh.get_surface_count():
		var src_mat := mesh.surface_get_material(surf_idx)
		var mat_name := src_mat.resource_name.to_lower() if src_mat != null else ""
		var cutout := 0.25
		var tex: Texture2D = null
		var tint := Color.WHITE
		if src_mat is BaseMaterial3D:
			var base := src_mat as BaseMaterial3D
			cutout = maxf(base.alpha_scissor_threshold, 0.25)
			tex = base.albedo_texture
			tint = base.albedo_color
		var ao_strength := 1.0 if (apply_root_ao and not ("flower" in mat_name)) else 0.0
		var sm := ShaderMaterial.new()
		sm.shader = _get_textured_cutout_wind_shader() if use_cutout else _get_textured_opaque_wind_shader()
		if tex != null:
			sm.set_shader_parameter("albedo_tex", tex)
		sm.set_shader_parameter("albedo_tint", tint)
		sm.set_shader_parameter("roughness_val", 0.92)
		sm.set_shader_parameter("root_ao_strength", ao_strength)
		sm.set_shader_parameter("sway_strength", wind_sway_strength * sway_mult)
		sm.set_shader_parameter("sway_speed", wind_sway_speed)
		sm.set_shader_parameter("height_start", h_start)
		sm.set_shader_parameter("height_span", h_span)
		sm.set_shader_parameter("flutter_freq", flutter_freq)
		if use_cutout:
			sm.set_shader_parameter("recolor_target", Color.WHITE)
			sm.set_shader_parameter("recolor_amount", 0.0)
			sm.set_shader_parameter("alpha_cutoff", cutout)
		mesh.surface_set_material(surf_idx, sm)
	return mesh


func _prepare_rock_mesh(path: String) -> Mesh:
	var mesh := _extract_gltf_mesh(path)
	if mesh == null:
		return null
	for surf_idx in mesh.get_surface_count():
		var src_mat := mesh.surface_get_material(surf_idx)
		mesh.surface_set_material(surf_idx, _prepare_opaque_standard_mat(src_mat, 0.92))
	return mesh


func _get_textured_cutout_wind_shader() -> Shader:
	if _textured_cutout_wind_shader == null:
		var shader := Shader.new()
		shader.code = """
shader_type spatial;
render_mode cull_disabled, depth_draw_opaque, specular_disabled;

uniform sampler2D albedo_tex : source_color, filter_linear_mipmap, repeat_enable;
uniform vec4 albedo_tint : source_color = vec4(1.0);
uniform vec4 recolor_target : source_color = vec4(1.0);
uniform float recolor_amount = 0.0;
uniform float alpha_cutoff = 0.25;
uniform float roughness_val = 0.92;
uniform float root_ao_strength = 0.0;
uniform float sway_strength = 0.08;
uniform float sway_speed = 1.35;
uniform float height_start = 0.2;
uniform float height_span = 1.5;
uniform float flutter_freq = 0.35;

void vertex() {
	vec3 world_origin = MODEL_MATRIX[3].xyz;
	float h = clamp((VERTEX.y - height_start) / max(height_span, 0.01), 0.0, 1.0);
	float weight = h * h;
	float phase = world_origin.x * 0.13 + world_origin.z * 0.09 + VERTEX.x * flutter_freq + VERTEX.z * flutter_freq * 0.7;
	float gust = sin(TIME * sway_speed + phase) * 0.68 + sin(TIME * sway_speed * 1.9 + phase * 1.4) * 0.32;
	vec3 world_wind = vec3(
		gust * sway_strength * weight,
		0.0,
		sin(TIME * sway_speed * 0.8 + phase) * sway_strength * 0.28 * weight
	);
	VERTEX += inverse(mat3(MODEL_MATRIX)) * world_wind;
}

void fragment() {
	vec4 tex = texture(albedo_tex, UV);
	vec3 base_col = tex.rgb * albedo_tint.rgb;
	if (recolor_amount > 0.001) {
		float luma = dot(tex.rgb, vec3(0.299, 0.587, 0.114));
		float shade = clamp(sqrt(max(luma, 0.001)) / 0.39, 0.72, 1.22);
		base_col = mix(base_col, recolor_target.rgb * shade, recolor_amount);
	}
	float ao = mix(1.0, mix(0.74, 1.0, clamp(COLOR.r, 0.0, 1.0)), root_ao_strength);
	ALBEDO = base_col * ao;
	ALPHA = tex.a * albedo_tint.a;
	ALPHA_SCISSOR_THRESHOLD = alpha_cutoff;
	ROUGHNESS = roughness_val;
	METALLIC = 0.0;
}
"""
		_textured_cutout_wind_shader = shader
	return _textured_cutout_wind_shader


func _get_textured_opaque_wind_shader() -> Shader:
	if _textured_opaque_wind_shader == null:
		var shader := Shader.new()
		shader.code = """
shader_type spatial;
render_mode cull_disabled, specular_disabled;

uniform sampler2D albedo_tex : source_color, filter_linear_mipmap, repeat_enable;
uniform vec4 albedo_tint : source_color = vec4(1.0);
uniform float roughness_val = 0.92;
uniform float root_ao_strength = 1.0;
uniform float sway_strength = 0.04;
uniform float sway_speed = 1.35;
uniform float height_start = 0.0;
uniform float height_span = 1.0;
uniform float flutter_freq = 0.55;

void vertex() {
	vec3 world_origin = MODEL_MATRIX[3].xyz;
	float h = clamp((VERTEX.y - height_start) / max(height_span, 0.01), 0.0, 1.0);
	float weight = h * h;
	float phase = world_origin.x * 0.13 + world_origin.z * 0.09 + VERTEX.x * flutter_freq + VERTEX.z * flutter_freq * 0.7;
	float gust = sin(TIME * sway_speed + phase) * 0.68 + sin(TIME * sway_speed * 1.9 + phase * 1.4) * 0.32;
	vec3 world_wind = vec3(
		gust * sway_strength * weight,
		0.0,
		sin(TIME * sway_speed * 0.8 + phase) * sway_strength * 0.28 * weight
	);
	VERTEX += inverse(mat3(MODEL_MATRIX)) * world_wind;
}

void fragment() {
	vec4 tex = texture(albedo_tex, UV);
	float ao = mix(1.0, mix(0.72, 1.0, clamp(COLOR.r, 0.0, 1.0)), root_ao_strength);
	ALBEDO = tex.rgb * albedo_tint.rgb * ao;
	ROUGHNESS = roughness_val;
	METALLIC = 0.0;
}
"""
		_textured_opaque_wind_shader = shader
	return _textured_opaque_wind_shader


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


func _pebble_mesh(pebble_mat: Material) -> ArrayMesh:
	var mesh := ArrayMesh.new()
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	st.append_from(_sphere(0.13, 5, 3), 0, Transform3D(Basis.from_scale(Vector3(1.3, 0.48, 1.0)), Vector3(0.0, 0.05, 0.0)))
	st.append_from(_sphere(0.09, 5, 3), 0, Transform3D(Basis.from_scale(Vector3(1.1, 0.50, 1.2)), Vector3(0.14, 0.04, 0.07)))
	st.append_from(_sphere(0.07, 4, 3), 0, Transform3D(Basis.from_scale(Vector3(1.0, 0.55, 0.95)), Vector3(-0.11, 0.035, 0.09)))
	st.commit(mesh)
	if mesh.get_surface_count() > 0:
		mesh.surface_set_material(0, pebble_mat)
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


func _append_box(st: SurfaceTool, pos: Vector3, box_size: Vector3, euler: Vector3) -> void:
	var box := BoxMesh.new()
	box.size = box_size
	st.append_from(box, 0, Transform3D(Basis.from_euler(euler), pos))


func _append_cylinder(st: SurfaceTool, bottom_r: float, top_r: float, height: float, sides: int, xform: Transform3D) -> void:
	st.append_from(_cylinder(bottom_r, top_r, height, sides), 0, xform)


func _append_sphere_to(st: SurfaceTool, radius: float, segments: int, rings: int, xform: Transform3D) -> void:
	st.append_from(_sphere(radius, segments, rings), 0, xform)


func _cylinder(bottom_radius: float, top_radius: float, height: float, sides: int) -> CylinderMesh:
	var mesh := CylinderMesh.new()
	mesh.bottom_radius = bottom_radius
	mesh.top_radius = top_radius
	mesh.height = height
	mesh.radial_segments = sides
	mesh.rings = 1
	return mesh


func _sphere(radius: float, segments: int, rings: int) -> SphereMesh:
	var mesh := SphereMesh.new()
	mesh.radius = radius
	mesh.height = radius * 2.0
	mesh.radial_segments = segments
	mesh.rings = rings
	return mesh


func _lift(height: float) -> Transform3D:
	return Transform3D(Basis.IDENTITY, Vector3(0.0, height, 0.0))


func _lift_at(pos: Vector3) -> Transform3D:
	return Transform3D(Basis.IDENTITY, pos)


func _mat(color: Color, roughness: float = 1.0) -> StandardMaterial3D:
	var material := StandardMaterial3D.new()
	material.albedo_color = color
	material.roughness = roughness
	material.metallic = 0.0
	if roughness >= 0.96:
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

uniform vec4 shallow_color : source_color = vec4(0.169, 0.431, 0.549, 1.0);
uniform vec4 deep_color : source_color = vec4(0.098, 0.294, 0.400, 1.0);
uniform vec4 sky_reflect_color : source_color = vec4(0.76, 0.86, 0.95, 1.0);
uniform vec2 pond_center = vec2(0.0, -22.5);
uniform vec2 pond_radii = vec2(20.0, 10.6);
varying vec3 v_world_pos;

void vertex() {
	vec3 world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	vec2 d = (world_pos.xz - pond_center) / pond_radii;
	float shore_fade = smoothstep(1.04, 0.82, length(d));
	float w1 = sin(world_pos.x * 0.65 + TIME * 1.65 + world_pos.z * 0.28);
	float w2 = cos(world_pos.z * 0.82 - TIME * 1.3 + world_pos.x * 0.22);
	VERTEX.y += (w1 * 0.6 + w2 * 0.4) * 0.014 * shore_fade;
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
	float fresnel = pow(1.0 - clamp(dot(fn, VIEW), 0.0, 1.0), 3.0);
	vec3 base_col = mix(deep_color.rgb, shallow_color.rgb, radial * radial);
	ALBEDO = mix(base_col, sky_reflect_color.rgb, fresnel * 0.48);
	ROUGHNESS = 0.12;
	SPECULAR = 0.88;
	METALLIC = 0.14;
}
"""
		_water_shader = shader
	var material := ShaderMaterial.new()
	material.shader = _water_shader
	material.set_shader_parameter("shallow_color", Color.html("#2b6e8c"))
	material.set_shader_parameter("deep_color", Color.html("#194b66"))
	material.set_shader_parameter("sky_reflect_color", Color(0.76, 0.86, 0.95))
	material.set_shader_parameter("pond_center", _POND_CENTER)
	material.set_shader_parameter("pond_radii", _POND_RADII)
	return material
