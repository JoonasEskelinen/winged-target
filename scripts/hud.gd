extends Control
## Score, ammo, reload state, pause, and a screen-space crosshair.

@onready var _score_label: Label = $ScoreLabel
@onready var _ammo_label: Label = $AmmoLabel
@onready var _hint_label: Label = $HintLabel
@onready var _pause_label: Label = $PauseLabel

var _ammo: int = 3
var _magazine: int = 3
var _reloading: bool = false
var _paused: bool = false
var _hit_flash: float = 0.0
var _hud_ready: bool = false
var _score_tween: Tween
var _ammo_tween: Tween


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	for child in get_children():
		if child is Control:
			(child as Control).mouse_filter = Control.MOUSE_FILTER_IGNORE
	_style(_score_label, 32, Color(0.96, 0.94, 0.86))
	_style(_ammo_label, 28, Color(0.62, 0.95, 0.72))
	_style(_hint_label, 16, Color(1, 1, 1, 0.55))
	_style(_pause_label, 54, Color(0.97, 0.96, 0.92))
	_pause_label.visible = false
	GameManager.score_changed.connect(_on_score)
	GameManager.ammo_changed.connect(_on_ammo)
	GameManager.reloading_changed.connect(_on_reloading)
	GameManager.hit_confirmed.connect(_on_hit)
	GameManager.dry_fire.connect(_on_dry_fire)
	GameManager.pause_changed.connect(_on_pause)
	_on_score(GameManager.score)
	_on_ammo(GameManager.ammo, GameManager.MAGAZINE_SIZE)
	_hud_ready = true


func _process(delta: float) -> void:
	if _hit_flash > 0.0:
		_hit_flash = maxf(_hit_flash - delta, 0.0)
	queue_redraw()


func _draw() -> void:
	if _paused:
		return
	var center := get_local_mouse_position()
	var hot := clampf(_hit_flash / 0.12, 0.0, 1.0)
	var color := Color(0.96, 0.97, 1.0).lerp(Color(1.0, 0.38, 0.28), hot)
	_draw_ticks(center, 5.0, 12.0, 3.4, Color(0.02, 0.03, 0.05, 0.8))
	_draw_ticks(center, 5.0, 12.0, 1.6, color)
	draw_circle(center, 1.6, color)
	if _reloading:
		var spin := float(Time.get_ticks_msec()) * 0.006
		draw_arc(center, 14.0, spin, spin + 2.1, 18, Color(1.0, 0.78, 0.35, 0.95), 2.0, true)


func _draw_ticks(center: Vector2, gap: float, length: float, width: float, color: Color) -> void:
	draw_line(center + Vector2(gap, 0.0), center + Vector2(gap + length, 0.0), color, width, true)
	draw_line(center + Vector2(-gap, 0.0), center + Vector2(-gap - length, 0.0), color, width, true)
	draw_line(center + Vector2(0.0, gap), center + Vector2(0.0, gap + length), color, width, true)
	draw_line(center + Vector2(0.0, -gap), center + Vector2(0.0, -gap - length), color, width, true)


func _on_score(new_score: int) -> void:
	_score_label.text = "SCORE  %06d" % new_score
	if _hud_ready:
		_punch(_score_label, true)


func _on_ammo(current: int, magazine_size: int) -> void:
	_ammo = current
	_magazine = magazine_size
	_refresh_ammo()


func _on_reloading(is_reloading: bool) -> void:
	_reloading = is_reloading
	_refresh_ammo()


func _on_hit() -> void:
	_hit_flash = 0.12


func _on_dry_fire() -> void:
	_punch(_ammo_label, false)


func _on_pause(is_paused: bool) -> void:
	_paused = is_paused
	_pause_label.visible = is_paused
	queue_redraw()


func _refresh_ammo() -> void:
	if _reloading:
		_ammo_label.text = "RELOADING"
		_ammo_label.add_theme_color_override("font_color", Color(1.0, 0.78, 0.35))
		_hint_label.add_theme_color_override("font_color", Color(1, 1, 1, 0.55))
		return
	var marks := ""
	for i in _magazine:
		marks += "● " if i < _ammo else "○ "
	_ammo_label.text = "%s  %d/%d" % [marks.strip_edges(), _ammo, _magazine]
	var ammo_color := Color(1.0, 0.42, 0.35) if _ammo == 0 else Color(0.62, 0.95, 0.72)
	_ammo_label.add_theme_color_override("font_color", ammo_color)
	var hint_color := Color(1.0, 0.78, 0.35, 0.95) if _ammo == 0 else Color(1, 1, 1, 0.55)
	_hint_label.add_theme_color_override("font_color", hint_color)


func _style(label: Label, size: int, color: Color) -> void:
	label.add_theme_font_size_override("font_size", size)
	label.add_theme_color_override("font_color", color)
	label.add_theme_constant_override("outline_size", 6)
	label.add_theme_color_override("font_outline_color", Color(0.02, 0.03, 0.05, 0.9))


func _punch(label: Label, is_score: bool) -> void:
	var tw := _score_tween if is_score else _ammo_tween
	if tw != null and tw.is_valid():
		tw.kill()
	label.scale = Vector2(1.1, 1.1)
	tw = create_tween()
	tw.tween_property(label, "scale", Vector2.ONE, 0.1).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	if is_score:
		_score_tween = tw
	else:
		_ammo_tween = tw
