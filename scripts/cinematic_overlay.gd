extends CanvasLayer

## Cinematic overlay for boss intros: letterbox bars that slide in from the
## top/bottom edges and a title card ("WARNING" + boss name + subtitle) that
## fades in, holds and fades out. Created at runtime by main.gd.

const BAR_FRACTION := 0.12

var _top: ColorRect
var _bottom: ColorRect
var _card: Control
var _warn: Label
var _title: Label
var _sub: Label
var _line_top: ColorRect
var _line_bottom: ColorRect

var _bars: float = 0.0
var _bars_target: float = 0.0
var _title_t: float = -1.0
var _title_dur: float = 3.2


func _ready() -> void:
	layer = 9
	_top = _make_bar()
	_top.anchor_left = 0.0
	_top.anchor_right = 1.0
	_top.anchor_top = 0.0
	_top.anchor_bottom = 0.0
	_bottom = _make_bar()
	_bottom.anchor_left = 0.0
	_bottom.anchor_right = 1.0
	_bottom.anchor_top = 1.0
	_bottom.anchor_bottom = 1.0

	_card = Control.new()
	_card.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_card.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_card.modulate.a = 0.0
	add_child(_card)

	var col := VBoxContainer.new()
	col.anchor_left = 0.0
	col.anchor_right = 1.0
	col.anchor_top = 0.58
	col.anchor_bottom = 0.58
	col.offset_top = -10.0
	col.offset_bottom = 150.0
	col.alignment = BoxContainer.ALIGNMENT_BEGIN
	col.add_theme_constant_override("separation", 6)
	col.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_card.add_child(col)

	_warn = _make_label("WARNING", 20, Color(1.0, 0.30, 0.32), 4)
	col.add_child(_warn)
	_line_top = _make_line(Color(1.0, 0.36, 0.40, 0.85))
	col.add_child(_line_top)
	_title = _make_label("", 58, Color(1.0, 0.95, 0.97), 8)
	col.add_child(_title)
	_line_bottom = _make_line(Color(1.0, 0.36, 0.40, 0.85))
	col.add_child(_line_bottom)
	_sub = _make_label("", 18, Color(0.82, 0.88, 1.0, 0.9), 4)
	col.add_child(_sub)


func _make_bar() -> ColorRect:
	var r := ColorRect.new()
	r.color = Color(0.0, 0.0, 0.0, 1.0)
	r.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(r)
	return r


func _make_line(color: Color) -> ColorRect:
	var r := ColorRect.new()
	r.color = color
	r.custom_minimum_size = Vector2(0.0, 2.0)
	r.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	r.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return r


func _make_label(text: String, font_size: int, color: Color, outline: int) -> Label:
	var label := Label.new()
	label.text = text
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	var settings := LabelSettings.new()
	settings.font_size = font_size
	settings.font_color = color
	settings.outline_size = outline
	settings.outline_color = Color(0.0, 0.0, 0.0, 0.85)
	settings.shadow_size = 6
	settings.shadow_color = Color(0.0, 0.0, 0.0, 0.45)
	label.label_settings = settings
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return label


func set_bars(on: bool) -> void:
	_bars_target = 1.0 if on else 0.0


func is_busy() -> bool:
	return _bars > 0.001 or _title_t >= 0.0


func show_title(title: String, subtitle: String, duration: float = 3.2) -> void:
	_title.text = title
	_sub.text = subtitle
	_title_dur = maxf(duration, 1.2)
	_title_t = 0.0


func _process(delta: float) -> void:
	_bars = move_toward(_bars, _bars_target, delta * 1.6)
	var e: float = _bars * _bars * (3.0 - 2.0 * _bars)
	var vh: float = get_viewport().get_visible_rect().size.y
	var h: float = vh * BAR_FRACTION * e
	_top.offset_top = 0.0
	_top.offset_bottom = h
	_bottom.offset_top = -h
	_bottom.offset_bottom = 0.0
	_top.visible = h > 0.5
	_bottom.visible = h > 0.5

	if _title_t >= 0.0:
		_title_t += delta
		var fade_in: float = clampf(_title_t / 0.45, 0.0, 1.0)
		var fade_out: float = clampf((_title_dur - _title_t) / 0.6, 0.0, 1.0)
		_card.modulate.a = minf(fade_in, fade_out)
		# Title drifts in slightly + the accent lines grow outward.
		var grow: float = clampf(_title_t / 0.8, 0.0, 1.0)
		grow = 1.0 - pow(1.0 - grow, 3.0)
		var vw: float = get_viewport().get_visible_rect().size.x
		_line_top.custom_minimum_size.x = vw * 0.42 * grow
		_line_bottom.custom_minimum_size.x = vw * 0.30 * grow
		_title.label_settings.font_size = int(lerpf(64.0, 58.0, grow))
		var flash: float = 0.55 + 0.45 * absf(sin(_title_t * 7.0))
		_warn.modulate.a = flash
		if _title_t >= _title_dur:
			_title_t = -1.0
			_card.modulate.a = 0.0
