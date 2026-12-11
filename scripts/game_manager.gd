extends Node
## Autoload. Score, magazine, pause, and camera-shake requests.

signal score_changed(new_score: int)
signal combo_changed(new_combo: int, increased: bool)
signal score_popup_requested(world_position: Vector3, points: int, tag: String, accent_color: Color)
signal ammo_changed(current: int, magazine_size: int)
signal reloading_changed(is_reloading: bool)
signal trauma_requested(amount: float)
signal hit_confirmed
signal dry_fire
signal pause_changed(is_paused: bool)

## Bitmask for 3D physics layer 2 (targets).
const TARGET_LAYER: int = 2
const MAGAZINE_SIZE: int = 3
const MAX_COMBO: int = 5

var score: int = 0
var combo: int = 1
var ammo: int = MAGAZINE_SIZE
var reloading: bool = false
var paused: bool = false


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED


func _unhandled_input(event: InputEvent) -> void:
	if not event.is_action_pressed("ui_cancel"):
		return
	paused = not paused
	get_tree().paused = paused
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE if paused else Input.MOUSE_MODE_CAPTURED
	pause_changed.emit(paused)
	get_viewport().set_input_as_handled()


func add_score(amount: int) -> void:
	if amount == 0:
		return
	score += amount
	score_changed.emit(score)


func register_kill(base_points: int, world_position: Vector3, tag: String = "", accent_color: Color = Color(1.0, 0.96, 0.80)) -> int:
	var awarded := base_points * combo
	add_score(awarded)
	score_popup_requested.emit(world_position, awarded, tag, accent_color)
	combo = mini(combo + 1, MAX_COMBO)
	combo_changed.emit(combo, true)
	return awarded


func reset_combo() -> void:
	if combo == 1:
		return
	combo = 1
	combo_changed.emit(combo, false)


func try_fire() -> bool:
	if reloading:
		return false
	if ammo <= 0:
		dry_fire.emit()
		return false
	ammo -= 1
	ammo_changed.emit(ammo, MAGAZINE_SIZE)
	return true


func start_reload() -> bool:
	if reloading or ammo >= MAGAZINE_SIZE:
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
	hit_confirmed.emit()
