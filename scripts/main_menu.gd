extends Control
## Seamless Main Menu: clean full-rect artwork backdrop, arched "WINGED TARGET" display logo,
## frameless bottom-center menu labels, Keyboards & Top-5 overlays, and subtle UI audio.

const _MIX_RATE := 22050
const _TITLE_TEXT := "WINGED TARGET"

@onready var _background: TextureRect = $Background
@onready var _bottom_fade: TextureRect = $BottomFade
@onready var _arched_title: Control = $ArchedTitle
@onready var _new_game_button: Button = $MenuVBox/NewGameButton
@onready var _keyboards_button: Button = $MenuVBox/KeyboardsButton
@onready var _settings_button: Button = $MenuVBox/SettingsButton
@onready var _top5_button: Button = $MenuVBox/Top5Button
@onready var _quit_game_button: Button = $MenuVBox/QuitGameButton

@onready var _controls_overlay: ColorRect = $ControlsOverlay
@onready var _controls_card: PanelContainer = $ControlsOverlay/Card
@onready var _controls_title: Label = $ControlsOverlay/Card/VBox/TitleLabel
@onready var _rules_vbox: VBoxContainer = $ControlsOverlay/Card/VBox/RulesVBox
@onready var _controls_heading: Label = $ControlsOverlay/Card/VBox/ControlsHeading
@onready var _controls_grid: GridContainer = $ControlsOverlay/Card/VBox/ControlsGrid
@onready var _controls_back_button: Button = $ControlsOverlay/Card/VBox/ControlsBackButton

@onready var _top5_overlay: ColorRect = $Top5Overlay
@onready var _top5_card: PanelContainer = $Top5Overlay/Card
@onready var _top5_title: Label = $Top5Overlay/Card/VBox/TitleLabel
@onready var _top5_subtitle: Label = $Top5Overlay/Card/VBox/SubTitleLabel
@onready var _entries_vbox: VBoxContainer = $Top5Overlay/Card/VBox/EntriesVBox
@onready var _top5_back_button: Button = $Top5Overlay/Card/VBox/Top5BackButton

@onready var _settings_overlay: ColorRect = $SettingsOverlay
@onready var _settings_card: PanelContainer = $SettingsOverlay/Card
@onready var _settings_title: Label = $SettingsOverlay/Card/VBox/TitleLabel
@onready var _sens_label: Label = $SettingsOverlay/Card/VBox/SensHeader/SensLabel
@onready var _sens_value: Label = $SettingsOverlay/Card/VBox/SensHeader/SensValue
@onready var _sens_slider: HSlider = $SettingsOverlay/Card/VBox/SensSlider
@onready var _vol_label: Label = $SettingsOverlay/Card/VBox/VolHeader/VolLabel
@onready var _vol_value: Label = $SettingsOverlay/Card/VBox/VolHeader/VolValue
@onready var _vol_slider: HSlider = $SettingsOverlay/Card/VBox/VolSlider
@onready var _reset_settings_button: Button = $SettingsOverlay/Card/VBox/ButtonRow/ResetSettingsButton
@onready var _settings_back_button: Button = $SettingsOverlay/Card/VBox/ButtonRow/SettingsBackButton

@onready var _loading_overlay: ColorRect = $LoadingOverlay
@onready var _loading_card: PanelContainer = $LoadingOverlay/Card
@onready var _loading_title: Label = $LoadingOverlay/Card/VBox/TitleLabel
@onready var _loading_bar: ProgressBar = $LoadingOverlay/Card/VBox/LoadingBar
@onready var _loading_status: Label = $LoadingOverlay/Card/VBox/StatusLabel
@onready var _ui_player: AudioStreamPlayer = $UiPlayer

var _hover_stream: AudioStreamWAV
var _click_stream: AudioStreamWAV
var _ui_ready: bool = false
var _active_menu_button: Button
var _last_return_button: Button
var _overlay_tween: Tween
var _menu_base_texts: Dictionary = {}
var _loading_game: bool = false
var _switching_scene: bool = false
var _loading_dot_timer: float = 0.0
var _loading_dot_step: int = 3
var _syncing_settings: bool = false


func _ready() -> void:
	GameManager.enter_main_menu()
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE

	_background.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_background.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	_bottom_fade.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_bottom_fade.stretch_mode = TextureRect.STRETCH_SCALE

	_hover_stream = _synth_hover()
	_click_stream = _synth_click()

	_build_arched_title()
	if OS.has_feature("web"):
		_quit_game_button.visible = false
		_quit_game_button.focus_mode = Control.FOCUS_NONE
	_apply_styles()
	_connect_signals()
	_sync_settings_ui()
	_refresh_top5_entries()
	_last_return_button = _new_game_button
	_new_game_button.grab_focus()
	_set_menu_item_active(_new_game_button, true, false)
	_ui_ready = true


func _process(delta: float) -> void:
	if not _loading_game:
		return
	_loading_dot_timer += delta
	if _loading_dot_timer >= 0.26:
		_loading_dot_timer = 0.0
		_loading_dot_step = (_loading_dot_step % 3) + 1
		_loading_title.text = "LOADING" + ".".repeat(_loading_dot_step)
	var progress: Array = []
	var status: ResourceLoader.ThreadLoadStatus = ResourceLoader.load_threaded_get_status(GameManager.GAME_SCENE_PATH, progress)
	var pct: float = float(progress[0]) * 100.0 if not progress.is_empty() else _loading_bar.value
	_loading_bar.value = move_toward(_loading_bar.value, clampf(maxf(pct, _loading_bar.value), 8.0, 96.0), delta * 180.0)
	if status == ResourceLoader.THREAD_LOAD_LOADED:
		_loading_game = false
		var packed: PackedScene = ResourceLoader.load_threaded_get(GameManager.GAME_SCENE_PATH) as PackedScene
		_finish_scene_switch(packed)
	elif status == ResourceLoader.THREAD_LOAD_FAILED or status == ResourceLoader.THREAD_LOAD_INVALID_RESOURCE:
		_loading_game = false
		_finish_scene_switch(null)


func _unhandled_input(event: InputEvent) -> void:
	if _loading_game or _switching_scene:
		return
	if not event.is_action_pressed("ui_cancel"):
		return
	if _controls_overlay.visible:
		_play_click()
		_close_overlay(_controls_overlay, _controls_card, _keyboards_button)
		get_viewport().set_input_as_handled()
	elif _top5_overlay.visible:
		_play_click()
		_close_overlay(_top5_overlay, _top5_card, _top5_button)
		get_viewport().set_input_as_handled()
	elif _settings_overlay.visible:
		_play_click()
		GameManager.save_settings()
		_close_overlay(_settings_overlay, _settings_card, _settings_button)
		get_viewport().set_input_as_handled()


func _build_arched_title() -> void:
	for child in _arched_title.get_children():
		child.queue_free()

	var base_font := get_theme_default_font()
	if base_font == null:
		base_font = ThemeDB.fallback_font
	var title_font := FontVariation.new()
	title_font.base_font = base_font
	title_font.variation_embolden = 0.65

	var font_size := 60
	var glyph_spacing := 6.0
	var char_widths: PackedFloat32Array = PackedFloat32Array()
	var total_width := 0.0
	for i in _TITLE_TEXT.length():
		var ch := _TITLE_TEXT.substr(i, 1)
		var w := font_size * 0.44 if ch == " " else title_font.get_string_size(ch, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x + glyph_spacing
		char_widths.append(w)
		total_width += w

	var box_w := _arched_title.size.x if _arched_title.size.x > 0.0 else 920.0
	var center_x := box_w * 0.5
	var base_y := 48.0
	var half_span := maxf(total_width * 0.5, 1.0)
	var arch_height := 34.0
	var cursor_x := -half_span

	for i in _TITLE_TEXT.length():
		var ch := _TITLE_TEXT.substr(i, 1)
		var w: float = char_widths[i]
		var x_rel := cursor_x + w * 0.5
		cursor_x += w
		if ch == " ":
			continue

		var u := clampf(x_rel / half_span, -1.0, 1.0)
		var y_offset := arch_height * (u * u)
		var slope := (2.0 * arch_height * u) / half_span
		var tilt := atan2(slope, 1.0) * 0.85

		var lbl := Label.new()
		lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
		lbl.text = ch
		lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		lbl.add_theme_font_override("font", title_font)
		lbl.add_theme_font_size_override("font_size", font_size)
		lbl.add_theme_color_override("font_color", Color.html("#ffd25a"))
		lbl.add_theme_color_override("font_outline_color", Color.html("#1a120b"))
		lbl.add_theme_color_override("font_shadow_color", Color(0.05, 0.03, 0.02, 0.90))
		lbl.add_theme_constant_override("outline_size", 10)
		lbl.add_theme_constant_override("shadow_offset_x", 0)
		lbl.add_theme_constant_override("shadow_offset_y", 6)
		lbl.add_theme_constant_override("shadow_outline_size", 8)
		_arched_title.add_child(lbl)

		var min_sz := lbl.get_minimum_size()
		lbl.size = min_sz
		lbl.pivot_offset = min_sz * 0.5
		lbl.position = Vector2(center_x + x_rel - min_sz.x * 0.5, base_y + y_offset - min_sz.y * 0.5)
		lbl.rotation = tilt


func _connect_signals() -> void:
	var main_items: Array[Button] = [
		_new_game_button,
		_keyboards_button,
		_settings_button,
		_top5_button,
		_quit_game_button,
	]
	for btn in main_items:
		if not btn.visible:
			continue
		btn.mouse_entered.connect(func() -> void:
			if btn.has_focus():
				_set_menu_item_active(btn, true, true)
			else:
				btn.grab_focus()
		)
		btn.focus_entered.connect(func() -> void:
			_set_menu_item_active(btn, true, true)
		)
		btn.focus_exited.connect(func() -> void:
			_set_menu_item_active(btn, false, false)
		)
		btn.mouse_exited.connect(func() -> void:
			if btn != get_viewport().gui_get_focus_owner():
				_set_menu_item_active(btn, false, false)
		)

	var overlay_back_buttons: Array[Button] = [_controls_back_button, _top5_back_button, _reset_settings_button, _settings_back_button]
	for back_btn in overlay_back_buttons:
		back_btn.mouse_entered.connect(_on_overlay_button_hovered.bind(back_btn, true))
		back_btn.mouse_exited.connect(_on_overlay_button_hovered.bind(back_btn, false))
		back_btn.focus_entered.connect(_on_overlay_button_hovered.bind(back_btn, true))
		back_btn.focus_exited.connect(_on_overlay_button_hovered.bind(back_btn, false))

	_new_game_button.pressed.connect(_on_new_game_pressed)
	_keyboards_button.pressed.connect(_on_keyboards_pressed)
	_settings_button.pressed.connect(_on_settings_pressed)
	_top5_button.pressed.connect(_on_top5_pressed)
	_quit_game_button.pressed.connect(_on_quit_game_pressed)
	_controls_back_button.pressed.connect(func() -> void:
		_play_click()
		_close_overlay(_controls_overlay, _controls_card, _keyboards_button)
	)
	_top5_back_button.pressed.connect(func() -> void:
		_play_click()
		_close_overlay(_top5_overlay, _top5_card, _top5_button)
	)
	_settings_back_button.pressed.connect(func() -> void:
		_play_click()
		GameManager.save_settings()
		_close_overlay(_settings_overlay, _settings_card, _settings_button)
	)
	_reset_settings_button.pressed.connect(_on_reset_settings_pressed)
	_sens_slider.value_changed.connect(_on_sens_slider_changed)
	_sens_slider.drag_ended.connect(_on_slider_drag_ended.bind(false))
	_vol_slider.value_changed.connect(_on_vol_slider_changed)
	_vol_slider.drag_ended.connect(_on_slider_drag_ended.bind(true))


func _set_menu_item_active(btn: Button, active: bool, with_sound: bool) -> void:
	if btn == null:
		return
	var base_text: String = str(_menu_base_texts.get(btn, btn.text))
	if active:
		if _active_menu_button != btn and with_sound and _ui_ready:
			_play_hover()
		_active_menu_button = btn
		btn.text = "▸ %s ◂" % base_text
	else:
		if _active_menu_button == btn:
			_active_menu_button = null
		btn.text = base_text

	var sz := btn.size if btn.size.x > 0.0 else btn.custom_minimum_size
	btn.pivot_offset = sz * 0.5
	var target_scale := Vector2(1.06, 1.06) if active else Vector2.ONE
	var tw := btn.create_tween()
	tw.tween_property(btn, "scale", target_scale, 0.10).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)


func _on_overlay_button_hovered(btn: Button, active: bool) -> void:
	if active and _ui_ready:
		_play_hover()
	var sz := btn.size if btn.size.x > 0.0 else btn.custom_minimum_size
	btn.pivot_offset = sz * 0.5
	var target_scale := Vector2(1.03, 1.03) if active else Vector2.ONE
	var tw := btn.create_tween()
	tw.tween_property(btn, "scale", target_scale, 0.09).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)


func _on_new_game_pressed() -> void:
	if _loading_game or _switching_scene:
		return
	_play_click()
	var main_items: Array[Button] = [
		_new_game_button,
		_keyboards_button,
		_settings_button,
		_top5_button,
		_quit_game_button,
	]
	for btn in main_items:
		btn.disabled = true
	_controls_overlay.visible = false
	_top5_overlay.visible = false
	_settings_overlay.visible = false
	_loading_bar.value = 8.0
	_loading_title.text = "LOADING..."
	_loading_status.text = "Preparing valley & shaders..."
	_loading_dot_timer = 0.0
	_loading_dot_step = 3
	if _overlay_tween != null and _overlay_tween.is_valid():
		_overlay_tween.kill()
	_loading_overlay.visible = true
	_loading_overlay.modulate = Color(1.0, 1.0, 1.0, 0.0)
	var card_size := _loading_card.size if _loading_card.size.x > 0.0 else Vector2(440.0, 180.0)
	_loading_card.pivot_offset = card_size * 0.5
	_loading_card.scale = Vector2(0.92, 0.92)
	_overlay_tween = create_tween().set_parallel(true)
	_overlay_tween.tween_property(_loading_overlay, "modulate:a", 1.0, 0.14).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	_overlay_tween.tween_property(_loading_card, "scale", Vector2.ONE, 0.16).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)

	var err: Error = ResourceLoader.load_threaded_request(GameManager.GAME_SCENE_PATH, "PackedScene")
	if err == OK:
		_loading_game = true
	else:
		_finish_scene_switch(null)


func _finish_scene_switch(packed: PackedScene) -> void:
	if _switching_scene:
		return
	_switching_scene = true
	_loading_bar.value = 100.0
	_loading_title.text = "LOADING..."
	_loading_status.text = "Entering valley..."
	await get_tree().process_frame
	await get_tree().process_frame
	if not is_inside_tree():
		return
	GameManager.start_new_game(packed)


func _on_keyboards_pressed() -> void:
	_play_click()
	_last_return_button = _keyboards_button
	_open_overlay(_controls_overlay, _controls_card, _controls_back_button)


func _on_top5_pressed() -> void:
	_play_click()
	_refresh_top5_entries()
	_last_return_button = _top5_button
	_open_overlay(_top5_overlay, _top5_card, _top5_back_button)


func _on_settings_pressed() -> void:
	_play_click()
	_sync_settings_ui()
	_last_return_button = _settings_button
	_open_overlay(_settings_overlay, _settings_card, _settings_back_button)


func _sync_settings_ui() -> void:
	_syncing_settings = true
	_sens_slider.value = GameManager.mouse_sensitivity_scale
	_vol_slider.value = GameManager.master_volume
	_sens_value.text = "%.2fx" % GameManager.mouse_sensitivity_scale
	_vol_value.text = "%d%%" % roundi(GameManager.master_volume * 100.0)
	_syncing_settings = false


func _on_sens_slider_changed(new_value: float) -> void:
	if _syncing_settings:
		return
	GameManager.set_mouse_sensitivity_scale(new_value, false)
	_sens_value.text = "%.2fx" % GameManager.mouse_sensitivity_scale


func _on_vol_slider_changed(new_value: float) -> void:
	if _syncing_settings:
		return
	GameManager.set_master_volume(new_value, false)
	_vol_value.text = "%d%%" % roundi(GameManager.master_volume * 100.0)


func _on_slider_drag_ended(_changed: bool, preview_click: bool) -> void:
	GameManager.save_settings()
	if preview_click:
		_play_click()


func _on_reset_settings_pressed() -> void:
	GameManager.reset_default_settings()
	_sync_settings_ui()
	_play_click()


func _on_quit_game_pressed() -> void:
	_play_click()
	get_tree().quit()


func _open_overlay(overlay: ColorRect, card: PanelContainer, focus_target: Button) -> void:
	if _overlay_tween != null and _overlay_tween.is_valid():
		_overlay_tween.kill()
	overlay.visible = true
	overlay.modulate = Color(1.0, 1.0, 1.0, 0.0)
	var card_size := card.size if card.size.x > 0.0 else Vector2(520.0, 420.0)
	card.pivot_offset = card_size * 0.5
	card.scale = Vector2(0.92, 0.92)
	_overlay_tween = create_tween().set_parallel(true)
	_overlay_tween.tween_property(overlay, "modulate:a", 1.0, 0.18).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	_overlay_tween.tween_property(card, "scale", Vector2.ONE, 0.20).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	focus_target.grab_focus()


func _close_overlay(overlay: ColorRect, card: PanelContainer, fallback_focus: Button) -> void:
	if _overlay_tween != null and _overlay_tween.is_valid():
		_overlay_tween.kill()
	overlay.visible = false
	overlay.modulate = Color.WHITE
	card.scale = Vector2.ONE
	var return_target := _last_return_button if _last_return_button != null else fallback_focus
	return_target.grab_focus()


func _refresh_top5_entries() -> void:
	for child in _entries_vbox.get_children():
		child.queue_free()

	var entries: Array[Dictionary] = HighScoreManager.get_entries()
	var rank_colors: Array[Color] = [
		Color(1.0, 0.86, 0.28),
		Color(0.86, 0.90, 0.96),
		Color(0.88, 0.60, 0.34),
		Color(0.76, 0.82, 0.88),
		Color(0.70, 0.76, 0.82),
	]

	for i in HighScoreManager.MAX_ENTRIES:
		var initials := "---"
		var score_text := "0"
		if i < entries.size():
			var item: Dictionary = entries[i]
			initials = str(item.get("initials", "PLAYER"))
			var sc: int = int(item.get("score", 0))
			score_text = HighScoreManager.format_score(sc)

		var row_panel := PanelContainer.new()
		row_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var row_style := StyleBoxFlat.new()
		row_style.bg_color = Color(0.09, 0.13, 0.19, 0.82) if i == 0 else Color(0.06, 0.09, 0.14, 0.72)
		row_style.border_color = Color(0.96, 0.74, 0.26, 0.75) if i == 0 else Color(0.28, 0.36, 0.48, 0.45)
		row_style.set_border_width_all(1)
		row_style.set_corner_radius_all(8)
		row_style.content_margin_left = 16
		row_style.content_margin_right = 16
		row_style.content_margin_top = 8
		row_style.content_margin_bottom = 8
		row_panel.add_theme_stylebox_override("panel", row_style)

		var hbox := HBoxContainer.new()
		hbox.mouse_filter = Control.MOUSE_FILTER_IGNORE
		hbox.add_theme_constant_override("separation", 16)
		row_panel.add_child(hbox)

		var rank_col: Color = rank_colors[mini(i, rank_colors.size() - 1)]
		var rank_lbl := Label.new()
		rank_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
		rank_lbl.custom_minimum_size = Vector2(46.0, 0.0)
		rank_lbl.text = "#%d" % (i + 1)
		_style_label(rank_lbl, 22, rank_col, 5)
		hbox.add_child(rank_lbl)

		var name_lbl := Label.new()
		name_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
		name_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		name_lbl.text = initials
		_style_label(name_lbl, 24, Color(0.98, 0.96, 0.88), 5)
		hbox.add_child(name_lbl)

		var pts_lbl := Label.new()
		pts_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
		pts_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		pts_lbl.text = score_text
		_style_label(pts_lbl, 24, Color(1.0, 0.88, 0.44) if i == 0 else Color(0.84, 0.95, 0.86), 5)
		hbox.add_child(pts_lbl)

		_entries_vbox.add_child(row_panel)


func _apply_styles() -> void:
	var base_font := get_theme_default_font()
	if base_font == null:
		base_font = ThemeDB.fallback_font
	var menu_font := FontVariation.new()
	menu_font.base_font = base_font
	menu_font.variation_embolden = 0.48

	var main_items: Array[Button] = [
		_new_game_button,
		_keyboards_button,
		_settings_button,
		_top5_button,
		_quit_game_button,
	]
	for btn in main_items:
		_menu_base_texts[btn] = btn.text
		_style_frameless_menu_item(btn, menu_font)

	_style_card(_controls_card, 30, 20)
	_style_card(_top5_card)
	_style_card(_settings_card, 32, 24)
	_style_card(_loading_card, 32, 24)
	_style_label(_controls_title, 30, Color(1.0, 0.88, 0.38), 7)
	_style_label(_controls_heading, 20, Color(1.0, 0.84, 0.34), 5)
	_style_label(_top5_title, 32, Color(1.0, 0.88, 0.38), 7)
	_style_label(_top5_subtitle, 14, Color(0.76, 0.83, 0.90), 4)
	_style_label(_settings_title, 32, Color(1.0, 0.88, 0.38), 7)
	_style_label(_sens_label, 18, Color(0.92, 0.95, 0.98), 4)
	_style_label(_sens_value, 18, Color(1.0, 0.86, 0.38), 5)
	_style_label(_vol_label, 18, Color(0.92, 0.95, 0.98), 4)
	_style_label(_vol_value, 18, Color(1.0, 0.86, 0.38), 5)
	_style_slider(_sens_slider)
	_style_slider(_vol_slider)
	_style_label(_loading_title, 30, Color(1.0, 0.88, 0.38), 7)
	_style_label(_loading_status, 15, Color(0.82, 0.88, 0.94), 4)
	_style_progress_bar(_loading_bar)

	for child in _rules_vbox.get_children():
		if child is Label:
			_style_label(child as Label, 15, Color(0.90, 0.94, 0.98), 4)

	for child in _controls_grid.get_children():
		if child is Label:
			var lbl := child as Label
			if lbl.name.begins_with("Key"):
				_style_label(lbl, 18, Color(1.0, 0.84, 0.34), 5)
			else:
				_style_label(lbl, 18, Color(0.94, 0.96, 0.98), 4)

	_style_back_button(_controls_back_button)
	_style_back_button(_top5_back_button)
	_style_back_button(_reset_settings_button)
	_style_back_button(_settings_back_button)


func _style_frameless_menu_item(btn: Button, menu_font: Font) -> void:
	btn.flat = true
	btn.alignment = HORIZONTAL_ALIGNMENT_CENTER
	btn.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	btn.add_theme_font_override("font", menu_font)
	btn.add_theme_font_size_override("font_size", 27)
	btn.add_theme_color_override("font_color", Color.html("#f7f9fc"))
	btn.add_theme_color_override("font_hover_color", Color.html("#ffd25a"))
	btn.add_theme_color_override("font_focus_color", Color.html("#ffd25a"))
	btn.add_theme_color_override("font_pressed_color", Color.html("#ffe699"))
	btn.add_theme_color_override("font_hover_pressed_color", Color.html("#ffe699"))
	btn.add_theme_constant_override("outline_size", 6)
	btn.add_theme_color_override("font_outline_color", Color.html("#11161d"))

	var empty := StyleBoxEmpty.new()
	btn.add_theme_stylebox_override("normal", empty)
	btn.add_theme_stylebox_override("hover", empty)
	btn.add_theme_stylebox_override("focus", empty)
	btn.add_theme_stylebox_override("pressed", empty)
	btn.add_theme_stylebox_override("disabled", empty)


func _style_card(card: PanelContainer, margin_x: int = 32, margin_y: int = 26) -> void:
	var card_style := StyleBoxFlat.new()
	card_style.bg_color = Color(0.06, 0.09, 0.14, 0.95)
	card_style.border_color = Color(0.96, 0.72, 0.24, 0.88)
	card_style.set_border_width_all(2)
	card_style.set_corner_radius_all(14)
	card_style.content_margin_left = margin_x
	card_style.content_margin_right = margin_x
	card_style.content_margin_top = margin_y
	card_style.content_margin_bottom = margin_y
	card.add_theme_stylebox_override("panel", card_style)


func _style_progress_bar(bar: ProgressBar) -> void:
	var bg := StyleBoxFlat.new()
	bg.bg_color = Color(0.03, 0.05, 0.09, 0.95)
	bg.border_color = Color(0.96, 0.72, 0.24, 0.45)
	bg.set_border_width_all(1)
	bg.set_corner_radius_all(7)
	var fill := StyleBoxFlat.new()
	fill.bg_color = Color(0.98, 0.78, 0.28, 1.0)
	fill.set_corner_radius_all(6)
	bar.add_theme_stylebox_override("background", bg)
	bar.add_theme_stylebox_override("fill", fill)


func _style_slider(slider: HSlider) -> void:
	slider.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	slider.focus_mode = Control.FOCUS_ALL
	var track := StyleBoxFlat.new()
	track.bg_color = Color(0.03, 0.05, 0.09, 0.95)
	track.border_color = Color(0.96, 0.72, 0.24, 0.40)
	track.set_border_width_all(1)
	track.set_corner_radius_all(5)
	track.content_margin_top = 4
	track.content_margin_bottom = 4

	var fill := StyleBoxFlat.new()
	fill.bg_color = Color(0.96, 0.74, 0.24, 0.95)
	fill.set_corner_radius_all(5)

	var fill_hi := fill.duplicate() as StyleBoxFlat
	fill_hi.bg_color = Color(1.0, 0.86, 0.42, 1.0)

	slider.add_theme_stylebox_override("slider", track)
	slider.add_theme_stylebox_override("grabber_area", fill)
	slider.add_theme_stylebox_override("grabber_area_highlight", fill_hi)


func _style_label(label: Label, font_size: int, color: Color, outline: int) -> void:
	label.add_theme_font_size_override("font_size", font_size)
	label.add_theme_color_override("font_color", color)
	label.add_theme_constant_override("outline_size", outline)
	label.add_theme_color_override("font_outline_color", Color(0.02, 0.03, 0.05, 0.94))


func _style_back_button(btn: Button) -> void:
	btn.add_theme_font_size_override("font_size", 20)
	btn.add_theme_color_override("font_color", Color(0.98, 0.97, 0.92))
	btn.add_theme_color_override("font_hover_color", Color(1.0, 0.92, 0.56))
	btn.add_theme_color_override("font_focus_color", Color(1.0, 0.92, 0.56))
	btn.add_theme_color_override("font_pressed_color", Color(1.0, 0.98, 0.86))
	btn.add_theme_constant_override("outline_size", 5)
	btn.add_theme_color_override("font_outline_color", Color(0.02, 0.03, 0.05, 0.95))
	btn.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND

	var normal := StyleBoxFlat.new()
	normal.bg_color = Color(0.08, 0.12, 0.18, 0.88)
	normal.border_color = Color(0.94, 0.72, 0.26, 0.85)
	normal.set_border_width_all(2)
	normal.set_corner_radius_all(10)

	var hover := normal.duplicate() as StyleBoxFlat
	hover.bg_color = Color(0.24, 0.18, 0.07, 0.94)
	hover.border_color = Color(1.0, 0.82, 0.34, 1.0)

	var pressed := normal.duplicate() as StyleBoxFlat
	pressed.bg_color = Color(0.18, 0.13, 0.04, 0.96)

	btn.add_theme_stylebox_override("normal", normal)
	btn.add_theme_stylebox_override("hover", hover)
	btn.add_theme_stylebox_override("focus", hover)
	btn.add_theme_stylebox_override("pressed", pressed)


func _play_hover() -> void:
	if _ui_player == null or _hover_stream == null:
		return
	_ui_player.stream = _hover_stream
	_ui_player.volume_db = -14.0
	_ui_player.pitch_scale = randf_range(0.97, 1.04)
	_ui_player.play()


func _play_click() -> void:
	if _ui_player == null or _click_stream == null:
		return
	_ui_player.stream = _click_stream
	_ui_player.volume_db = -9.0
	_ui_player.pitch_scale = randf_range(0.98, 1.02)
	_ui_player.play()


func _synth_hover() -> AudioStreamWAV:
	var dur := 0.045
	var count := int(dur * _MIX_RATE)
	var samples := PackedFloat32Array()
	samples.resize(count)
	for i in count:
		var t := float(i) / _MIX_RATE
		var env := minf(t / 0.002, 1.0) * exp(-t * 95.0) * clampf((dur - t) / 0.008, 0.0, 1.0)
		samples[i] = clampf((sin(TAU * 920.0 * t) + 0.35 * sin(TAU * 1380.0 * t)) * env * 0.55, -1.0, 1.0)
	return _make_wav(samples)


func _synth_click() -> AudioStreamWAV:
	var dur := 0.085
	var count := int(dur * _MIX_RATE)
	var samples := PackedFloat32Array()
	samples.resize(count)
	for i in count:
		var t := float(i) / _MIX_RATE
		var freq := lerpf(640.0, 960.0, clampf(t / 0.03, 0.0, 1.0))
		var wave := sin(TAU * freq * t) + 0.25 * sin(TAU * freq * 2.0 * t)
		var env := minf(t / 0.002, 1.0) * exp(-t * 42.0) * clampf((dur - t) / 0.012, 0.0, 1.0)
		samples[i] = clampf(wave * env * 0.62, -1.0, 1.0)
	return _make_wav(samples)


func _make_wav(samples: PackedFloat32Array) -> AudioStreamWAV:
	var bytes := PackedByteArray()
	bytes.resize(samples.size() * 2)
	for i in samples.size():
		bytes.encode_s16(i * 2, clampi(roundi(clampf(samples[i], -1.0, 1.0) * 32767.0), -32768, 32767))
	var wav := AudioStreamWAV.new()
	wav.format = AudioStreamWAV.FORMAT_16_BITS
	wav.mix_rate = _MIX_RATE
	wav.stereo = false
	wav.data = bytes
	return wav
