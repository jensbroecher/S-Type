class_name TitleMenu
extends CanvasLayer

## Front-end overlay: neon title screen with Start / Options / Quit, and an
## options panel for render resolution, fullscreen, anti-aliasing and volume.
## Settings are applied immediately and saved to user://settings.cfg.

signal game_started

## Set before reloading the scene so the next load jumps straight into play.
static var auto_start_next: bool = false

const CYAN := Color(0.22, 0.86, 1.0)
const CYAN_DIM := Color(0.56, 0.80, 0.95)
const AMBER := Color(1.0, 0.84, 0.42)
const TEXT := Color(0.88, 0.96, 1.0)
const PANEL_BG := Color(0.018, 0.032, 0.075, 0.94)

var _showing_title: bool = false

var _root: Control
var _title_view: CenterContainer
var _options_view: CenterContainer
var _hint_label: Label

var _start_button: Button
var _options_button: Button
var _quit_button: Button
var _back_button: Button

var _resolution_option: OptionButton
var _fullscreen_button: Button
var _aa_option: OptionButton
var _volume_slider: HSlider
var _volume_value: Label


func _ready() -> void:
	layer = 7
	GameSettings.load_if_needed()
	_build_ui()
	GameSettings.apply_all(get_viewport())

	if TitleMenu.auto_start_next:
		TitleMenu.auto_start_next = false
		_showing_title = false
		_root.visible = false
		_set_hud_visible(true)
		call_deferred("_emit_started_deferred")
	else:
		_show_title_initial()


func is_showing_title() -> bool:
	return _showing_title


func _emit_started_deferred() -> void:
	game_started.emit()


func _set_hud_visible(show_hud: bool) -> void:
	var hud := get_parent().get_node_or_null("HUD") if get_parent() else null
	if hud != null:
		hud.set("visible", show_hud)


# ---------------------------------------------------------------------------
# UI construction
# ---------------------------------------------------------------------------

func _build_ui() -> void:
	_root = Control.new()
	_root.name = "MenuRoot"
	_root.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(_root)
	_root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

	var backdrop := ColorRect.new()
	backdrop.name = "Backdrop"
	backdrop.color = Color(0.006, 0.012, 0.032, 0.66)
	backdrop.mouse_filter = Control.MOUSE_FILTER_STOP
	_root.add_child(backdrop)
	backdrop.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

	_build_title_view()
	_build_options_view()

	_hint_label = _make_label("WASD / ARROWS  MOVE      E / F  IN / OUT      SPACE  FIRE      Q  MISSILES", 14, Color(0.62, 0.78, 0.92, 0.92), 4)
	_hint_label.name = "ControlsHint"
	_hint_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_root.add_child(_hint_label)
	_hint_label.anchor_left = 0.0
	_hint_label.anchor_right = 1.0
	_hint_label.anchor_top = 1.0
	_hint_label.anchor_bottom = 1.0
	_hint_label.offset_left = 0.0
	_hint_label.offset_right = 0.0
	_hint_label.offset_top = -54.0
	_hint_label.offset_bottom = -26.0


func _build_title_view() -> void:
	_title_view = CenterContainer.new()
	_title_view.name = "TitleView"
	_root.add_child(_title_view)
	_title_view.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

	var col := VBoxContainer.new()
	col.alignment = BoxContainer.ALIGNMENT_CENTER
	col.add_theme_constant_override("separation", 8)
	_title_view.add_child(col)

	var title := _make_label("S-TYPE", 112, Color(0.94, 0.99, 1.0), 10)
	title.name = "TitleLabel"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.label_settings.shadow_color = Color(1.0, 0.2, 0.55, 0.80)
	title.label_settings.shadow_size = 14
	title.label_settings.shadow_offset = Vector2(5.0, 6.0)
	col.add_child(title)

	var tagline := _make_label("N E O N   C I T Y   I N T E R C E P T O R", 16, CYAN, 4)
	tagline.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	col.add_child(tagline)

	var rule := ColorRect.new()
	rule.custom_minimum_size = Vector2(380.0, 2.0)
	rule.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	rule.color = Color(0.22, 0.86, 1.0, 0.55)
	rule.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var rule_wrap := CenterContainer.new()
	rule_wrap.add_child(rule)
	col.add_child(rule_wrap)

	var spacer := Control.new()
	spacer.custom_minimum_size = Vector2(0.0, 26.0)
	col.add_child(spacer)

	var button_center := CenterContainer.new()
	col.add_child(button_center)
	var buttons := VBoxContainer.new()
	buttons.add_theme_constant_override("separation", 12)
	button_center.add_child(buttons)

	_start_button = _make_button("START", Vector2(310.0, 56.0), 23)
	_start_button.pressed.connect(_on_start_pressed)
	buttons.add_child(_start_button)

	_options_button = _make_button("OPTIONS", Vector2(310.0, 56.0), 23)
	_options_button.pressed.connect(_on_options_pressed)
	buttons.add_child(_options_button)

	_quit_button = _make_button("QUIT", Vector2(310.0, 56.0), 23)
	_quit_button.pressed.connect(_on_quit_pressed)
	buttons.add_child(_quit_button)


func _build_options_view() -> void:
	_options_view = CenterContainer.new()
	_options_view.name = "OptionsView"
	_options_view.visible = false
	_root.add_child(_options_view)
	_options_view.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

	var panel := PanelContainer.new()
	panel.add_theme_stylebox_override("panel", _panel_box())
	_options_view.add_child(panel)

	var col := VBoxContainer.new()
	col.custom_minimum_size = Vector2(580.0, 0.0)
	col.add_theme_constant_override("separation", 18)
	panel.add_child(col)

	var heading := _make_label("OPTIONS", 36, CYAN, 6)
	heading.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	heading.label_settings.shadow_color = Color(1.0, 0.2, 0.55, 0.55)
	heading.label_settings.shadow_size = 8
	col.add_child(heading)

	var rule := ColorRect.new()
	rule.custom_minimum_size = Vector2(0.0, 2.0)
	rule.color = Color(0.22, 0.86, 1.0, 0.45)
	rule.mouse_filter = Control.MOUSE_FILTER_IGNORE
	col.add_child(rule)

	var grid := GridContainer.new()
	grid.columns = 2
	grid.add_theme_constant_override("h_separation", 24)
	grid.add_theme_constant_override("v_separation", 14)
	col.add_child(grid)

	# Render resolution
	_resolution_option = OptionButton.new()
	for i in range(GameSettings.RESOLUTIONS.size()):
		_resolution_option.add_item(GameSettings.resolution_label(i))
	_resolution_option.selected = GameSettings.resolution_index
	_style_dropdown(_resolution_option)
	_resolution_option.item_selected.connect(_on_resolution_selected)
	_add_option_row(grid, "RENDER RESOLUTION", _resolution_option)

	# Display mode
	_fullscreen_button = _make_button("", Vector2(132.0, 42.0), 17)
	_fullscreen_button.toggle_mode = true
	_fullscreen_button.button_pressed = GameSettings.fullscreen
	_fullscreen_button.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN

	_update_fullscreen_label()
	_fullscreen_button.toggled.connect(_on_fullscreen_toggled)
	_add_option_row(grid, "FULLSCREEN", _fullscreen_button)

	# Anti-aliasing
	_aa_option = OptionButton.new()
	for label in GameSettings.AA_LABELS:
		_aa_option.add_item(label)
	_aa_option.selected = GameSettings.aa_index
	_style_dropdown(_aa_option)
	_aa_option.item_selected.connect(_on_aa_selected)
	_add_option_row(grid, "ANTI-ALIASING", _aa_option)

	# Master volume
	var vol_box := HBoxContainer.new()
	vol_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	vol_box.add_theme_constant_override("separation", 12)
	_volume_slider = HSlider.new()
	_volume_slider.min_value = 0.0
	_volume_slider.max_value = 100.0
	_volume_slider.step = 1.0
	_volume_slider.value = round(GameSettings.master_volume * 100.0)
	_volume_slider.custom_minimum_size = Vector2(180.0, 28.0)
	_volume_slider.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_volume_slider.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_style_slider(_volume_slider)
	_volume_slider.value_changed.connect(_on_volume_changed)
	vol_box.add_child(_volume_slider)
	_volume_value = _make_label("%d%%" % int(_volume_slider.value), 17, TEXT, 3)
	_volume_value.custom_minimum_size = Vector2(56.0, 0.0)
	_volume_value.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	vol_box.add_child(_volume_value)
	_add_option_row(grid, "MASTER VOLUME", vol_box)

	var spacer := Control.new()
	spacer.custom_minimum_size = Vector2(0.0, 6.0)
	col.add_child(spacer)

	var back_center := CenterContainer.new()
	col.add_child(back_center)
	_back_button = _make_button("BACK", Vector2(230.0, 48.0), 20)
	_back_button.pressed.connect(_show_title)
	back_center.add_child(_back_button)


func _add_option_row(grid: GridContainer, caption: String, control: Control) -> void:
	var label := _make_label(caption, 17, CYAN_DIM, 4)
	label.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	label.custom_minimum_size = Vector2(190.0, 0.0)
	grid.add_child(label)
	grid.add_child(control)


func _make_label(text: String, font_size: int, color: Color, outline: int = 4) -> Label:
	var label := Label.new()
	label.text = text
	var settings := LabelSettings.new()
	settings.font_size = font_size
	settings.font_color = color
	settings.outline_size = outline
	settings.outline_color = Color(0.006, 0.018, 0.048, 0.95)
	settings.shadow_size = 4
	settings.shadow_color = Color(0.0, 0.0, 0.0, 0.45)
	settings.shadow_offset = Vector2(0.0, 2.0)
	label.label_settings = settings
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return label


func _button_box(bg: Color, border: Color, border_w: int = 2, glow: float = 0.0) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = bg
	sb.border_color = border
	sb.set_border_width_all(border_w)
	sb.set_corner_radius_all(8)
	sb.content_margin_left = 18.0
	sb.content_margin_right = 18.0
	sb.content_margin_top = 8.0
	sb.content_margin_bottom = 8.0
	if glow > 0.0:
		sb.shadow_color = Color(0.15, 0.75, 1.0, glow)
		sb.shadow_size = 8
	return sb


func _panel_box() -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = PANEL_BG
	sb.border_color = Color(0.24, 0.76, 1.0, 0.55)
	sb.set_border_width_all(2)
	sb.set_corner_radius_all(14)
	sb.content_margin_left = 36.0
	sb.content_margin_right = 36.0
	sb.content_margin_top = 30.0
	sb.content_margin_bottom = 30.0
	sb.shadow_color = Color(0.0, 0.42, 0.9, 0.24)
	sb.shadow_size = 20
	return sb


func _make_button(text: String, min_size: Vector2, font_size: int) -> Button:
	var b := Button.new()
	b.text = text
	b.custom_minimum_size = min_size
	b.focus_mode = Control.FOCUS_ALL
	b.add_theme_font_size_override("font_size", font_size)
	b.add_theme_color_override("font_color", Color(0.82, 0.94, 1.0))
	b.add_theme_color_override("font_hover_color", Color(1.0, 1.0, 1.0))
	b.add_theme_color_override("font_focus_color", Color(1.0, 1.0, 1.0))
	b.add_theme_color_override("font_pressed_color", AMBER)
	b.add_theme_color_override("font_hover_pressed_color", AMBER)
	b.add_theme_stylebox_override("normal", _button_box(Color(0.03, 0.07, 0.15, 0.88), Color(0.22, 0.72, 1.0, 0.55)))
	b.add_theme_stylebox_override("hover", _button_box(Color(0.06, 0.17, 0.30, 0.96), Color(0.30, 0.90, 1.0, 0.95), 2, 0.22))
	b.add_theme_stylebox_override("pressed", _button_box(Color(0.9, 0.62, 0.2, 0.16), Color(1.0, 0.84, 0.42, 0.95), 2, 0.22))
	b.add_theme_stylebox_override("hover_pressed", _button_box(Color(0.9, 0.62, 0.2, 0.22), Color(1.0, 0.84, 0.42, 0.95), 2, 0.26))
	b.add_theme_stylebox_override("focus", _button_box(Color(0, 0, 0, 0), Color(0.55, 0.95, 1.0, 0.95), 2, 0.24))
	return b


func _style_dropdown(opt: OptionButton) -> void:
	opt.focus_mode = Control.FOCUS_ALL
	opt.custom_minimum_size = Vector2(250.0, 42.0)
	opt.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	opt.add_theme_font_size_override("font_size", 17)
	opt.add_theme_color_override("font_color", Color(0.82, 0.94, 1.0))
	opt.add_theme_color_override("font_hover_color", Color(1.0, 1.0, 1.0))
	opt.add_theme_color_override("font_focus_color", Color(1.0, 1.0, 1.0))
	opt.add_theme_color_override("font_pressed_color", AMBER)
	opt.add_theme_color_override("font_hover_pressed_color", AMBER)
	opt.add_theme_stylebox_override("normal", _button_box(Color(0.03, 0.07, 0.15, 0.88), Color(0.22, 0.72, 1.0, 0.55)))
	opt.add_theme_stylebox_override("hover", _button_box(Color(0.06, 0.17, 0.30, 0.96), Color(0.30, 0.90, 1.0, 0.95), 2, 0.22))
	opt.add_theme_stylebox_override("pressed", _button_box(Color(0.06, 0.17, 0.30, 0.98), Color(0.30, 0.90, 1.0, 0.95)))
	opt.add_theme_stylebox_override("focus", _button_box(Color(0, 0, 0, 0), Color(0.55, 0.95, 1.0, 0.95), 2, 0.24))
	var popup: PopupMenu = opt.get_popup()
	popup.add_theme_font_size_override("font_size", 17)
	popup.add_theme_color_override("font_color", Color(0.82, 0.94, 1.0))
	popup.add_theme_color_override("font_hover_color", Color(1.0, 1.0, 1.0))
	popup.add_theme_stylebox_override("panel", _panel_box())


func _style_slider(slider: HSlider) -> void:
	var track := StyleBoxFlat.new()
	track.bg_color = Color(0.03, 0.07, 0.15, 0.95)
	track.border_color = Color(0.22, 0.72, 1.0, 0.5)
	track.set_border_width_all(1)
	track.set_corner_radius_all(5)
	track.content_margin_top = 5.0
	track.content_margin_bottom = 5.0
	slider.add_theme_stylebox_override("slider", track)

	var fill := StyleBoxFlat.new()
	fill.bg_color = Color(0.20, 0.82, 1.0, 0.95)
	fill.set_corner_radius_all(5)
	fill.content_margin_top = 5.0
	fill.content_margin_bottom = 5.0
	slider.add_theme_stylebox_override("grabber_area", fill)

	var fill_hi := fill.duplicate() as StyleBoxFlat
	fill_hi.bg_color = Color(0.36, 0.92, 1.0, 1.0)
	slider.add_theme_stylebox_override("grabber_area_highlight", fill_hi)


# ---------------------------------------------------------------------------
# View switching
# ---------------------------------------------------------------------------

func _show_title_initial() -> void:
	_showing_title = true
	_root.visible = true
	_title_view.visible = true
	_options_view.visible = false
	_hint_label.visible = true
	_set_hud_visible(false)
	_start_button.call_deferred("grab_focus")


func _show_title() -> void:
	_options_view.visible = false
	_title_view.visible = true
	_hint_label.visible = true
	_start_button.grab_focus()


func _on_options_pressed() -> void:
	_title_view.visible = false
	_hint_label.visible = false
	_options_view.visible = true
	_back_button.call_deferred("grab_focus")


func _on_start_pressed() -> void:
	if not _showing_title:
		return
	_showing_title = false
	_root.visible = false
	_set_hud_visible(true)
	game_started.emit()


func _on_quit_pressed() -> void:
	get_tree().quit()


func _unhandled_input(event: InputEvent) -> void:
	if not _showing_title:
		return
	if event.is_action_pressed("ui_cancel") and _options_view.visible:
		get_viewport().set_input_as_handled()
		_show_title()


# ---------------------------------------------------------------------------
# Option handlers (apply immediately + persist)
# ---------------------------------------------------------------------------

func _on_resolution_selected(index: int) -> void:
	GameSettings.resolution_index = clampi(index, 0, GameSettings.RESOLUTIONS.size() - 1)
	GameSettings.save()
	GameSettings.apply_video(get_viewport())


func _update_fullscreen_label() -> void:
	_fullscreen_button.text = "ON" if _fullscreen_button.button_pressed else "OFF"


func _on_fullscreen_toggled(pressed: bool) -> void:
	GameSettings.fullscreen = pressed
	_update_fullscreen_label()
	GameSettings.save()
	GameSettings.apply_video(get_viewport())
	if _showing_title and _options_view.visible:
		_back_button.call_deferred("grab_focus")


func _on_aa_selected(index: int) -> void:
	GameSettings.aa_index = clampi(index, 0, GameSettings.AA_MODES.size() - 1)
	GameSettings.save()
	GameSettings.apply_video(get_viewport())


func _on_volume_changed(value: float) -> void:
	GameSettings.master_volume = clampf(value / 100.0, 0.0, 1.0)
	_volume_value.text = "%d%%" % int(round(value))
	GameSettings.apply_audio()
	GameSettings.save()
