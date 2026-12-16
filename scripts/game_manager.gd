extends Node
## Autoload. Five-stage arcade campaign, 60s rounds, score, combo, magazine, and sky presentation.

enum RoundState { COUNTDOWN, PLAYING, ROUND_OVER }
enum CampaignOutcome { STAGE_CLEARED, VICTORY, GAME_OVER }

signal score_changed(new_score: int)
signal total_score_changed(new_total: int)
signal stage_changed(stage_number: int, stage_count: int)
signal combo_changed(new_combo: int, increased: bool)
signal score_popup_requested(world_position: Vector3, points: int, tag: String, accent_color: Color)
signal ammo_changed(current: int, magazine_size: int)
signal reloading_changed(is_reloading: bool)
signal trauma_requested(amount: float)
signal hit_confirmed
signal dry_fire
signal pause_changed(is_paused: bool)
signal round_state_changed(new_state: RoundState)
signal countdown_beat(text: String, is_go: bool)
signal time_changed(time_left: float)
signal target_cleared
signal round_restarted
signal settings_changed(mouse_sensitivity_scale: float, master_volume: float)

## Bitmask for 3D physics layer 2 (targets).
const TARGET_LAYER: int = 2
const MAGAZINE_SIZE: int = 3
const MAX_COMBO: int = 5
const COUNTDOWN_DURATION: float = 3.0
const GAME_SCENE_PATH := "res://scenes/main.tscn"
const MAIN_MENU_SCENE_PATH := "res://scenes/main_menu.tscn"
const SETTINGS_PATH := "user://settings.json"
const STAGE_COUNT: int = 5
const MIN_MOUSE_SENSITIVITY: float = 0.25
const MAX_MOUSE_SENSITIVITY: float = 2.50
const SKY_BLEND_TIME: float = 1.45
const _SKY_WRITE_INTERVAL: float = 0.05

const _SKY_COLOR_UNIFORMS: PackedStringArray = [
	"top_color", "bottom_color", "sun_scatter", "clouds_light_color", "astro_tint", "shooting_star_tint",
]
const _SKY_FLOAT_UNIFORMS: PackedStringArray = [
	"clouds_density", "clouds_smoothness", "clouds_scale", "clouds_shadow_intensity",
	"high_clouds_density", "astro_intensity", "astro_scale", "stars_intensity", "shooting_stars_intensity",
]

## Gameplay targets plus the GDQuest sky, sun, fog, and soft world-cloud look for each stage.
const STAGES: Array[Dictionary] = [
	{
		"title": "CRISP MORNING",
		"target_score": 2000,
		"speed": 0.75,
		"drone_chance": 0.20,
		"dive_chance": 0.15,
		"top_color": Color(0.36, 0.62, 0.95),
		"bottom_color": Color(0.78, 0.90, 0.93),
		"sun_scatter": Color(0.95, 0.78, 0.48),
		"clouds_light_color": Color(1.0, 0.96, 0.90),
		"clouds_density": 0.30,
		"clouds_smoothness": 0.04,
		"clouds_scale": 1.05,
		"clouds_shadow_intensity": 2.4,
		"high_clouds_density": 0.12,
		"astro_tint": Color(1.0, 0.86, 0.58),
		"astro_intensity": 2.6,
		"astro_scale": 8.0,
		"stars_intensity": 0.0,
		"shooting_stars_intensity": 0.0,
		"shooting_star_tint": Color(0.75, 0.85, 1.0),
		"sun_azimuth": -55.0,
		"sun_elevation": 32.0,
		"sun_color": Color(1.0, 0.86, 0.62),
		"sun_energy": 1.35,
		"fill_color": Color(0.62, 0.78, 0.95),
		"fill_energy": 0.32,
		"fog_color": Color(0.82, 0.88, 0.90),
		"fog_density": 0.0034,
		"fog_sun_scatter": 0.35,
		"fog_aerial": 0.62,
		"fog_sky_affect": 0.48,
		"ambient_energy": 1.0,
		"cloud_count": 6,
		"cloud_opacity": 0.58,
		"cloud_tint": Color(0.96, 0.97, 0.99),
		"cloud_height": Vector2(44.0, 66.0),
	},
	{
		"title": "HIGH NOON",
		"target_score": 2800,
		"speed": 1.18,
		"drone_chance": 0.30,
		"dive_chance": 0.25,
		"top_color": Color(0.16, 0.40, 0.92),
		"bottom_color": Color(0.48, 0.74, 0.98),
		"sun_scatter": Color(0.72, 0.80, 0.95),
		"clouds_light_color": Color(1.0, 1.0, 1.0),
		"clouds_density": 0.46,
		"clouds_smoothness": 0.025,
		"clouds_scale": 0.95,
		"clouds_shadow_intensity": 3.2,
		"high_clouds_density": 0.24,
		"astro_tint": Color(1.0, 0.98, 0.90),
		"astro_intensity": 3.0,
		"astro_scale": 7.2,
		"stars_intensity": 0.0,
		"shooting_stars_intensity": 0.0,
		"shooting_star_tint": Color(1.0, 1.0, 1.0),
		"sun_azimuth": -8.0,
		"sun_elevation": 68.0,
		"sun_color": Color(1.0, 0.98, 0.94),
		"sun_energy": 1.55,
		"fill_color": Color(0.55, 0.72, 0.95),
		"fill_energy": 0.26,
		"fog_color": Color(0.74, 0.84, 0.96),
		"fog_density": 0.0011,
		"fog_sun_scatter": 0.12,
		"fog_aerial": 0.22,
		"fog_sky_affect": 0.28,
		"ambient_energy": 1.05,
		"cloud_count": 5,
		"cloud_opacity": 0.48,
		"cloud_tint": Color(0.98, 0.99, 1.0),
		"cloud_height": Vector2(48.0, 70.0),
	},
	{
		"title": "GOLDEN AFTERNOON",
		"target_score": 3800,
		"speed": 1.35,
		"drone_chance": 0.38,
		"dive_chance": 0.35,
		"top_color": Color(0.40, 0.52, 0.84),
		"bottom_color": Color(0.98, 0.70, 0.40),
		"sun_scatter": Color(0.95, 0.52, 0.20),
		"clouds_light_color": Color(1.0, 0.84, 0.64),
		"clouds_density": 0.34,
		"clouds_smoothness": 0.035,
		"clouds_scale": 1.0,
		"clouds_shadow_intensity": 3.6,
		"high_clouds_density": 0.16,
		"astro_tint": Color(1.0, 0.70, 0.32),
		"astro_intensity": 2.8,
		"astro_scale": 7.6,
		"stars_intensity": 0.0,
		"shooting_stars_intensity": 0.0,
		"shooting_star_tint": Color(1.0, 0.78, 0.48),
		"sun_azimuth": 48.0,
		"sun_elevation": 18.0,
		"sun_color": Color(1.0, 0.70, 0.38),
		"sun_energy": 1.28,
		"fill_color": Color(0.78, 0.58, 0.42),
		"fill_energy": 0.26,
		"fog_color": Color(0.92, 0.72, 0.48),
		"fog_density": 0.0024,
		"fog_sun_scatter": 0.48,
		"fog_aerial": 0.50,
		"fog_sky_affect": 0.46,
		"ambient_energy": 0.95,
		"cloud_count": 5,
		"cloud_opacity": 0.55,
		"cloud_tint": Color(1.0, 0.90, 0.74),
		"cloud_height": Vector2(42.0, 62.0),
	},
	{
		"title": "SUNSET DUSK",
		"target_score": 5000,
		"speed": 1.52,
		"drone_chance": 0.45,
		"dive_chance": 0.45,
		"top_color": Color(0.20, 0.07, 0.30),
		"bottom_color": Color(0.86, 0.26, 0.14),
		"sun_scatter": Color(0.95, 0.24, 0.10),
		"clouds_light_color": Color(0.96, 0.46, 0.30),
		"clouds_density": 0.28,
		"clouds_smoothness": 0.04,
		"clouds_scale": 1.08,
		"clouds_shadow_intensity": 5.5,
		"high_clouds_density": 0.08,
		"astro_tint": Color(1.0, 0.34, 0.12),
		"astro_intensity": 3.0,
		"astro_scale": 6.4,
		"stars_intensity": 0.45,
		"shooting_stars_intensity": 0.0,
		"shooting_star_tint": Color(1.0, 0.55, 0.32),
		"sun_azimuth": 78.0,
		"sun_elevation": 7.0,
		"sun_color": Color(1.0, 0.36, 0.14),
		"sun_energy": 0.72,
		"fill_color": Color(0.38, 0.22, 0.50),
		"fill_energy": 0.18,
		"fog_color": Color(0.55, 0.22, 0.28),
		"fog_density": 0.0022,
		"fog_sun_scatter": 0.58,
		"fog_aerial": 0.42,
		"fog_sky_affect": 0.52,
		"ambient_energy": 0.58,
		"cloud_count": 4,
		"cloud_opacity": 0.38,
		"cloud_tint": Color(0.86, 0.48, 0.38),
		"cloud_height": Vector2(40.0, 60.0),
	},
	{
		"title": "TWILIGHT FINALE",
		"target_score": 6500,
		"speed": 1.70,
		"drone_chance": 0.50,
		"dive_chance": 0.55,
		"top_color": Color(0.03, 0.05, 0.14),
		"bottom_color": Color(0.12, 0.18, 0.36),
		"sun_scatter": Color(0.22, 0.30, 0.58),
		"clouds_light_color": Color(0.36, 0.44, 0.66),
		"clouds_density": 0.16,
		"clouds_smoothness": 0.05,
		"clouds_scale": 1.12,
		"clouds_shadow_intensity": 6.5,
		"high_clouds_density": 0.04,
		"astro_tint": Color(0.76, 0.84, 1.0),
		"astro_intensity": 1.35,
		"astro_scale": 8.4,
		"stars_intensity": 4.2,
		"shooting_stars_intensity": 2.4,
		"shooting_star_tint": Color(0.75, 0.86, 1.0),
		"sun_azimuth": 112.0,
		"sun_elevation": 6.0,
		"sun_color": Color(0.55, 0.68, 0.98),
		"sun_energy": 0.38,
		"fill_color": Color(0.24, 0.32, 0.58),
		"fill_energy": 0.16,
		"fog_color": Color(0.16, 0.20, 0.34),
		"fog_density": 0.0042,
		"fog_sun_scatter": 0.18,
		"fog_aerial": 0.72,
		"fog_sky_affect": 0.68,
		"ambient_energy": 0.40,
		"cloud_count": 3,
		"cloud_opacity": 0.26,
		"cloud_tint": Color(0.55, 0.62, 0.78),
		"cloud_height": Vector2(46.0, 68.0),
	},
]

@export var round_duration: float = 60.0
@export var target_score: int = 2000

var state: RoundState = RoundState.COUNTDOWN
var time_left: float = 60.0
var countdown_left: float = COUNTDOWN_DURATION
var current_stage: int = 1
var stage_score: int = 0
var total_score: int = 0
var combo: int = 1
var max_combo: int = 1
var shots_fired: int = 0
var shots_hit: int = 0
var targets_destroyed: int = 0
var ammo: int = MAGAZINE_SIZE
var reloading: bool = false
var paused: bool = false
var in_menu: bool = false
var mouse_sensitivity_scale: float = 1.0
var master_volume: float = 1.0

var _last_countdown_beat: int = 3
var _target_cleared: bool = false
var _vfx_prewarmed: bool = false
var _present_token: int = 0
var _sky_present_pending: bool = false
var _had_pointer_lock: bool = false
var _web_paused_at_msec: int = 0
var _sky_blend_t: float = 1.0
var _sky_blend_duration: float = 0.0
var _sky_write_accum: float = 0.0
var _sky_mat: ShaderMaterial
var _env: Environment
var _sun: DirectionalLight3D
var _fill: DirectionalLight3D
var _cloud_root: Node
var _sun_from: Basis = Basis.IDENTITY
var _sun_to: Basis = Basis.IDENTITY
var _fill_from: Basis = Basis.IDENTITY
var _fill_to: Basis = Basis.IDENTITY
var _visual_from: Dictionary = {}
var _visual_to: Dictionary = {}
var _applied_stage: Dictionary = {}


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_load_settings()
	state = RoundState.COUNTDOWN
	time_left = round_duration
	countdown_left = COUNTDOWN_DURATION
	_last_countdown_beat = 3
	_target_cleared = false
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	_schedule_vfx_prewarm()


func _input(event: InputEvent) -> void:
	if not OS.has_feature("web") or in_menu or paused:
		return
	if state != RoundState.PLAYING and state != RoundState.COUNTDOWN:
		return
	if Input.mouse_mode != Input.MOUSE_MODE_CAPTURED and event is InputEventMouseButton:
		var mouse_event := event as InputEventMouseButton
		if mouse_event.pressed and mouse_event.button_index == MOUSE_BUTTON_LEFT:
			Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
			get_viewport().set_input_as_handled()


func _process(delta: float) -> void:
	_advance_sky_blend(delta)
	_ensure_stage_sky()
	if in_menu or paused:
		return
	if OS.has_feature("web") and (state == RoundState.PLAYING or state == RoundState.COUNTDOWN):
		if Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
			_had_pointer_lock = true
		elif _had_pointer_lock and state == RoundState.PLAYING:
			_had_pointer_lock = false
			_web_paused_at_msec = Time.get_ticks_msec()
			set_paused(true)
			return
	if state == RoundState.COUNTDOWN:
		countdown_left = maxf(countdown_left - delta, 0.0)
		var beat := ceili(countdown_left)
		if beat >= 1 and beat < _last_countdown_beat:
			_last_countdown_beat = beat
			countdown_beat.emit(str(beat), false)
		if countdown_left <= 0.0:
			_last_countdown_beat = 0
			state = RoundState.PLAYING
			round_state_changed.emit(state)
			countdown_beat.emit("SHOOT!", true)
	elif state == RoundState.PLAYING:
		time_left = maxf(time_left - delta, 0.0)
		time_changed.emit(time_left)
		if time_left <= 0.0:
			_finish_round()


func _unhandled_input(event: InputEvent) -> void:
	if in_menu or not event.is_action_pressed("ui_cancel"):
		return
	if state != RoundState.PLAYING:
		return
	if OS.has_feature("web") and paused and (Time.get_ticks_msec() - _web_paused_at_msec) < 250:
		get_viewport().set_input_as_handled()
		return
	set_paused(not paused)
	get_viewport().set_input_as_handled()


func set_paused(value: bool) -> void:
	if in_menu or state != RoundState.PLAYING or paused == value:
		return
	paused = value
	_had_pointer_lock = false
	get_tree().paused = paused
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE if paused else Input.MOUSE_MODE_CAPTURED
	pause_changed.emit(paused)


func enter_main_menu() -> void:
	in_menu = true
	paused = false
	_had_pointer_lock = false
	get_tree().paused = false
	reloading = false
	_present_token += 1
	_sky_present_pending = false
	_sky_blend_t = 1.0
	_sky_mat = null
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE


func start_new_game(packed_scene: PackedScene = null) -> void:
	current_stage = 1
	_apply_stage_rules()
	_reset_stage_clock(false)
	if packed_scene != null:
		get_tree().change_scene_to_packed(packed_scene)
	else:
		get_tree().change_scene_to_file(GAME_SCENE_PATH)
	_schedule_vfx_prewarm()
	_queue_stage_presentation(0.0)


func return_to_main_menu() -> void:
	enter_main_menu()
	get_tree().change_scene_to_file(MAIN_MENU_SCENE_PATH)


func set_mouse_sensitivity_scale(value: float, save_now: bool = true) -> void:
	var clamped: float = snappedf(clampf(value, MIN_MOUSE_SENSITIVITY, MAX_MOUSE_SENSITIVITY), 0.05)
	mouse_sensitivity_scale = clamped
	settings_changed.emit(mouse_sensitivity_scale, master_volume)
	if save_now:
		save_settings()


func set_master_volume(value: float, save_now: bool = true) -> void:
	var clamped: float = snappedf(clampf(value, 0.0, 1.0), 0.05)
	master_volume = clamped
	_apply_master_volume()
	settings_changed.emit(mouse_sensitivity_scale, master_volume)
	if save_now:
		save_settings()


func reset_default_settings() -> void:
	mouse_sensitivity_scale = 1.0
	master_volume = 1.0
	_apply_master_volume()
	save_settings()
	settings_changed.emit(mouse_sensitivity_scale, master_volume)


func save_settings() -> void:
	var payload: Dictionary = {
		"mouse_sensitivity_scale": mouse_sensitivity_scale,
		"master_volume": master_volume,
	}
	var file := FileAccess.open(SETTINGS_PATH, FileAccess.WRITE)
	if file != null:
		file.store_string(JSON.stringify(payload, "\t"))
		file.close()


func _apply_master_volume() -> void:
	var bus_idx: int = AudioServer.get_bus_index("Master")
	if bus_idx < 0:
		return
	if master_volume <= 0.001:
		AudioServer.set_bus_mute(bus_idx, true)
		AudioServer.set_bus_volume_db(bus_idx, -80.0)
	else:
		AudioServer.set_bus_mute(bus_idx, false)
		AudioServer.set_bus_volume_db(bus_idx, linear_to_db(master_volume))


func _load_settings() -> void:
	mouse_sensitivity_scale = 1.0
	master_volume = 1.0
	if FileAccess.file_exists(SETTINGS_PATH):
		var file := FileAccess.open(SETTINGS_PATH, FileAccess.READ)
		if file != null:
			var text := file.get_as_text()
			file.close()
			var parsed: Variant = JSON.parse_string(text)
			if typeof(parsed) == TYPE_DICTIONARY:
				var data := parsed as Dictionary
				var raw_sens: float = float(data.get("mouse_sensitivity_scale", 1.0))
				var raw_vol: float = float(data.get("master_volume", 1.0))
				mouse_sensitivity_scale = snappedf(clampf(raw_sens, MIN_MOUSE_SENSITIVITY, MAX_MOUSE_SENSITIVITY), 0.05)
				master_volume = snappedf(clampf(raw_vol, 0.0, 1.0), 0.05)
	_apply_master_volume()


func add_score(amount: int) -> void:
	if amount == 0:
		return
	stage_score += amount
	total_score += amount
	score_changed.emit(stage_score)
	total_score_changed.emit(total_score)
	if not _target_cleared and stage_score >= target_score:
		_target_cleared = true
		target_cleared.emit()


func register_kill(base_points: int, world_position: Vector3, tag: String = "", accent_color: Color = Color(1.0, 0.96, 0.80)) -> int:
	if state != RoundState.PLAYING:
		return 0
	targets_destroyed += 1
	var awarded := base_points * combo
	add_score(awarded)
	score_popup_requested.emit(world_position, awarded, tag, accent_color)
	combo = mini(combo + 1, MAX_COMBO)
	max_combo = maxi(max_combo, combo)
	combo_changed.emit(combo, true)
	return awarded


func reset_combo() -> void:
	if combo == 1:
		return
	combo = 1
	combo_changed.emit(combo, false)


func try_fire() -> bool:
	if state != RoundState.PLAYING or paused or reloading:
		return false
	if ammo <= 0:
		dry_fire.emit()
		return false
	ammo -= 1
	shots_fired += 1
	ammo_changed.emit(ammo, MAGAZINE_SIZE)
	return true


func start_reload() -> bool:
	if state != RoundState.PLAYING or paused or reloading or ammo >= MAGAZINE_SIZE:
		return false
	reloading = true
	reloading_changed.emit(true)
	return true


func finish_reload() -> void:
	ammo = MAGAZINE_SIZE
	reloading = false
	ammo_changed.emit(ammo, MAGAZINE_SIZE)
	reloading_changed.emit(false)


func request_shake(amount: float) -> void:
	trauma_requested.emit(amount)


func notify_hit() -> void:
	if state == RoundState.PLAYING:
		shots_hit += 1
	hit_confirmed.emit()


func accuracy_percent() -> float:
	if shots_fired <= 0:
		return 0.0
	return (float(shots_hit) / float(shots_fired)) * 100.0


func is_target_cleared() -> bool:
	return stage_score >= target_score


func campaign_outcome() -> CampaignOutcome:
	if stage_score >= target_score and current_stage >= STAGE_COUNT:
		return CampaignOutcome.VICTORY
	if stage_score >= target_score:
		return CampaignOutcome.STAGE_CLEARED
	return CampaignOutcome.GAME_OVER


func stage_speed_scale() -> float:
	return float(_current_stage_def()["speed"])


func stage_drone_chance() -> float:
	return float(_current_stage_def()["drone_chance"])


func stage_dive_chance() -> float:
	return float(_current_stage_def()["dive_chance"])


func stage_counter_text() -> String:
	return "STAGE %d/%d" % [current_stage, STAGE_COUNT]


func stage_heading() -> String:
	return "STAGE %d — %s" % [current_stage, str(_current_stage_def()["title"])]


func _finish_round() -> void:
	state = RoundState.ROUND_OVER
	time_left = 0.0
	paused = false
	_had_pointer_lock = false
	get_tree().paused = false
	if reloading:
		reloading = false
		reloading_changed.emit(false)
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	time_changed.emit(0.0)
	round_state_changed.emit(state)


func restart_round() -> void:
	current_stage = 1
	_apply_stage_rules()
	_reset_stage_clock(false)
	_emit_stage_refresh()
	_queue_stage_presentation(SKY_BLEND_TIME)


func advance_stage() -> void:
	if state != RoundState.ROUND_OVER or current_stage >= STAGE_COUNT or stage_score < target_score:
		return
	current_stage += 1
	_apply_stage_rules()
	_reset_stage_clock(true)
	_emit_stage_refresh()
	_queue_stage_presentation(SKY_BLEND_TIME)


func _apply_stage_rules() -> void:
	var stage := _current_stage_def()
	target_score = int(stage["target_score"])
	round_duration = 60.0


func _current_stage_def() -> Dictionary:
	var stage_index := clampi(current_stage, 1, STAGE_COUNT) - 1
	return STAGES[stage_index]


func _reset_stage_clock(keep_run: bool) -> void:
	in_menu = false
	paused = false
	get_tree().paused = false
	stage_score = 0
	if not keep_run:
		total_score = 0
		max_combo = 1
		shots_fired = 0
		shots_hit = 0
		targets_destroyed = 0
	combo = 1
	_target_cleared = false
	ammo = MAGAZINE_SIZE
	reloading = false
	time_left = round_duration
	countdown_left = COUNTDOWN_DURATION
	_last_countdown_beat = 3
	state = RoundState.COUNTDOWN
	_had_pointer_lock = false
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED


func _emit_stage_refresh() -> void:
	round_restarted.emit()
	pause_changed.emit(false)
	score_changed.emit(stage_score)
	total_score_changed.emit(total_score)
	stage_changed.emit(current_stage, STAGE_COUNT)
	combo_changed.emit(combo, false)
	ammo_changed.emit(ammo, MAGAZINE_SIZE)
	reloading_changed.emit(false)
	time_changed.emit(time_left)
	round_state_changed.emit(state)
	countdown_beat.emit("3", false)


func _queue_stage_presentation(duration: float) -> void:
	_present_token += 1
	var token := _present_token
	_sky_present_pending = true
	_present_stage_when_ready(duration, token)


func _present_stage_when_ready(duration: float, token: int) -> void:
	for _frame in 20:
		if token != _present_token:
			return
		var scene := get_tree().current_scene
		if scene != null and scene.scene_file_path == GAME_SCENE_PATH and scene.get_node_or_null("WorldEnvironment") != null:
			_bind_sky_nodes(scene)
			_sky_present_pending = false
			_start_sky_blend(duration)
			return
		await get_tree().process_frame
	if token == _present_token:
		_sky_present_pending = false


func _ensure_stage_sky() -> void:
	if in_menu or _sky_present_pending:
		return
	if _sky_mat != null and is_instance_valid(_sky_mat):
		return
	var scene := get_tree().current_scene
	if scene == null or scene.scene_file_path != GAME_SCENE_PATH:
		return
	if scene.get_node_or_null("WorldEnvironment") == null:
		return
	_bind_sky_nodes(scene)
	_start_sky_blend(0.0)


func _bind_sky_nodes(scene: Node) -> void:
	var world := scene.get_node_or_null("WorldEnvironment") as WorldEnvironment
	if world == null or world.environment == null or world.environment.sky == null:
		return
	_env = world.environment
	_env.sky.process_mode = Sky.PROCESS_MODE_REALTIME
	_env.sky.radiance_size = Sky.RADIANCE_SIZE_256
	var source := _env.sky.sky_material as ShaderMaterial
	if source == null:
		return
	_sky_mat = source
	_sun = scene.get_node_or_null("Sun") as DirectionalLight3D
	_fill = scene.get_node_or_null("SkyFill") as DirectionalLight3D
	_cloud_root = scene.get_node_or_null("CloudGenerator")
	if OS.has_feature("web"):
		_sky_mat.set_shader_parameter("clouds_samples", 10)
		_sky_mat.set_shader_parameter("shadow_sample", 1)
		if _sun != null:
			_sun.directional_shadow_max_distance = 110.0


func _start_sky_blend(duration: float) -> void:
	if _sky_mat == null or not is_instance_valid(_sky_mat):
		return
	var stage := _current_stage_def()
	_visual_to = stage.duplicate()
	_sun_to = _sun_basis(float(stage["sun_azimuth"]), float(stage["sun_elevation"]))
	_fill_to = _fill_basis(float(stage["sun_azimuth"]), float(stage["sun_elevation"]))
	var can_blend := duration > 0.0 and not _applied_stage.is_empty()
	if can_blend:
		_visual_from = _applied_stage.duplicate()
		_sun_from = _sun.global_transform.basis if _sun != null else _sun_to
		_fill_from = _fill.global_transform.basis if _fill != null else _fill_to
		_sky_blend_duration = duration
		_sky_blend_t = 0.0
	else:
		_visual_from = _visual_to.duplicate()
		_sun_from = _sun_to
		_fill_from = _fill_to
		_sky_blend_duration = 0.0
		_sky_blend_t = 1.0
	_applied_stage = stage.duplicate()
	_sky_write_accum = 0.0
	_apply_cloud_look(stage)
	_write_sky(_sky_blend_t, true)


func _advance_sky_blend(delta: float) -> void:
	if _sky_blend_t >= 1.0 or _sky_mat == null or not is_instance_valid(_sky_mat):
		return
	if _sky_blend_duration <= 0.0:
		_sky_blend_t = 1.0
	else:
		_sky_blend_t = minf(_sky_blend_t + delta / _sky_blend_duration, 1.0)
	_sky_write_accum += delta
	var finished := _sky_blend_t >= 1.0
	if finished or _sky_write_accum >= _SKY_WRITE_INTERVAL:
		_sky_write_accum = 0.0
		_write_sky(_sky_blend_t, finished)


func _write_sky(blend: float, force_all: bool = false) -> void:
	if _sky_mat == null or not is_instance_valid(_sky_mat):
		return
	var eased := blend * blend * (3.0 - 2.0 * blend)
	for uniform_name in _SKY_COLOR_UNIFORMS:
		var from_color: Color = _visual_from[uniform_name]
		var to_color: Color = _visual_to[uniform_name]
		if not force_all and from_color.is_equal_approx(to_color):
			continue
		_sky_mat.set_shader_parameter(uniform_name, from_color.lerp(to_color, eased))
	for uniform_name in _SKY_FLOAT_UNIFORMS:
		var from_value := float(_visual_from[uniform_name])
		var to_value := float(_visual_to[uniform_name])
		if not force_all and is_equal_approx(from_value, to_value):
			continue
		_sky_mat.set_shader_parameter(uniform_name, lerpf(from_value, to_value, eased))
	if _sun != null and is_instance_valid(_sun):
		var sun_xform := _sun.global_transform
		sun_xform.basis = _sun_from.slerp(_sun_to, eased).orthonormalized()
		_sun.global_transform = sun_xform
		_sun.light_color = (_visual_from["sun_color"] as Color).lerp(_visual_to["sun_color"], eased)
		_sun.light_energy = lerpf(float(_visual_from["sun_energy"]), float(_visual_to["sun_energy"]), eased)
	if _fill != null and is_instance_valid(_fill):
		var fill_xform := _fill.global_transform
		fill_xform.basis = _fill_from.slerp(_fill_to, eased).orthonormalized()
		_fill.global_transform = fill_xform
		_fill.light_color = (_visual_from["fill_color"] as Color).lerp(_visual_to["fill_color"], eased)
		_fill.light_energy = lerpf(float(_visual_from["fill_energy"]), float(_visual_to["fill_energy"]), eased)
	if _env != null:
		if not _env.fog_enabled:
			_env.fog_enabled = true
		_env.fog_light_color = (_visual_from["fog_color"] as Color).lerp(_visual_to["fog_color"], eased)
		_env.fog_density = lerpf(float(_visual_from["fog_density"]), float(_visual_to["fog_density"]), eased)
		_env.fog_sun_scatter = lerpf(float(_visual_from["fog_sun_scatter"]), float(_visual_to["fog_sun_scatter"]), eased)
		_env.fog_aerial_perspective = lerpf(float(_visual_from["fog_aerial"]), float(_visual_to["fog_aerial"]), eased)
		_env.fog_sky_affect = lerpf(float(_visual_from["fog_sky_affect"]), float(_visual_to["fog_sky_affect"]), eased)
		_env.ambient_light_energy = lerpf(float(_visual_from["ambient_energy"]), float(_visual_to["ambient_energy"]), eased)


func _apply_cloud_look(stage: Dictionary) -> void:
	if _cloud_root == null or not is_instance_valid(_cloud_root) or not _cloud_root.has_method("apply_stage_look"):
		return
	_cloud_root.call(
		"apply_stage_look",
		int(stage["cloud_count"]),
		stage["cloud_tint"],
		float(stage["cloud_opacity"]),
		stage["cloud_height"]
	)


func _sun_basis(azimuth_deg: float, elevation_deg: float) -> Basis:
	var azimuth := deg_to_rad(azimuth_deg)
	var elevation := deg_to_rad(elevation_deg)
	var from_sun := Vector3(sin(azimuth) * cos(elevation), sin(elevation), cos(azimuth) * cos(elevation))
	var shine := -from_sun
	if shine.length_squared() < 0.0001:
		shine = Vector3.DOWN
	return Basis.looking_at(shine.normalized(), Vector3.UP)


func _fill_basis(azimuth_deg: float, elevation_deg: float) -> Basis:
	var azimuth := deg_to_rad(azimuth_deg)
	var elevation := deg_to_rad(elevation_deg)
	var from_sun := Vector3(sin(azimuth) * cos(elevation), sin(elevation), cos(azimuth) * cos(elevation))
	var fill_shine := Vector3(from_sun.x, -0.45, from_sun.z)
	if fill_shine.length_squared() < 0.0001:
		fill_shine = Vector3.DOWN
	return Basis.looking_at(fill_shine.normalized(), Vector3.UP)


func _schedule_vfx_prewarm() -> void:
	if _vfx_prewarmed:
		return
	_run_vfx_prewarm()


func _run_vfx_prewarm() -> void:
	if _vfx_prewarmed:
		return
	var target_scene: Node = null
	var cam: Camera3D = null
	for _frame in 8:
		await get_tree().process_frame
		if in_menu or _vfx_prewarmed:
			return
		target_scene = get_tree().current_scene
		cam = get_viewport().get_camera_3d()
		if target_scene != null and cam != null and target_scene.scene_file_path == GAME_SCENE_PATH:
			break
	if in_menu or _vfx_prewarmed or target_scene == null or cam == null:
		return
	if target_scene.scene_file_path != GAME_SCENE_PATH:
		return

	_vfx_prewarmed = true
	var prewarm := Node3D.new()
	prewarm.name = "VfxPrewarm"
	target_scene.add_child(prewarm)
	prewarm.global_position = cam.global_position - cam.global_transform.basis.z * 3.5
	prewarm.scale = Vector3.ONE * 0.001

	var spawner := target_scene.get_node_or_null("Spawner")
	if spawner != null and spawner.has_method("prewarm_vfx"):
		spawner.call("prewarm_vfx", prewarm)
	var gun := target_scene.find_child("Gun", true, false)
	if gun != null and gun.has_method("prewarm_vfx"):
		gun.call("prewarm_vfx", prewarm)

	get_tree().create_timer(0.18, false).timeout.connect(func() -> void:
		if is_instance_valid(prewarm):
			prewarm.queue_free()
	)
