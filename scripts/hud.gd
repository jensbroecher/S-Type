extends CanvasLayer

@export var player_path: NodePath = NodePath("../Player")

const BAR_WIDTH := 300.0
const BAR_HEIGHT := 18.0

const SCORE_COLOR := Color(1.0, 0.84, 0.42)
const SHIELD_HIGH := Color(0.16, 0.82, 1.0, 0.95)
const SHIELD_LOW := Color(1.0, 0.28, 0.24, 0.95)

var _player: Node = null
var _main: Node = null

var _shield_bar: ProgressBar
var _shield_fill: StyleBoxFlat
var _shield_track: StyleBoxFlat
var _shield_value: Label
var _score_label: Label

var _game_over_box: VBoxContainer
var _game_over_title: Label
var _game_over_hint: Label
var _game_over: bool = false
var _game_over_time: float = 0.0

var _displayed_shield: float = 100.0
var _displayed_score: float = 0.0
var _last_target_score: int = 0
var _hit_flash: float = 0.0
var _score_bump: float = 0.0


func _ready() -> void:
	layer = 6
	_build_ui()
	_resolve_player()


func _resolve_player() -> void:
	if _player == null or not is_instance_valid(_player):
		_player = get_node_or_null(player_path)
		if _player != null and _player.has_signal("damaged") and not _player.damaged.is_connected(_on_player_damaged):
			_player.damaged.connect(_on_player_damaged)
		if _player != null and _player.has_signal("destroyed") and not _player.destroyed.is_connected(_on_player_destroyed):
			_player.destroyed.connect(_on_player_destroyed)
	if _main == null or not is_instance_valid(_main):
		_main = get_parent()


func _on_player_damaged(_amount: float) -> void:
	_hit_flash = 1.0


func _on_player_destroyed() -> void:
	_game_over = true
	_game_over_time = 0.0
	_game_over_box.visible = true


func _unhandled_input(event: InputEvent) -> void:
	if not _game_over:
		return
	if event.is_action_pressed("restart") or event.is_action_pressed("ui_accept"):
		get_viewport().set_input_as_handled()
		TitleMenu.auto_start_next = true
		get_tree().reload_current_scene()


func _build_ui() -> void:
	var root := Control.new()
	root.name = "HUDRoot"
	root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(root)

	# ---- Shield cluster (top-left) ----
	var shield_box := VBoxContainer.new()
	shield_box.name = "ShieldBox"
	shield_box.position = Vector2(28.0, 22.0)
	shield_box.add_theme_constant_override("separation", 5)
	root.add_child(shield_box)

	var shield_header := HBoxContainer.new()
	shield_header.custom_minimum_size = Vector2(BAR_WIDTH, 20.0)
	shield_header.add_theme_constant_override("separation", 10)
	shield_box.add_child(shield_header)

	var shield_caption := _make_label("SHIELD", 15, Color(0.72, 0.92, 1.0), 4)
	shield_header.add_child(shield_caption)

	_shield_value = _make_label("100%", 15, Color(0.88, 0.97, 1.0), 4)
	_shield_value.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_shield_value.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	shield_header.add_child(_shield_value)

	_shield_bar = ProgressBar.new()
	_shield_bar.name = "ShieldBar"
	_shield_bar.custom_minimum_size = Vector2(BAR_WIDTH, BAR_HEIGHT)
	_shield_bar.min_value = 0.0
	_shield_bar.max_value = 100.0
	_shield_bar.value = 100.0
	_shield_bar.show_percentage = false
	_shield_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE

	_shield_track = StyleBoxFlat.new()
	_shield_track.bg_color = Color(0.025, 0.045, 0.10, 0.80)
	_shield_track.border_color = Color(0.30, 0.72, 1.0, 0.55)
	_shield_track.set_border_width_all(2)
	_shield_track.set_corner_radius_all(7)
	_shield_track.content_margin_left = 3.0
	_shield_track.content_margin_right = 3.0
	_shield_track.content_margin_top = 3.0
	_shield_track.content_margin_bottom = 3.0
	_shield_track.shadow_color = Color(0.0, 0.28, 0.55, 0.30)
	_shield_track.shadow_size = 8

	_shield_fill = StyleBoxFlat.new()
	_shield_fill.bg_color = SHIELD_HIGH
	_shield_fill.set_corner_radius_all(5)

	_shield_bar.add_theme_stylebox_override("background", _shield_track)
	_shield_bar.add_theme_stylebox_override("fill", _shield_fill)
	shield_box.add_child(_shield_bar)

	# ---- Score counter (top-right, compact, no caption) ----
	var score_box := VBoxContainer.new()
	score_box.name = "ScoreBox"
	score_box.anchor_left = 1.0
	score_box.anchor_right = 1.0
	score_box.anchor_top = 0.0
	score_box.anchor_bottom = 0.0
	score_box.offset_left = -228.0
	score_box.offset_right = -28.0
	score_box.offset_top = 24.0
	score_box.offset_bottom = 60.0
	score_box.add_theme_constant_override("separation", 0)
	score_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(score_box)

	_score_label = _make_label("0", 24, SCORE_COLOR, 5)
	_score_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	score_box.add_child(_score_label)

	# ---- Game over banner (top-center, hidden until the ship is lost) ----
	_game_over_box = VBoxContainer.new()
	_game_over_box.name = "GameOverBox"
	_game_over_box.anchor_left = 0.5
	_game_over_box.anchor_right = 0.5
	_game_over_box.anchor_top = 0.0
	_game_over_box.anchor_bottom = 0.0
	_game_over_box.offset_left = -260.0
	_game_over_box.offset_right = 260.0
	_game_over_box.offset_top = 92.0
	_game_over_box.offset_bottom = 190.0
	_game_over_box.add_theme_constant_override("separation", 2)
	_game_over_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_game_over_box.visible = false
	root.add_child(_game_over_box)

	_game_over_title = _make_label("SHIP DESTROYED", 34, Color(1.0, 0.36, 0.26), 6)
	_game_over_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_game_over_box.add_child(_game_over_title)

	_game_over_hint = _make_label("PRESS R TO RESTART", 16, Color(0.72, 0.92, 1.0), 4)
	_game_over_hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_game_over_box.add_child(_game_over_hint)


func _make_label(text: String, font_size: int, color: Color, outline: int) -> Label:
	var label := Label.new()
	label.text = text
	var settings := LabelSettings.new()
	settings.font_size = font_size
	settings.font_color = color
	settings.outline_size = outline
	settings.outline_color = Color(0.008, 0.022, 0.055, 0.94)
	settings.shadow_size = 4
	settings.shadow_color = Color(0.0, 0.0, 0.0, 0.45)
	settings.shadow_offset = Vector2(0.0, 2.0)
	label.label_settings = settings
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return label


func _process(delta: float) -> void:
	if _player == null or not is_instance_valid(_player) or _main == null or not is_instance_valid(_main):
		_resolve_player()

	_update_shield(delta)
	_update_score(delta)
	_update_game_over(delta)


func _update_game_over(delta: float) -> void:
	if not _game_over:
		return
	_game_over_time += delta
	# Title fades in, then gently breathes; hint pulses a little faster.
	var appear: float = clampf(_game_over_time / 0.45, 0.0, 1.0)
	var breath: float = 0.82 + 0.18 * sin(_game_over_time * 3.2)
	if _game_over_title.label_settings != null:
		_game_over_title.label_settings.font_color = Color(1.0, 0.36, 0.26, appear * breath)
	if _game_over_hint.label_settings != null:
		_game_over_hint.label_settings.font_color = Color(0.72, 0.92, 1.0, appear * (0.65 + 0.35 * absf(sin(_game_over_time * 2.6))))


func _update_shield(delta: float) -> void:
	var target_shield: float = 100.0
	var max_shield: float = 100.0
	if _player != null and is_instance_valid(_player):
		var raw: Variant = _player.get("shield")
		var raw_max: Variant = _player.get("max_shield")
		if raw != null:
			target_shield = float(raw)
		if raw_max != null:
			max_shield = maxf(float(raw_max), 1.0)

	# Ease the bar quickly toward the true value so regen reads as a gentle climb.
	_displayed_shield = lerpf(_displayed_shield, target_shield, minf(delta * 9.0, 1.0))
	if absf(_displayed_shield - target_shield) < 0.05:
		_displayed_shield = target_shield

	var ratio: float = clampf(_displayed_shield / max_shield, 0.0, 1.0)
	_shield_bar.max_value = 100.0
	_shield_bar.value = ratio * 100.0
	_shield_value.text = "%d%%" % int(round(ratio * 100.0))

	_hit_flash = maxf(_hit_flash - delta * 4.2, 0.0)
	var base_color: Color = SHIELD_LOW.lerp(SHIELD_HIGH, smoothstep(0.05, 0.55, ratio))
	var fill_color: Color = base_color.lerp(Color(1.0, 1.0, 1.0, 1.0), _hit_flash * 0.85)
	_shield_fill.bg_color = fill_color

	# Low-shield warning pulse on the track border.
	if ratio <= 0.3:
		var pulse: float = 0.5 + 0.5 * sin(Time.get_ticks_msec() * 0.012)
		_shield_track.border_color = Color(0.75, 0.82, 0.95, 0.45).lerp(Color(1.0, 0.25, 0.20, 0.95), pulse)
	else:
		_shield_track.border_color = Color(0.30, 0.72, 1.0, 0.55).lerp(Color(1.0, 1.0, 1.0, 0.95), _hit_flash * 0.7)


func _update_score(delta: float) -> void:
	var target_score: int = 0
	if _main != null and is_instance_valid(_main):
		var raw: Variant = _main.get("score")
		if raw != null:
			target_score = int(raw)

	if target_score > _last_target_score:
		_score_bump = 1.0
	_last_target_score = target_score

	# Roll the displayed number up smoothly toward the real score.
	var diff: float = float(target_score) - _displayed_score
	if absf(diff) > 0.5:
		_displayed_score += diff * minf(delta * 9.0, 1.0)
	else:
		_displayed_score = float(target_score)
	_score_label.text = str(int(round(_displayed_score)))

	_score_bump = maxf(_score_bump - delta * 3.2, 0.0)
	if _score_label.label_settings != null:
		_score_label.label_settings.font_color = SCORE_COLOR.lerp(Color(1.0, 1.0, 1.0, 1.0), _score_bump * 0.85)
