extends Control
## Score, combo multiplier, 60s timer, target status, countdown, dry-fire prompt, world popups, and round summary.
## Aiming is the shotgun bead, so there is no crosshair.

const HINT_TEXT := "LMB Shoot   RMB Aim   R Reload   Esc Pause"

@onready var _score_label: Label = $ScoreLabel
@onready var _combo_label: Label = $ComboLabel
@onready var _timer_label: Label = $TimerLabel
@onready var _target_label: Label = $TargetLabel
@onready var _ammo_label: Label = $AmmoLabel
@onready var _reload_prompt_label: Label = $ReloadPromptLabel
@onready var _hint_label: Label = $HintLabel
@onready var _popup_layer: Control = $PopupLayer
@onready var _pause_label: Label = $PauseLabel
@onready var _countdown_label: Label = $CountdownLabel
@onready var _summary_overlay: ColorRect = $SummaryOverlay
@onready var _summary_card: PanelContainer = $SummaryOverlay/Card
@onready var _banner_label: Label = $SummaryOverlay/Card/VBox/BannerLabel
@onready var _sub_banner_label: Label = $SummaryOverlay/Card/VBox/SubBannerLabel
@onready var _stats_grid: GridContainer = $SummaryOverlay/Card/VBox/StatsGrid
@onready var _final_score_value: Label = $SummaryOverlay/Card/VBox/StatsGrid/FinalScoreValue
@onready var _target_score_value: Label = $SummaryOverlay/Card/VBox/StatsGrid/TargetScoreValue
@onready var _accuracy_value: Label = $SummaryOverlay/Card/VBox/StatsGrid/AccuracyValue
@onready var _targets_value: Label = $SummaryOverlay/Card/VBox/StatsGrid/TargetsValue
@onready var _best_combo_value: Label = $SummaryOverlay/Card/VBox/StatsGrid/BestComboValue
@onready var _play_again_button: Button = $SummaryOverlay/Card/VBox/PlayAgainButton

var _ammo: int = 3
var _magazine: int = 3
var _reloading: bool = false
var _dry_fired: bool = false
var _hud_ready: bool = false
var _last_urgent_second: int = 11
var _score_tween: Tween
var _combo_tween: Tween
var _ammo_tween: Tween
var _ammo_flash_tween: Tween
var _reload_prompt_tween: Tween
var _countdown_tween: Tween
var _timer_tween: Tween
var _target_tween: Tween
var _summary_tween: Tween
var _summary_card_style: StyleBoxFlat


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	for child in get_children():
		if child is Control and child != _summary_overlay:
			(child as Control).mouse_filter = Control.MOUSE_FILTER_IGNORE
	_style(_score_label, 32, Color(0.96, 0.94, 0.86))
	_style(_combo_label, 24, Color(1.0, 0.85, 0.30))
	_style(_timer_label, 34, Color(0.98, 0.96, 0.90))
	_style(_target_label, 19, Color(0.95, 0.88, 0.68))
	_style(_ammo_label, 28, Color(0.62, 0.95, 0.72))
	_style(_reload_prompt_label, 26, Color(1.0, 0.32, 0.26))
	_style(_hint_label, 16, Color(1, 1, 1, 0.55))
	_style(_pause_label, 54, Color(0.97, 0.96, 0.92))
	_style(_countdown_label, 96, Color(1.0, 0.94, 0.72), 10)
	_style_summary()
	_hint_label.text = HINT_TEXT
	_combo_label.visible = false
	_reload_prompt_label.visible = false
	_pause_label.visible = false
	_countdown_label.visible = false
	_summary_overlay.visible = false
	_play_again_button.pressed.connect(_on_play_again_pressed)

	GameManager.score_changed.connect(_on_score)
	GameManager.combo_changed.connect(_on_combo)
	GameManager.score_popup_requested.connect(_on_score_popup)
	GameManager.ammo_changed.connect(_on_ammo)
	GameManager.reloading_changed.connect(_on_reloading)
	GameManager.dry_fire.connect(_on_dry_fire)
	GameManager.pause_changed.connect(_on_pause)
	GameManager.round_state_changed.connect(_on_round_state)
	GameManager.countdown_beat.connect(_on_countdown_beat)
	GameManager.time_changed.connect(_on_time)
	GameManager.target_cleared.connect(_on_target_cleared)
	GameManager.round_restarted.connect(_on_round_restarted)

	_on_score(GameManager.score)
	_on_combo(GameManager.combo, false)
	_on_ammo(GameManager.ammo, GameManager.MAGAZINE_SIZE)
	_on_time(GameManager.time_left)
	_refresh_target_label(GameManager.score)
	_on_round_state(GameManager.state)
	if GameManager.state == GameManager.RoundState.COUNTDOWN:
		_on_countdown_beat(str(maxi(ceili(GameManager.countdown_left), 1)), false)
	_hud_ready = true


func _on_score(new_score: int) -> void:
	_score_label.text = "SCORE  %06d" % new_score
	_refresh_target_label(new_score)
	if _hud_ready and new_score > 0:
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


func _on_countdown_beat(text: String, is_go: bool) -> void:
	if _countdown_tween != null and _countdown_tween.is_valid():
		_countdown_tween.kill()
	_countdown_label.text = text
	_countdown_label.add_theme_font_size_override("font_size", 88 if is_go else 98)
	_countdown_label.add_theme_color_override(
		"font_color",
		Color(0.45, 1.0, 0.58) if is_go else Color(1.0, 0.94, 0.72)
	)
	_countdown_label.visible = true
	_countdown_label.modulate = Color.WHITE
	var c_size := _countdown_label.size if _countdown_label.size.x > 0.0 else Vector2(520.0, 160.0)
	_countdown_label.pivot_offset = c_size * 0.5
	_countdown_label.scale = Vector2(1.48, 1.48)
	_countdown_tween = create_tween().set_parallel(true)
	_countdown_tween.tween_property(_countdown_label, "scale", Vector2.ONE, 0.22).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	_countdown_tween.tween_property(_countdown_label, "modulate:a", 0.0, 0.36).set_delay(0.36 if is_go else 0.54).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	_countdown_tween.chain().tween_callback(_countdown_label.hide)


func _on_time(seconds_left: float) -> void:
	_timer_label.text = "TIME  %.1f" % maxf(seconds_left, 0.0)
	if seconds_left <= 10.0 and GameManager.state == GameManager.RoundState.PLAYING:
		_timer_label.add_theme_color_override("font_color", Color(1.0, 0.24, 0.20))
		var whole := ceili(seconds_left)
		if whole > 0 and whole < _last_urgent_second:
			_last_urgent_second = whole
			if _timer_tween != null and _timer_tween.is_valid():
				_timer_tween.kill()
			var t_size := _timer_label.size if _timer_label.size.x > 0.0 else Vector2(320.0, 44.0)
			_timer_label.pivot_offset = t_size * 0.5
			_timer_label.scale = Vector2(1.18, 1.18)
			_timer_tween = create_tween()
			_timer_tween.tween_property(_timer_label, "scale", Vector2.ONE, 0.22).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	elif seconds_left > 10.0:
		_last_urgent_second = 11
		_timer_label.add_theme_color_override("font_color", Color(0.98, 0.96, 0.90))


func _refresh_target_label(current_score: int) -> void:
	if current_score >= GameManager.target_score:
		_target_label.text = "TARGET CLEARED!"
		_target_label.add_theme_color_override("font_color", Color(0.32, 0.98, 0.48))
	else:
		_target_label.text = "TARGET  %d / %d" % [current_score, GameManager.target_score]
		_target_label.add_theme_color_override("font_color", Color(0.95, 0.88, 0.68))


func _on_target_cleared() -> void:
	_refresh_target_label(GameManager.score)
	if _target_tween != null and _target_tween.is_valid():
		_target_tween.kill()
	var t_size := _target_label.size if _target_label.size.x > 0.0 else Vector2(420.0, 32.0)
	_target_label.pivot_offset = t_size * 0.5
	_target_label.scale = Vector2(1.28, 1.28)
	_target_tween = create_tween()
	_target_tween.tween_property(_target_label, "scale", Vector2.ONE, 0.24).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)


func _on_round_state(new_state: GameManager.RoundState) -> void:
	if new_state == GameManager.RoundState.ROUND_OVER:
		_show_summary()


func _show_summary() -> void:
	if _countdown_tween != null and _countdown_tween.is_valid():
		_countdown_tween.kill()
	_countdown_label.visible = false
	_pause_label.visible = false
	_clear_reload_prompt()
	_stop_ammo_flash()

	var cleared := GameManager.is_target_cleared()
	if cleared:
		_banner_label.text = "STAGE CLEARED!"
		_banner_label.add_theme_color_override("font_color", Color(0.42, 0.98, 0.56))
		_sub_banner_label.text = "TIME UP — GREAT SHOOTING!"
	else:
		_banner_label.text = "TARGET MISSED"
		_banner_label.add_theme_color_override("font_color", Color(1.0, 0.38, 0.26))
		_sub_banner_label.text = "REACH %d POINTS TO CLEAR" % GameManager.target_score

	if _summary_card_style:
		_summary_card_style.border_color = Color(0.36, 0.92, 0.52, 0.9) if cleared else Color(0.96, 0.36, 0.24, 0.9)

	_final_score_value.text = str(GameManager.score)
	_target_score_value.text = str(GameManager.target_score)
	if GameManager.shots_fired > 0:
		var acc := int(round(GameManager.accuracy_percent()))
		_accuracy_value.text = "%d%% (%d/%d)" % [acc, GameManager.shots_hit, GameManager.shots_fired]
	else:
		_accuracy_value.text = "0%"
	_targets_value.text = str(GameManager.targets_destroyed)
	_best_combo_value.text = "x%d" % GameManager.max_combo

	_summary_overlay.visible = true
	_summary_overlay.modulate = Color(1.0, 1.0, 1.0, 0.0)
	var card_size := _summary_card.size if _summary_card.size.x > 0.0 else Vector2(480.0, 440.0)
	_summary_card.pivot_offset = card_size * 0.5
	_summary_card.scale = Vector2(0.90, 0.90)
	if _summary_tween != null and _summary_tween.is_valid():
		_summary_tween.kill()
	_summary_tween = create_tween().set_parallel(true)
	_summary_tween.tween_property(_summary_overlay, "modulate:a", 1.0, 0.20).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	_summary_tween.tween_property(_summary_card, "scale", Vector2.ONE, 0.22).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	_play_again_button.grab_focus()


func _on_play_again_pressed() -> void:
	GameManager.restart_round()


func _on_round_restarted() -> void:
	if _summary_tween != null and _summary_tween.is_valid():
		_summary_tween.kill()
	_summary_overlay.visible = false
	_summary_overlay.modulate = Color.WHITE
	_summary_card.scale = Vector2.ONE
	_play_again_button.release_focus()
	if _popup_layer:
		for child in _popup_layer.get_children():
			child.queue_free()
	_last_urgent_second = 11
	if _timer_tween != null and _timer_tween.is_valid():
		_timer_tween.kill()
	_timer_label.scale = Vector2.ONE
	if _target_tween != null and _target_tween.is_valid():
		_target_tween.kill()
	_target_label.scale = Vector2.ONE
	_clear_reload_prompt()
	_stop_ammo_flash()
	_refresh_target_label(GameManager.score)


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


func _style(label: Label, size: int, color: Color, outline: int = 6) -> void:
	label.add_theme_font_size_override("font_size", size)
	label.add_theme_color_override("font_color", color)
	label.add_theme_constant_override("outline_size", outline)
	label.add_theme_color_override("font_outline_color", Color(0.02, 0.03, 0.05, 0.9))


func _style_summary() -> void:
	var card_style := StyleBoxFlat.new()
	card_style.bg_color = Color(0.07, 0.10, 0.14, 0.94)
	card_style.border_color = Color(0.36, 0.92, 0.52, 0.9)
	card_style.set_border_width_all(2)
	card_style.set_corner_radius_all(14)
	card_style.set_content_margin_all(28)
	card_style.content_margin_left = 34
	card_style.content_margin_right = 34
	_summary_card_style = card_style
	_summary_card.add_theme_stylebox_override("panel", card_style)

	_style(_banner_label, 40, Color(0.42, 0.98, 0.56), 8)
	_style(_sub_banner_label, 17, Color(0.76, 0.83, 0.90), 4)

	for child in _stats_grid.get_children():
		if child is Label:
			var label := child as Label
			if label.name.ends_with("Key"):
				_style(label, 20, Color(0.74, 0.80, 0.88), 4)
			else:
				_style(label, 22, Color(0.98, 0.96, 0.88), 5)

	_play_again_button.add_theme_font_size_override("font_size", 22)
	_play_again_button.add_theme_color_override("font_color", Color(0.98, 0.97, 0.92))
	_play_again_button.add_theme_color_override("font_hover_color", Color(1.0, 1.0, 1.0))
	_play_again_button.add_theme_color_override("font_pressed_color", Color(0.90, 0.96, 0.90))
	_play_again_button.add_theme_constant_override("outline_size", 4)
	_play_again_button.add_theme_color_override("font_outline_color", Color(0.02, 0.05, 0.04, 0.9))
	_play_again_button.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND

	var normal := StyleBoxFlat.new()
	normal.bg_color = Color(0.18, 0.52, 0.30)
	normal.border_color = Color(0.45, 0.95, 0.58)
	normal.set_border_width_all(2)
	normal.set_corner_radius_all(10)

	var hover := normal.duplicate() as StyleBoxFlat
	hover.bg_color = Color(0.24, 0.64, 0.38)
	hover.border_color = Color(0.65, 1.0, 0.74)

	var pressed := normal.duplicate() as StyleBoxFlat
	pressed.bg_color = Color(0.14, 0.40, 0.24)

	_play_again_button.add_theme_stylebox_override("normal", normal)
	_play_again_button.add_theme_stylebox_override("hover", hover)
	_play_again_button.add_theme_stylebox_override("focus", hover)
	_play_again_button.add_theme_stylebox_override("pressed", pressed)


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
