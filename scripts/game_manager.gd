extends Node
## Autoload. Round state machine, 60s timer, score, combo, magazine, stats, and camera-shake requests.

enum RoundState { COUNTDOWN, PLAYING, ROUND_OVER }

signal score_changed(new_score: int)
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

## Bitmask for 3D physics layer 2 (targets).
const TARGET_LAYER: int = 2
const MAGAZINE_SIZE: int = 3
const MAX_COMBO: int = 5
const COUNTDOWN_DURATION: float = 3.0
const GAME_SCENE_PATH := "res://scenes/main.tscn"
const MAIN_MENU_SCENE_PATH := "res://scenes/main_menu.tscn"

@export var round_duration: float = 60.0
@export var target_score: int = 1500

var state: RoundState = RoundState.COUNTDOWN
var time_left: float = 60.0
var countdown_left: float = COUNTDOWN_DURATION
var score: int = 0
var combo: int = 1
var max_combo: int = 1
var shots_fired: int = 0
var shots_hit: int = 0
var targets_destroyed: int = 0
var ammo: int = MAGAZINE_SIZE
var reloading: bool = false
var paused: bool = false
var in_menu: bool = false

var _last_countdown_beat: int = 3
var _target_cleared: bool = false
var _vfx_prewarmed: bool = false


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	state = RoundState.COUNTDOWN
	time_left = round_duration
	countdown_left = COUNTDOWN_DURATION
	_last_countdown_beat = 3
	_target_cleared = false
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	_schedule_vfx_prewarm()


func _process(delta: float) -> void:
	if in_menu or paused:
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
	set_paused(not paused)
	get_viewport().set_input_as_handled()


func set_paused(value: bool) -> void:
	if in_menu or state != RoundState.PLAYING or paused == value:
		return
	paused = value
	get_tree().paused = paused
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE if paused else Input.MOUSE_MODE_CAPTURED
	pause_changed.emit(paused)


func enter_main_menu() -> void:
	in_menu = true
	paused = false
	get_tree().paused = false
	reloading = false
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE


func start_new_game() -> void:
	_reset_round_state()
	get_tree().change_scene_to_file(GAME_SCENE_PATH)
	_schedule_vfx_prewarm()


func return_to_main_menu() -> void:
	enter_main_menu()
	get_tree().change_scene_to_file(MAIN_MENU_SCENE_PATH)


func add_score(amount: int) -> void:
	if amount == 0:
		return
	score += amount
	score_changed.emit(score)
	if not _target_cleared and score >= target_score:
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
	return score >= target_score


func _finish_round() -> void:
	state = RoundState.ROUND_OVER
	time_left = 0.0
	paused = false
	get_tree().paused = false
	if reloading:
		reloading = false
		reloading_changed.emit(false)
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	time_changed.emit(0.0)
	round_state_changed.emit(state)


func restart_round() -> void:
	_reset_round_state()
	round_restarted.emit()
	pause_changed.emit(false)
	score_changed.emit(0)
	combo_changed.emit(1, false)
	ammo_changed.emit(ammo, MAGAZINE_SIZE)
	reloading_changed.emit(false)
	time_changed.emit(time_left)
	round_state_changed.emit(state)
	countdown_beat.emit("3", false)


func _reset_round_state() -> void:
	in_menu = false
	paused = false
	get_tree().paused = false
	score = 0
	combo = 1
	max_combo = 1
	shots_fired = 0
	shots_hit = 0
	targets_destroyed = 0
	_target_cleared = false
	ammo = MAGAZINE_SIZE
	reloading = false
	time_left = round_duration
	countdown_left = COUNTDOWN_DURATION
	_last_countdown_beat = 3
	state = RoundState.COUNTDOWN
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED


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
