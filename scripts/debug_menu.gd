extends CanvasLayer

## In-game debug menu (F9). Pauses the game and offers jumps straight to the
## boss fight / top-down phase / final boss, plus a few test helpers (heal,
## god mode, defeat current boss, restart). Created by main.gd at runtime so
## no scene editing is needed; jumps delegate to debug_* methods on main.gd.

const PANEL_BG := Color(0.018, 0.032, 0.075, 0.96)
const CYAN := Color(0.22, 0.86, 1.0)
const AMBER := Color(1.0, 0.84, 0.42)
const TEXT := Color(0.88, 0.96, 1.0)

var _main: Node = null
var _panel: PanelContainer = null
var _center: CenterContainer = null
var _dim: ColorRect = null
var _status: Label = null
var _god_button: Button = null
var _open: bool = false


func _ready() -> void:
	layer = 20
	process_mode = Node.PROCESS_MODE_ALWAYS
	_main = get_parent()
	_build_ui()
	_panel.visible = false
	_center.visible = false
	_dim.visible = false


func _build_ui() -> void:
	_dim = ColorRect.new()
	_dim.name = "DebugDim"
	_dim.color = Color(0.0, 0.0, 0.0, 0.55)
	_dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_dim.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(_dim)

	var center := CenterContainer.new()
	center.name = "DebugCenter"
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(center)
	_center = center

	_panel = PanelContainer.new()
	_panel.name = "DebugPanel"
	var style := StyleBoxFlat.new()
	style.bg_color = PANEL_BG
	style.border_color = Color(1.0, 0.84, 0.42, 0.7)
	style.set_border_width_all(2)
	style.set_corner_radius_all(10)
	style.content_margin_left = 28.0
	style.content_margin_right = 28.0
	style.content_margin_top = 22.0
	style.content_margin_bottom = 22.0
	_panel.add_theme_stylebox_override("panel", style)
	center.add_child(_panel)

	var col := VBoxContainer.new()
	col.custom_minimum_size = Vector2(420.0, 0.0)
	col.add_theme_constant_override("separation", 12)
	_panel.add_child(col)

	var heading := _make_label("DEBUG MENU  (F9 / F1 / `)", 26, AMBER)
	heading.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	col.add_child(heading)

	_status = _make_label("", 15, CYAN)
	_status.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	col.add_child(_status)

	col.add_child(_make_button("JUMP: DREADNOUGHT BOSS", func() -> void: _jump("debug_jump_to_boss")))
	col.add_child(_make_button("JUMP: TOP-DOWN PATROL", func() -> void: _jump("debug_jump_to_top_down")))
	col.add_child(_make_button("JUMP: FINAL BOSS", func() -> void: _jump("debug_jump_to_final_boss")))
	col.add_child(_make_button("HEAL SHIP", func() -> void: _call_main("debug_heal_player")))
	_god_button = _make_button("GOD MODE: OFF", func() -> void: _toggle_god_mode())
	col.add_child(_god_button)
	col.add_child(_make_button("DEFEAT CURRENT BOSS", func() -> void: _call_main("debug_defeat_current_boss")))
	col.add_child(_make_button("RESTART STAGE", func() -> void: _restart()))
	col.add_child(_make_button("CLOSE (F9)", func() -> void: _close()))


func _make_label(text: String, font_size: int, color: Color) -> Label:
	var label := Label.new()
	label.text = text
	var settings := LabelSettings.new()
	settings.font_size = font_size
	settings.font_color = color
	settings.outline_size = 3
	settings.outline_color = Color(0.006, 0.018, 0.048, 0.95)
	label.label_settings = settings
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return label


func _make_button(text: String, on_pressed: Callable) -> Button:
	var b := Button.new()
	b.text = text
	b.custom_minimum_size = Vector2(0.0, 44.0)
	b.focus_mode = Control.FOCUS_ALL
	b.add_theme_font_size_override("font_size", 18)
	b.add_theme_color_override("font_color", Color(0.82, 0.94, 1.0))
	b.add_theme_color_override("font_hover_color", Color(1.0, 1.0, 1.0))
	b.add_theme_color_override("font_focus_color", Color(1.0, 1.0, 1.0))
	b.add_theme_color_override("font_pressed_color", AMBER)
	var normal := StyleBoxFlat.new()
	normal.bg_color = Color(0.03, 0.07, 0.15, 0.92)
	normal.border_color = Color(0.22, 0.72, 1.0, 0.55)
	normal.set_border_width_all(2)
	normal.set_corner_radius_all(8)
	normal.content_margin_left = 14.0
	normal.content_margin_right = 14.0
	var hover := normal.duplicate() as StyleBoxFlat
	hover.bg_color = Color(0.06, 0.17, 0.30, 0.96)
	hover.border_color = Color(0.36, 0.92, 1.0, 0.95)
	b.add_theme_stylebox_override("normal", normal)
	b.add_theme_stylebox_override("hover", hover)
	b.add_theme_stylebox_override("pressed", hover)
	b.add_theme_stylebox_override("focus", normal)
	b.pressed.connect(on_pressed)
	return b


func _input(event: InputEvent) -> void:
	var key_event := event as InputEventKey
	if key_event != null and key_event.pressed and not key_event.echo:
		if _is_toggle_key(key_event):
			get_viewport().set_input_as_handled()
			if _open:
				_close()
			else:
				_open_menu()
			return
	if _open and event.is_action_pressed("ui_cancel"):
		get_viewport().set_input_as_handled()
		_close()


## F9 is the main key; F1 and the backquote/tilde key (left of 1) are
## fallbacks for keyboards/laptops or editor setups where F9 never arrives.
func _is_toggle_key(e: InputEventKey) -> bool:
	for k in [KEY_F9, KEY_F1, KEY_QUOTELEFT]:
		if e.physical_keycode == k or e.keycode == k:
			return true
	return false


func _open_menu() -> void:
	_open = true
	_refresh_status()
	_refresh_god_button()
	_dim.visible = true
	_center.visible = true
	_panel.visible = true
	get_tree().paused = true
	var close_btn := _panel.get_child(0).get_child(_panel.get_child(0).get_child_count() - 1) as Button
	if close_btn != null:
		close_btn.call_deferred("grab_focus")


func _close() -> void:
	_open = false
	_panel.visible = false
	_center.visible = false
	_dim.visible = false
	get_tree().paused = false


func _refresh_status() -> void:
	if _main == null:
		_status.text = "no main"
		return
	var phase: int = int(_main.get("_phase"))
	var wave: int = int(_main.get("_wave_index"))
	var score: int = int(_main.get("score"))
	var started: bool = bool(_main.get("_game_started"))
	_status.text = "started=%s  phase=%d  wave=%d  score=%d" % [str(started), phase, wave, score]


func _refresh_god_button() -> void:
	var player: Node = _main.get("player_node") if _main != null else null
	var god: bool = bool(player.get("debug_invulnerable")) if player != null else false
	_god_button.text = "GOD MODE: ON" if god else "GOD MODE: OFF"


func _toggle_god_mode() -> void:
	var player: Node = _main.get("player_node") if _main != null else null
	if player == null:
		return
	player.set("debug_invulnerable", not bool(player.get("debug_invulnerable")))
	_refresh_god_button()


func _call_main(method: StringName) -> void:
	# Same reason as _jump: never run game logic while paused. Deferred so a
	# slow/erroring jump can't leave the tree paused in the input callback.
	get_tree().paused = false
	if _main != null and _main.has_method(method):
		_main.call_deferred(method)
	_refresh_status()


func _jump(method: StringName) -> void:
	# Unpause FIRST: the jump spawns nodes/builds meshes, which is unsafe (and
	# can error) while the tree is paused. The menu closes right after anyway.
	get_tree().paused = false
	if _main != null and _main.has_method(method):
		_main.call_deferred(method)
	_close()


func _restart() -> void:
	TitleMenu.auto_start_next = true
	get_tree().paused = false
	get_tree().reload_current_scene()
