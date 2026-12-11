extends Control
## Score, combo multiplier, ammo, dry-fire reload prompt, world score popups, and pause.
## Aiming is the shotgun bead, so there is no crosshair.

const HINT_TEXT := "LMB Shoot   RMB Aim   R Reload   Esc Pause"

@onready var _score_label: Label = $ScoreLabel
@onready var _combo_label: Label = $ComboLabel
@onready var _ammo_label: Label = $AmmoLabel
@onready var _reload_prompt_label: Label = $ReloadPromptLabel
@onready var _hint_label: Label = $HintLabel
@onready var _popup_layer: Control = $PopupLayer
@onready var _pause_label: Label = $PauseLabel

var _ammo: int = 3
var _magazine: int = 3
var _reloading: bool = false
var _dry_fired: bool = false
var _hud_ready: bool = false
var _score_tween: Tween
var _combo_tween: Tween
var _ammo_tween: Tween
var _ammo_flash_tween: Tween
var _reload_prompt_tween: Tween


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	for child in get_children():
		if child is Control:
			(child as Control).mouse_filter = Control.MOUSE_FILTER_IGNORE
	_style(_score_label, 32, Color(0.96, 0.94, 0.86))
	_style(_combo_label, 24, Color(1.0, 0.85, 0.30))
	_style(_ammo_label, 28, Color(0.62, 0.95, 0.72))
	_style(_reload_prompt_label, 26, Color(1.0, 0.32, 0.26))
	_style(_hint_label, 16, Color(1, 1, 1, 0.55))
	_style(_pause_label, 54, Color(0.97, 0.96, 0.92))
	_hint_label.text = HINT_TEXT
	_combo_label.visible = false
	_reload_prompt_label.visible = false
	_pause_label.visible = false
	GameManager.score_changed.connect(_on_score)
	GameManager.combo_changed.connect(_on_combo)
	GameManager.score_popup_requested.connect(_on_score_popup)
	GameManager.ammo_changed.connect(_on_ammo)
	GameManager.reloading_changed.connect(_on_reloading)
	GameManager.dry_fire.connect(_on_dry_fire)
	GameManager.pause_changed.connect(_on_pause)
	_on_score(GameManager.score)
	_on_combo(GameManager.combo, false)
	_on_ammo(GameManager.ammo, GameManager.MAGAZINE_SIZE)
	_hud_ready = true


func _on_score(new_score: int) -> void:
	_score_label.text = "SCORE  %06d" % new_score
	if _hud_ready:
		_punch(_score_label, true)


func _on_combo(new_combo: int, increased: bool) -> void:
	if new_combo <= 1:
		if _combo_tween != null and _combo_tween.is_valid():
			_combo_tween.kill()
		_combo_label.visible = false
		return
	_combo_label.text = "x%d COMBO" % new_combo
	_combo_label.visible = true
	var combo_colors := [
		Color(1.0, 0.90, 0.38),
		Color(1.0, 0.76, 0.22),
		Color(1.0, 0.56, 0.16),
		Color(1.0, 0.36, 0.20),
	]
	var color_idx := clampi(new_combo - 2, 0, combo_colors.size() - 1)
	_combo_label.add_theme_color_override("font_color", combo_colors[color_idx])
	_combo_label.pivot_offset = Vector2(0.0, _combo_label.size.y * 0.5)
	if increased:
		if _combo_tween != null and _combo_tween.is_valid():
			_combo_tween.kill()
		_combo_label.scale = Vector2(1.32, 1.32)
		_combo_tween = create_tween()
		_combo_tween.tween_property(_combo_label, "scale", Vector2.ONE, 0.18).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)


func _on_score_popup(world_pos: Vector3, points: int, tag: String, accent_color: Color) -> void:
	if _popup_layer == null:
		return
	var cam := get_viewport().get_camera_3d()
	if cam == null or cam.is_position_behind(world_pos):
		return
	var viewport_size := get_viewport_rect().size
	var screen_pos := cam.unproject_position(world_pos)
	for child in _popup_layer.get_children():
		if child is Label:
			var other := child as Label
			var other_center := other.position + other.size * 0.5
			if other_center.distance_to(screen_pos) < 34.0:
				screen_pos.y -= 30.0
				screen_pos.x += randf_range(-16.0, 16.0)
	screen_pos.x = clampf(screen_pos.x, 56.0, maxf(viewport_size.x - 56.0, 56.0))
	screen_pos.y = clampf(screen_pos.y, 70.0, maxf(viewport_size.y - 96.0, 70.0))

	var popup := Label.new()
	popup.mouse_filter = Control.MOUSE_FILTER_IGNORE
	popup.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	popup.text = "+%d %s" % [points, tag] if not tag.is_empty() else "+%d" % points
	_style(popup, 31 if not tag.is_empty() else 26, accent_color)
	_popup_layer.add_child(popup)
	popup.reset_size()
	popup.pivot_offset = popup.size * 0.5
	popup.position = screen_pos - popup.size * 0.5
	popup.scale = Vector2(0.68, 0.68)

	var tw := popup.create_tween().set_parallel(true)
	tw.tween_property(popup, "scale", Vector2(1.16, 1.16), 0.10).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tw.tween_property(popup, "scale", Vector2.ONE, 0.12).set_delay(0.10).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	tw.tween_property(popup, "position:y", popup.position.y - 62.0, 0.75).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	tw.tween_property(popup, "modulate:a", 0.0, 0.36).set_delay(0.39).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	tw.chain().tween_callback(popup.queue_free)


func _on_ammo(current: int, magazine_size: int) -> void:
	_ammo = current
	_magazine = magazine_size
	if _ammo > 0:
		_clear_reload_prompt()
		_stop_ammo_flash()
	_refresh_ammo()


func _on_reloading(is_reloading: bool) -> void:
	_reloading = is_reloading
	if _reloading:
		_clear_reload_prompt()
		_stop_ammo_flash()
	_refresh_ammo()


func _on_dry_fire() -> void:
	_punch(_ammo_label, false)
	if _ammo_flash_tween != null and _ammo_flash_tween.is_valid():
		_ammo_flash_tween.kill()
	_ammo_label.add_theme_color_override("font_color", Color(1.0, 0.15, 0.12))
	_ammo_label.modulate = Color(1.35, 0.25, 0.25)
	_ammo_flash_tween = create_tween()
	_ammo_flash_tween.tween_property(_ammo_label, "modulate", Color.WHITE, 0.14).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	_ammo_flash_tween.tween_property(_ammo_label, "modulate", Color(1.35, 0.25, 0.25), 0.08)
	_ammo_flash_tween.tween_property(_ammo_label, "modulate", Color.WHITE, 0.16).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	_ammo_flash_tween.tween_callback(func() -> void:
		if _ammo == 0 and not _reloading:
			_ammo_label.add_theme_color_override("font_color", Color(1.0, 0.36, 0.30))
	)

	_dry_fired = true
	_reload_prompt_label.visible = true
	_reload_prompt_label.modulate = Color.WHITE
	_reload_prompt_label.pivot_offset = _reload_prompt_label.size * 0.5
	_reload_prompt_label.scale = Vector2(1.22, 1.22)
	if _reload_prompt_tween != null and _reload_prompt_tween.is_valid():
		_reload_prompt_tween.kill()
	_reload_prompt_tween = create_tween()
	_reload_prompt_tween.tween_property(_reload_prompt_label, "scale", Vector2.ONE, 0.16).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	_reload_prompt_tween.tween_callback(_start_reload_prompt_pulse)


func _start_reload_prompt_pulse() -> void:
	if not _dry_fired:
		return
	if _reload_prompt_tween != null and _reload_prompt_tween.is_valid():
		_reload_prompt_tween.kill()
	_reload_prompt_tween = create_tween().set_loops()
	_reload_prompt_tween.tween_property(_reload_prompt_label, "modulate:a", 0.55, 0.38).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	_reload_prompt_tween.tween_property(_reload_prompt_label, "modulate:a", 1.0, 0.38).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)


func _clear_reload_prompt() -> void:
	_dry_fired = false
	if _reload_prompt_tween != null and _reload_prompt_tween.is_valid():
		_reload_prompt_tween.kill()
	if _reload_prompt_label:
		_reload_prompt_label.visible = false
		_reload_prompt_label.scale = Vector2.ONE
		_reload_prompt_label.modulate = Color.WHITE


func _stop_ammo_flash() -> void:
	if _ammo_flash_tween != null and _ammo_flash_tween.is_valid():
		_ammo_flash_tween.kill()
	if _ammo_label:
		_ammo_label.modulate = Color.WHITE


func _on_pause(is_paused: bool) -> void:
	_pause_label.visible = is_paused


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
	var ammo_color := Color(1.0, 0.36, 0.30) if _ammo == 0 else Color(0.62, 0.95, 0.72)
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
	label.pivot_offset = Vector2(0.0 if is_score else label.size.x, label.size.y * 0.5)
	label.scale = Vector2(1.1, 1.1)
	tw = create_tween()
	tw.tween_property(label, "scale", Vector2.ONE, 0.1).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	if is_score:
		_score_tween = tw
	else:
		_ammo_tween = tw
