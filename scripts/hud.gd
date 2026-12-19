extends CanvasLayer

@export var player_path: NodePath = NodePath("../Player")

const BAR_WIDTH := 300.0
const BAR_HEIGHT := 18.0

const SCORE_COLOR := Color(1.0, 0.84, 0.42)
const SHIELD_HIGH := Color(0.16, 0.82, 1.0, 0.95)
const SHIELD_LOW := Color(1.0, 0.28, 0.24, 0.95)

const BOSS_BAR_WIDTH := 440.0
const BOSS_BAR_HEIGHT := 16.0
const BOSS_FILL_P1 := Color(1.0, 0.20, 0.58, 0.95)
const BOSS_FILL_P2 := Color(1.0, 0.52, 0.18, 0.95)
const BOSS_PIP_ALIVE := Color(0.22, 0.86, 1.0, 1.0)
const BOSS_PIP_DEAD := Color(0.16, 0.18, 0.26, 0.9)

var _player: Node = null
var _main: Node = null

var _boss: Node = null
var _boss_box: VBoxContainer
var _boss_name_label: Label
var _boss_bar: ProgressBar
var _boss_fill: StyleBoxFlat
var _boss_track: StyleBoxFlat
var _boss_phase_label: Label
var _boss_pips: Array[ColorRect] = []
var _boss_visible: bool = false
var _displayed_boss_ratio: float = 1.0
var _last_boss_hp: int = -1
var _boss_hit_flash: float = 0.0

var _shield_bar: ProgressBar
var _shield_fill: StyleBoxFlat
var _shield_track: StyleBoxFlat
var _shield_value: Label
var _score_label: Label

var _game_over_box: VBoxContainer
var _game_over_title: Label
var _game_over_hint: Label
var _game_over: bool = false

## Stage-clear banner (shown when the final boss is defeated).
var _clear_box: VBoxContainer
var _clear_title: Label
var _clear_hint: Label
var _clear_time: float = -1.0

## Phase banner (shown briefly when the game flips to top-down).
var _phase_banner: Label
var _phase_banner_time: float = -1.0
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
	if _main != null and is_instance_valid(_main):
		if _main.has_signal("phase_changed") and not _main.phase_changed.is_connected(_on_phase_changed):
			_main.phase_changed.connect(_on_phase_changed)
		if _main.has_signal("stage_cleared") and not _main.stage_cleared.is_connected(_on_stage_cleared):
			_main.stage_cleared.connect(_on_stage_cleared)


func _on_phase_changed(phase: int) -> void:
	if phase == 2:
		_phase_banner.visible = true
		_phase_banner_time = 0.0


func _on_stage_cleared() -> void:
	_clear_time = 0.0
	_clear_box.visible = true


func _on_player_damaged(_amount: float) -> void:
	_hit_flash = 1.0


func _on_player_destroyed() -> void:
	_game_over = true
	_game_over_time = 0.0
	_game_over_box.visible = true


func _unhandled_input(event: InputEvent) -> void:
	if not _game_over and _clear_time < 0.0:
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

	# ---- Boss bar (top-center, hidden until the dreadnought arrives) ----
	_boss_box = VBoxContainer.new()
	_boss_box.name = "BossBox"
	_boss_box.anchor_left = 0.5
	_boss_box.anchor_right = 0.5
	_boss_box.anchor_top = 0.0
	_boss_box.anchor_bottom = 0.0
	_boss_box.offset_left = -BOSS_BAR_WIDTH * 0.5
	_boss_box.offset_right = BOSS_BAR_WIDTH * 0.5
	_boss_box.offset_top = 20.0
	_boss_box.offset_bottom = 74.0
	_boss_box.add_theme_constant_override("separation", 4)
	_boss_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_boss_box.visible = false
	root.add_child(_boss_box)

	var boss_header := HBoxContainer.new()
	boss_header.custom_minimum_size = Vector2(BOSS_BAR_WIDTH, 20.0)
	boss_header.add_theme_constant_override("separation", 8)
	boss_header.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_boss_box.add_child(boss_header)

	_boss_name_label = _make_label("DREADNOUGHT", 15, Color(1.0, 0.86, 0.90), 4)
	boss_header.add_child(_boss_name_label)

	var header_spacer := Control.new()
	header_spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	header_spacer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	boss_header.add_child(header_spacer)

	for i in range(2):
		var pip := ColorRect.new()
		pip.custom_minimum_size = Vector2(10.0, 10.0)
		pip.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		pip.color = BOSS_PIP_ALIVE
		pip.mouse_filter = Control.MOUSE_FILTER_IGNORE
		boss_header.add_child(pip)
		_boss_pips.append(pip)

	_boss_phase_label = _make_label("PHASE I", 13, Color(1.0, 0.72, 0.82), 4)
	_boss_phase_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	boss_header.add_child(_boss_phase_label)

	var boss_bar_wrap := Control.new()
	boss_bar_wrap.custom_minimum_size = Vector2(BOSS_BAR_WIDTH, BOSS_BAR_HEIGHT)
	boss_bar_wrap.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_boss_box.add_child(boss_bar_wrap)

	_boss_bar = ProgressBar.new()
	_boss_bar.name = "BossBar"
	_boss_bar.min_value = 0.0
	_boss_bar.max_value = 100.0
	_boss_bar.value = 100.0
	_boss_bar.show_percentage = false
	_boss_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	boss_bar_wrap.add_child(_boss_bar)
	_boss_bar.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

	_boss_track = StyleBoxFlat.new()
	_boss_track.bg_color = Color(0.07, 0.025, 0.06, 0.82)
	_boss_track.border_color = Color(1.0, 0.26, 0.60, 0.65)
	_boss_track.set_border_width_all(2)
	_boss_track.set_corner_radius_all(6)
	_boss_track.content_margin_left = 3.0
	_boss_track.content_margin_right = 3.0
	_boss_track.content_margin_top = 3.0
	_boss_track.content_margin_bottom = 3.0
	_boss_track.shadow_color = Color(0.55, 0.05, 0.30, 0.35)
	_boss_track.shadow_size = 8

	_boss_fill = StyleBoxFlat.new()
	_boss_fill.bg_color = BOSS_FILL_P1
	_boss_fill.set_corner_radius_all(4)

	_boss_bar.add_theme_stylebox_override("background", _boss_track)
	_boss_bar.add_theme_stylebox_override("fill", _boss_fill)

	# Halfway tick marks the phase-two threshold.
	var phase_mark := ColorRect.new()
	phase_mark.color = Color(1.0, 0.90, 0.78, 0.75)
	phase_mark.anchor_left = 0.5
	phase_mark.anchor_right = 0.5
	phase_mark.anchor_top = 0.0
	phase_mark.anchor_bottom = 1.0
	phase_mark.offset_left = -1.0
	phase_mark.offset_right = 1.0
	phase_mark.mouse_filter = Control.MOUSE_FILTER_IGNORE
	boss_bar_wrap.add_child(phase_mark)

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

	# ---- Stage-clear banner (top-center, hidden until the final boss falls) ----
	_clear_box = VBoxContainer.new()
	_clear_box.name = "StageClearBox"
	_clear_box.anchor_left = 0.5
	_clear_box.anchor_right = 0.5
	_clear_box.anchor_top = 0.0
	_clear_box.anchor_bottom = 0.0
	_clear_box.offset_left = -320.0
	_clear_box.offset_right = 320.0
	_clear_box.offset_top = 96.0
	_clear_box.offset_bottom = 190.0
	_clear_box.add_theme_constant_override("separation", 2)
	_clear_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_clear_box.visible = false
	root.add_child(_clear_box)

	_clear_title = _make_label("STAGE CLEAR", 36, Color(0.45, 1.0, 0.72), 6)
	_clear_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_clear_box.add_child(_clear_title)

	_clear_hint = _make_label("PRESS R TO FLY AGAIN", 16, Color(0.72, 0.92, 1.0), 4)
	_clear_hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_clear_box.add_child(_clear_hint)

	# ---- Phase banner (center, shown briefly on the top-down shift) ----
	_phase_banner = _make_label("TOP-DOWN ALTITUDE", 26, Color(0.55, 0.92, 1.0), 6)
	_phase_banner.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_phase_banner.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_phase_banner.anchor_left = 0.5
	_phase_banner.anchor_right = 0.5
	_phase_banner.anchor_top = 0.5
	_phase_banner.anchor_bottom = 0.5
	_phase_banner.offset_left = -340.0
	_phase_banner.offset_right = 340.0
	_phase_banner.offset_top = -64.0
	_phase_banner.offset_bottom = -20.0
	_phase_banner.visible = false
	root.add_child(_phase_banner)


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
	_update_boss(delta)
	_update_game_over(delta)
	_update_banners(delta)


func _update_boss(delta: float) -> void:
	if _boss == null or not is_instance_valid(_boss):
		_boss = get_tree().get_first_node_in_group("boss")
		if _boss == null or not is_instance_valid(_boss):
			_boss = null
			if _boss_box.visible:
				_boss_box.visible = false
			_boss_visible = false
			return

	var entered: bool = true
	if _boss.has_method("is_entered"):
		entered = bool(_boss.call("is_entered"))
	var defeated: bool = _boss.has_method("is_defeated") and bool(_boss.call("is_defeated"))
	if not entered or defeated:
		if _boss_box.visible:
			_boss_box.visible = false
		_boss_visible = false
		return

	var raw_hp: Variant = _boss.get("hull_hp")
	var raw_max: Variant = _boss.get("max_hull_hp")
	var hull_hp: float = float(raw_hp) if raw_hp != null else 0.0
	var max_hp: float = maxf(float(raw_max) if raw_max != null else 1.0, 1.0)
	var ratio: float = clampf(hull_hp / max_hp, 0.0, 1.0)

	if not _boss_visible:
		_boss_visible = true
		_displayed_boss_ratio = ratio
		_last_boss_hp = int(round(hull_hp))
		_boss_hit_flash = 0.0
		_boss_box.visible = true

	# Snap quickly so hits read immediately on such a large target.
	_displayed_boss_ratio = lerpf(_displayed_boss_ratio, ratio, minf(delta * 12.0, 1.0))
	if absf(_displayed_boss_ratio - ratio) < 0.0005:
		_displayed_boss_ratio = ratio

	var hp_now: int = int(round(hull_hp))
	if _last_boss_hp >= 0 and hp_now < _last_boss_hp:
		_boss_hit_flash = 1.0
	_last_boss_hp = hp_now

	_boss_bar.value = _displayed_boss_ratio * 100.0

	var phase_two: bool = false
	var raw_phase: Variant = _boss.get("phase")
	if raw_phase != null and int(raw_phase) >= 2:
		phase_two = true

	_boss_hit_flash = maxf(_boss_hit_flash - delta * 5.0, 0.0)
	var base_color: Color = BOSS_FILL_P2 if phase_two else BOSS_FILL_P1
	_boss_fill.bg_color = base_color.lerp(Color(1.0, 1.0, 1.0, 1.0), _boss_hit_flash * 0.85)

	# Boss identity: the dreadnought in phase 1, the Seraphim in phase 2.
	var raw_name: Variant = _boss.get("boss_name")
	var boss_display_name: String = String(raw_name) if raw_name != null else ("SERAPHIM CARRIER" if bool(_player.get("top_down")) else "DREADNOUGHT")
	if _boss_name_label != null and _boss_name_label.text != boss_display_name:
		_boss_name_label.text = boss_display_name

	if phase_two:
		var pulse: float = 0.5 + 0.5 * sin(Time.get_ticks_msec() * 0.008)
		_boss_track.border_color = Color(1.0, 0.30, 0.62, 0.65).lerp(Color(1.0, 0.62, 0.22, 0.95), pulse)
		_boss_phase_label.text = "PHASE II - REACTOR EXPOSED" if boss_display_name == "DREADNOUGHT" else "PHASE II - SURGE PROTOCOL"
		if _boss_phase_label.label_settings != null:
			_boss_phase_label.label_settings.font_color = Color(1.0, 0.66, 0.30, 0.95).lerp(Color(1.0, 0.94, 0.82), pulse * 0.5)
	else:
		_boss_track.border_color = Color(1.0, 0.26, 0.60, 0.65).lerp(Color(1.0, 1.0, 1.0, 0.95), _boss_hit_flash * 0.6)
		_boss_phase_label.text = "PHASE I"
		if _boss_phase_label.label_settings != null:
			_boss_phase_label.label_settings.font_color = Color(1.0, 0.72, 0.82)

	# Turret pips: cyan while a railgun is operational, dark once destroyed.
	if _boss.has_method("get_turret_alive_flags"):
		var flags: Variant = _boss.call("get_turret_alive_flags")
		if flags is Array:
			var flag_list: Array = flags
			for i in range(_boss_pips.size()):
				var alive: bool = i < flag_list.size() and bool(flag_list[i])
				_boss_pips[i].color = BOSS_PIP_ALIVE if alive else BOSS_PIP_DEAD


func _update_banners(delta: float) -> void:
	# Top-down phase banner: fades in, holds, fades out over ~2.8s.
	if _phase_banner_time >= 0.0:
		_phase_banner_time += delta
		var t: float = _phase_banner_time
		var alpha: float = 1.0
		if t < 0.45:
			alpha = t / 0.45
		elif t > 2.2:
			alpha = maxf(1.0 - (t - 2.2) / 0.6, 0.0)
		if _phase_banner.label_settings != null:
			var c: Color = _phase_banner.label_settings.font_color
			c.a = alpha
			_phase_banner.label_settings.font_color = c
		if t >= 2.8:
			_phase_banner.visible = false
			_phase_banner_time = -1.0

	# Stage-clear banner: fades in then gently breathes.
	if _clear_time >= 0.0:
		_clear_time += delta
		var appear: float = clampf(_clear_time / 0.5, 0.0, 1.0)
		var breath: float = 0.88 + 0.12 * sin(_clear_time * 2.6)
		if _clear_title.label_settings != null:
			var c2: Color = _clear_title.label_settings.font_color
			c2.a = appear * breath
			_clear_title.label_settings.font_color = c2
		if _clear_hint.label_settings != null:
			var c3: Color = _clear_hint.label_settings.font_color
			c3.a = appear * (0.65 + 0.35 * absf(sin(_clear_time * 2.2)))
			_clear_hint.label_settings.font_color = c3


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
