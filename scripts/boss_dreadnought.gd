extends Area3D

## Capital-class dreadnought boss.
##
## Layout (boss-local design units, +X = right/stern, -X = left/prow):
##   - Armored gunmetal hull spanning ~46 units, breathing cyan/magenta strips
##   - Two dorsal railgun turrets (BossTurret) that telegraph before firing
##   - Exposed belly reactor weak point that doubles/triples damage taken
##   - Orange-violet engine plumes at the stern
## Opening: the ship first sweeps invisibly left-to-right past the player
## (a cloaked flyover), then emerges from the right edge and slides into its
## station.
## Phase II opens at half hull: reactor shutters blow off, core goes white-hot,
## turrets charge faster and fire two-round bursts, and the hull fires orb fans.

signal defeated

const DESIGN_WIDTH := 46.0
const VIEWPORT_WIDTH_FRACTION := 0.52
const OFFSCREEN_FACTOR := 0.68
const REACTOR_SCALE := 0.6
const PLUME_PROFILE := [
	Vector2(0.0, 0.84),
	Vector2(-0.10, 1.0),
	Vector2(-0.30, 0.78),
	Vector2(-0.60, 0.44),
	Vector2(-0.85, 0.16),
	Vector2(-1.0, 0.02),
]
const REACTOR_LOCAL := Vector3(-3.0, -2.75, 2.55)

@export var max_hull_hp: int = 460
@export var reactor_multiplier: float = 2.0
@export var reactor_multiplier_phase_two: float = 3.25
@export var phase_two_threshold: float = 0.5
@export var turret_hp: int = 24
@export var flyover_duration: float = 2.6
@export var enter_duration: float = 3.2
@export var turret_score: int = 500
@export var score_value: int = 10000
@export var orb_interval_phase_two: float = 2.1
@export var enemy_bullet_scene: PackedScene = preload("res://scenes/enemy_bullet.tscn")

var hull_hp: int = 460
var phase: int = 1

var _entered: bool = false
var _dying: bool = false
var _dead: bool = false
var _cloaked: bool = true

var _anchor: Vector3 = Vector3.ZERO
var _scale: float = 1.0
var _start_x: float = 120.0
var _flyover_start_x: float = -120.0
var _flyover_done: bool = false
var _flyover_time: float = 0.0
var _time: float = 0.0
var _enter_time: float = 0.0
## Set by main.gd for the cinematic intro: the opening flyover becomes a
## visible (still non-colliding) pass behind the skyline, nose-first.
var cinematic_intro: bool = false

var _hull_root: Node3D
var _reactor_root: Node3D
var _palette: ShipPalette
var _turrets: Array[BossTurret] = []
var _plumes: Array[Dictionary] = []
var _flash_mats: Array[ShaderMaterial] = []

var _hull_flash: float = 0.0
var _reactor_flash: float = 0.0
var _reactor_time: float = 0.0
var _reactor_core_mat: StandardMaterial3D
var _reactor_hot_mat: StandardMaterial3D
var _reactor_ring_mat: StandardMaterial3D
var _reactor_core_color: Color = Color(1.0, 0.16, 0.62)
var _reactor_hot_color: Color = Color(1.0, 0.82, 0.94)
var _reactor_ring_color: Color = Color(0.14, 0.82, 1.0)
var _reactor_light: OmniLight3D
var _reactor_shutters: Array[MeshInstance3D] = []
var _reactor_hp: BossHardpoint

var _orb_timer: float = 0.0
var _death_timer: float = 0.0
var _death_burst_timer: float = 0.0
var _death_bursts_left: int = 0
var _death_finalized: bool = false
var _death_linger: float = 0.0


func _ready() -> void:
	add_to_group("boss")
	hull_hp = max_hull_hp
	_compute_layout()
	_build_mesh()
	_build_turrets()
	_build_collision()
	body_entered.connect(_on_body_entered)
	global_position = Vector3(_flyover_start_x, _anchor.y, 0.0)
	_set_cloaked(true)


func is_entered() -> bool:
	return _entered


func is_alive() -> bool:
	return _entered and not _dying and not _dead


func is_defeated() -> bool:
	return _dying or _dead


func is_cloaked() -> bool:
	return _cloaked


## Homing missiles ignore the ship while it is cloaked or breaking up.
func is_targetable() -> bool:
	return not _cloaked and not _dying and not _dead


## Hides the ship and switches off all of its hit areas. Used for the opening
## flyover so nothing can collide with or shoot an invisible hull.
func _set_cloaked(cloaked: bool) -> void:
	_cloaked = cloaked
	visible = not cloaked or cinematic_intro
	set_deferred("monitoring", not cloaked)
	set_deferred("monitorable", not cloaked)
	for child in get_children():
		if child is CollisionShape3D:
			child.set_deferred("disabled", cloaked)
		elif child is BossHardpoint:
			child.set_enabled(not cloaked)
	# Turret hardpoints live under the scaled hull root, so they are toggled
	# through their owning turret rather than as direct children.
	for turret in _turrets:
		if is_instance_valid(turret):
			turret.set_hardpoint_enabled(not cloaked)


func get_turret_count() -> int:
	return _turrets.size()


func get_alive_turret_count() -> int:
	var count := 0
	for turret in _turrets:
		if is_instance_valid(turret) and turret.alive:
			count += 1
	return count


func get_turret_alive_flags() -> Array[bool]:
	var flags: Array[bool] = []
	for turret in _turrets:
		flags.append(is_instance_valid(turret) and turret.alive)
	return flags


# ---------------------------------------------------------------------------
# Layout
# ---------------------------------------------------------------------------

func _get_screen_rect() -> Vector4:
	var cam := get_viewport().get_camera_3d()
	if cam == null:
		return Vector4(-36.0, -21.0, 36.0, 19.0)
	var vp: Vector2 = get_viewport().get_visible_rect().size
	if cam.projection == Camera3D.PROJECTION_ORTHOGONAL:
		var half_h: float = cam.size * 0.5
		var half_w: float = half_h * vp.x / maxf(vp.y, 1.0)
		var cx: float = cam.global_position.x
		var cy: float = cam.global_position.y
		return Vector4(cx - half_w, cy - half_h, cx + half_w, cy + half_h)
	var min_x: float = 100000.0
	var min_y: float = 100000.0
	var max_x: float = -100000.0
	var max_y: float = -100000.0
	var corners: Array[Vector2] = [
		Vector2(0.0, 0.0), Vector2(vp.x, 0.0),
		Vector2(0.0, vp.y), Vector2(vp.x, vp.y),
	]
	for c in corners:
		var origin: Vector3 = cam.project_ray_origin(c)
		var dir: Vector3 = cam.project_ray_normal(c)
		if absf(dir.z) < 0.0001:
			continue
		var hit: Vector3 = origin + dir * (-origin.z / dir.z)
		min_x = minf(min_x, hit.x)
		max_x = maxf(max_x, hit.x)
		min_y = minf(min_y, hit.y)
		max_y = maxf(max_y, hit.y)
	return Vector4(min_x, min_y, max_x, max_y)


func _compute_layout() -> void:
	var rect := _get_screen_rect()
	var view_w: float = maxf(rect.z - rect.x, 20.0)
	var view_h: float = maxf(rect.w - rect.y, 12.0)
	var center_y: float = (rect.y + rect.w) * 0.5
	# Just over half the viewport wide, sitting low in the upper-middle band so
	# there is ample flying room both above the tower and below the hull.
	_scale = (view_w * VIEWPORT_WIDTH_FRACTION) / DESIGN_WIDTH
	_anchor = Vector3(
		rect.x + view_w * 0.50,
		center_y + view_h * 0.06,
		0.0
	)
	# Both ends sit far enough off-screen that hull and plumes are fully hidden.
	var margin: float = DESIGN_WIDTH * OFFSCREEN_FACTOR * _scale
	_start_x = rect.z + margin
	_flyover_start_x = rect.x - margin


func get_escort_spawn_position() -> Vector3:
	var nose_x: float = global_position.x - 23.0 * _scale
	if randf() < 0.5:
		# Under the bow, just aft of the prow tip so the escort sweeps past the player.
		return Vector3(
			nose_x + randf_range(1.5, 7.0) * _scale,
			global_position.y - randf_range(4.8, 6.6) * _scale,
			0.0
		)
	# Flanking low along the belly, sweeping through beneath the hull.
	return Vector3(
		global_position.x + randf_range(-8.0, 11.0) * _scale,
		global_position.y - randf_range(5.2, 7.2) * _scale,
		0.0
	)


# ---------------------------------------------------------------------------
# Mesh construction
# ---------------------------------------------------------------------------

func _build_mesh() -> void:
	_hull_root = Node3D.new()
	_hull_root.name = "DreadnoughtHull"
	_hull_root.scale = Vector3(_scale, _scale * 1.45, _scale)
	add_child(_hull_root)

	_palette = ShipPalette.new(
		Color(0.30, 0.34, 0.45),
		Color(0.13, 0.15, 0.22),
		Color(0.78, 0.12, 0.52),
		Color(0.14, 0.78, 1.0)
	)
	_flash_mats = [
		_palette.primary_mat,
		_palette.secondary_mat,
		_palette.dark_frame_mat,
		_palette.accent_mat,
	]

	var cyan_glow := _make_glow(Color(0.16, 0.84, 1.0), 4.6)
	var magenta_glow := _make_glow(Color(1.0, 0.16, 0.62), 4.4)
	var amber_glow := _make_glow(Color(1.0, 0.58, 0.22), 4.0)

	var builder := ShipPart.new()
	builder.name = "Builder"
	_hull_root.add_child(builder)

	# ===== Concept silhouette: long faceted wedge-prowed battleship =====
	# Lower hull band (deep belly, faceted flat shading for plate edges).
	builder.add_lofted_body("LowerHull", [
		{"x": -22.5, "y": -0.55, "h": 0.55, "w": 1.1, "top_bevel": 0.55, "bot_bevel": 0.35, "chine_h": 0.40},
		{"x": -18.0, "y": -0.75, "h": 1.35, "w": 2.6, "top_bevel": 0.52, "bot_bevel": 0.40, "chine_h": 0.42},
		{"x": -11.0, "y": -0.85, "h": 2.10, "w": 4.6, "top_bevel": 0.50, "bot_bevel": 0.44, "chine_h": 0.42},
		{"x":  -2.0, "y": -0.85, "h": 2.55, "w": 6.2, "top_bevel": 0.50, "bot_bevel": 0.46, "chine_h": 0.42},
		{"x":   8.0, "y": -0.80, "h": 2.75, "w": 7.2, "top_bevel": 0.52, "bot_bevel": 0.48, "chine_h": 0.42},
		{"x":  17.0, "y": -0.70, "h": 2.45, "w": 6.8, "top_bevel": 0.54, "bot_bevel": 0.50, "chine_h": 0.44},
		{"x":  22.5, "y": -0.55, "h": 1.70, "w": 5.2, "top_bevel": 0.58, "bot_bevel": 0.54, "chine_h": 0.46},
	], Vector3.ZERO, _palette.secondary_mat, Vector3.ZERO, false)

	# Thick central hull band: fills the mid-height so the ship reads as a
	# deep battleship hull instead of two thin skins.
	builder.add_lofted_body("MidHull", [
		{"x": -21.5, "y": 0.05, "h": 0.85, "w": 1.7, "top_bevel": 0.52, "bot_bevel": 0.55, "chine_h": 0.42},
		{"x": -16.0, "y": 0.10, "h": 1.85, "w": 3.3, "top_bevel": 0.50, "bot_bevel": 0.56, "chine_h": 0.42},
		{"x":  -8.0, "y": 0.12, "h": 2.75, "w": 5.2, "top_bevel": 0.48, "bot_bevel": 0.57, "chine_h": 0.42},
		{"x":   2.0, "y": 0.15, "h": 3.30, "w": 6.8, "top_bevel": 0.48, "bot_bevel": 0.58, "chine_h": 0.42},
		{"x":  12.0, "y": 0.18, "h": 3.70, "w": 8.0, "top_bevel": 0.50, "bot_bevel": 0.58, "chine_h": 0.42},
		{"x":  20.0, "y": 0.18, "h": 3.20, "w": 7.2, "top_bevel": 0.54, "bot_bevel": 0.60, "chine_h": 0.44},
		{"x":  23.5, "y": 0.15, "h": 2.20, "w": 5.4, "top_bevel": 0.58, "bot_bevel": 0.62, "chine_h": 0.46},
	], Vector3.ZERO, _palette.primary_mat, Vector3.ZERO, false)

	# Upper hull band: deepens aft so the ship reads tall, not a flat pancake.
	builder.add_lofted_body("UpperHull", [
		{"x": -23.0, "y": 0.55, "h": 0.30, "w": 0.7, "top_bevel": 0.50, "bot_bevel": 0.55, "chine_h": 0.45},
		{"x": -20.0, "y": 0.55, "h": 1.05, "w": 1.9, "top_bevel": 0.46, "bot_bevel": 0.58, "chine_h": 0.44},
		{"x": -14.0, "y": 0.62, "h": 1.95, "w": 3.4, "top_bevel": 0.44, "bot_bevel": 0.58, "chine_h": 0.44},
		{"x":  -6.0, "y": 0.70, "h": 2.75, "w": 5.2, "top_bevel": 0.42, "bot_bevel": 0.58, "chine_h": 0.42},
		{"x":   3.0, "y": 0.78, "h": 3.35, "w": 6.8, "top_bevel": 0.42, "bot_bevel": 0.58, "chine_h": 0.42},
		{"x":  12.0, "y": 0.85, "h": 3.75, "w": 8.0, "top_bevel": 0.44, "bot_bevel": 0.58, "chine_h": 0.42},
		{"x":  19.0, "y": 0.85, "h": 3.45, "w": 7.4, "top_bevel": 0.48, "bot_bevel": 0.60, "chine_h": 0.44},
		{"x":  23.5, "y": 0.75, "h": 2.40, "w": 5.6, "top_bevel": 0.54, "bot_bevel": 0.62, "chine_h": 0.46},
	], Vector3.ZERO, _palette.primary_mat, Vector3.ZERO, false)

	# ---- Layered wedge prow: three stacked, downturned plates tapering to a ram tip ----
	builder.add_lofted_body("ProwPlateTop", [
		{"x": -23.6, "y": 0.28, "h": 0.16, "w": 0.42, "top_bevel": 0.5, "bot_bevel": 0.5, "chine_h": 0.5},
		{"x": -20.5, "y": 0.52, "h": 0.42, "w": 1.35, "top_bevel": 0.48, "bot_bevel": 0.60, "chine_h": 0.45},
		{"x": -15.5, "y": 0.78, "h": 0.85, "w": 2.6, "top_bevel": 0.48, "bot_bevel": 0.60, "chine_h": 0.45},
	], Vector3.ZERO, _palette.primary_mat, Vector3.ZERO, false)
	builder.add_lofted_body("ProwPlateMid", [
		{"x": -24.4, "y": -0.28, "h": 0.18, "w": 0.38, "top_bevel": 0.5, "bot_bevel": 0.5, "chine_h": 0.5},
		{"x": -20.0, "y": -0.42, "h": 0.52, "w": 1.55, "top_bevel": 0.48, "bot_bevel": 0.52, "chine_h": 0.45},
		{"x": -14.5, "y": -0.28, "h": 0.95, "w": 3.0, "top_bevel": 0.48, "bot_bevel": 0.54, "chine_h": 0.45},
	], Vector3.ZERO, _palette.dark_frame_mat, Vector3.ZERO, false)
	builder.add_lofted_body("ProwRamKeel", [
		{"x": -25.2, "y": -0.85, "h": 0.14, "w": 0.30, "top_bevel": 0.5, "bot_bevel": 0.5, "chine_h": 0.5},
		{"x": -21.5, "y": -0.95, "h": 0.38, "w": 1.15, "top_bevel": 0.5, "bot_bevel": 0.42, "chine_h": 0.45},
		{"x": -16.5, "y": -1.05, "h": 0.55, "w": 2.3, "top_bevel": 0.5, "bot_bevel": 0.45, "chine_h": 0.45},
	], Vector3.ZERO, _palette.secondary_mat, Vector3.ZERO, false)
	# Short cyan prow chevron accents (segmented, not full-length bars).
	builder.add_box("ProwChevron_A", Vector3(1.1, 0.11, 0.10), Vector3(-19.5, 0.35, 1.18), cyan_glow, Vector3(0.0, 0.0, 24.0))
	builder.add_box("ProwChevron_B", Vector3(0.85, 0.11, 0.10), Vector3(-18.1, 0.02, 1.42), cyan_glow, Vector3(0.0, 0.0, 24.0))

	# ---- Stepped dorsal deck: three lofted tiers rising aft (flat faceted) ----
	builder.add_lofted_body("DeckFore", [
		{"x": -13.5, "y": 1.85, "h": 0.35, "w": 3.4, "top_bevel": 0.62, "bot_bevel": 0.90, "chine_h": 0.35},
		{"x": -6.0, "y": 2.05, "h": 0.55, "w": 4.4, "top_bevel": 0.60, "bot_bevel": 0.90, "chine_h": 0.35},
		{"x": -1.5, "y": 2.20, "h": 0.62, "w": 4.8, "top_bevel": 0.60, "bot_bevel": 0.90, "chine_h": 0.35},
	], Vector3.ZERO, _palette.primary_mat, Vector3.ZERO, false)
	builder.add_lofted_body("DeckMid", [
		{"x": -1.0, "y": 2.85, "h": 0.45, "w": 5.2, "top_bevel": 0.58, "bot_bevel": 0.90, "chine_h": 0.35},
		{"x":  7.0, "y": 3.10, "h": 0.70, "w": 6.0, "top_bevel": 0.58, "bot_bevel": 0.90, "chine_h": 0.35},
		{"x": 13.5, "y": 3.20, "h": 0.72, "w": 6.0, "top_bevel": 0.58, "bot_bevel": 0.90, "chine_h": 0.35},
	], Vector3.ZERO, _palette.secondary_mat, Vector3.ZERO, false)
	builder.add_lofted_body("DeckAft", [
		{"x": 12.5, "y": 3.85, "h": 0.55, "w": 5.6, "top_bevel": 0.56, "bot_bevel": 0.90, "chine_h": 0.35},
		{"x": 20.0, "y": 3.95, "h": 0.65, "w": 5.8, "top_bevel": 0.56, "bot_bevel": 0.90, "chine_h": 0.35},
		{"x": 23.0, "y": 3.80, "h": 0.40, "w": 4.6, "top_bevel": 0.56, "bot_bevel": 0.90, "chine_h": 0.35},
	], Vector3.ZERO, _palette.primary_mat, Vector3.ZERO, false)
	# Short deck-edge running strips (dashes, mostly cyan).
	for i in range(3):
		builder.add_box("DeckDash_%d" % i, Vector3(1.5, 0.10, 0.10), Vector3(-8.0 + float(i) * 6.5, 2.42, 2.55), cyan_glow, Vector3(0.0, 0.0, 4.0))
	builder.add_box("DeckDashMag_%d" % 0, Vector3(1.3, 0.10, 0.10), Vector3(6.0, 3.52, 3.05), magenta_glow, Vector3(0.0, 0.0, 3.0))

	# ---- Aft command tower (concept: ~3/4 aft, bridge windows, masts) ----
	builder.add_lofted_body("CommandTower", [
		{"x": 8.2, "y": 4.15, "h": 0.9, "w": 3.2, "top_bevel": 0.60, "bot_bevel": 0.88, "chine_h": 0.35},
		{"x": 10.2, "y": 4.75, "h": 1.7, "w": 3.8, "top_bevel": 0.55, "bot_bevel": 0.88, "chine_h": 0.35},
		{"x": 12.2, "y": 4.80, "h": 1.7, "w": 3.8, "top_bevel": 0.55, "bot_bevel": 0.88, "chine_h": 0.35},
		{"x": 13.8, "y": 4.35, "h": 1.0, "w": 3.0, "top_bevel": 0.60, "bot_bevel": 0.86, "chine_h": 0.35},
	], Vector3.ZERO, _palette.primary_mat, Vector3.ZERO, false)
	builder.add_lofted_body("BridgeCap", [
		{"x": 9.4, "y": 5.65, "h": 0.35, "w": 3.0, "top_bevel": 0.55, "bot_bevel": 0.88, "chine_h": 0.35},
		{"x": 12.4, "y": 5.65, "h": 0.35, "w": 3.0, "top_bevel": 0.55, "bot_bevel": 0.88, "chine_h": 0.35},
	], Vector3.ZERO, _palette.secondary_mat, Vector3.ZERO, false)
	# Bridge window band: short cyan segments on the camera flank + front slit.
	for i in range(3):
		builder.add_box("BridgeWin_%d" % i, Vector3(0.62, 0.16, 0.10), Vector3(9.7 + float(i) * 0.85, 5.22, 1.94), cyan_glow)
	builder.add_box("BridgeWinFront", Vector3(0.10, 0.16, 1.7), Vector3(8.35, 5.18, 0.0), cyan_glow)
	builder.add_cylinder("Mast", 0.05, 0.08, 1.9, Vector3(11.3, 6.55, 0.0), _palette.dark_frame_mat)
	builder.add_box("MastCrossbar", Vector3(1.3, 0.07, 0.07), Vector3(11.3, 7.05, 0.0), _palette.dark_frame_mat)
	builder.add_sphere("MastBeacon", 0.12, Vector3.ONE, Vector3(11.3, 7.55, 0.0), magenta_glow)
	builder.add_cylinder("Antenna_A", 0.03, 0.05, 1.3, Vector3(9.2, 6.15, 0.7), _palette.dark_frame_mat)
	builder.add_cylinder("Antenna_B", 0.03, 0.05, 1.0, Vector3(13.2, 6.05, -0.6), _palette.dark_frame_mat)

	# Forward bridge blister + VLS cells (keep clear of turret corridor x[-9.65,-6.15]).
	builder.add_lofted_body("ForeBridge", [
		{"x": -5.8, "y": 2.85, "h": 0.45, "w": 3.0, "top_bevel": 0.58, "bot_bevel": 0.88, "chine_h": 0.35},
		{"x": -3.4, "y": 3.05, "h": 0.65, "w": 3.4, "top_bevel": 0.58, "bot_bevel": 0.88, "chine_h": 0.35},
	], Vector3.ZERO, _palette.secondary_mat, Vector3.ZERO, false)
	builder.add_box("ForeBridgeStrip", Vector3(1.4, 0.11, 0.10), Vector3(-4.4, 3.30, 1.72), cyan_glow)
	for i in range(4):
		builder.add_box("VlsCell_%d" % i, Vector3(0.66, 0.36, 1.7), Vector3(-11.8 + float(i) * 0.95, 2.30, 0.0), _palette.dark_frame_mat)
		builder.add_sphere("VlsDot_%d" % i, 0.09, Vector3.ONE, Vector3(-11.8 + float(i) * 0.95, 2.52, 0.88), cyan_glow)

	# ---- Segmented, angled flank armor plates (+Z camera side) ----
	# Short overlapping plates with varied tilt/height instead of flat slabs + long bars.
	var flank_specs: Array = [
		[-16.5, 0.55, 2.05, 1.05, -7.0], [-11.5, 0.35, 2.85, 0.95, 5.0], [-6.0, 0.75, 3.70, 1.15, -4.0],
		[-0.5, 0.95, 4.10, 1.25, 3.0], [5.0, 0.65, 4.50, 1.10, -5.0], [10.5, 1.05, 4.70, 1.30, 4.0],
		[16.0, 0.80, 4.10, 1.10, -3.0], [20.5, 0.45, 3.30, 0.85, 6.0],
	]
	for i in range(flank_specs.size()):
		var fs: Array = flank_specs[i]
		var fx: float = float(fs[0])
		var fy: float = float(fs[1])
		var fz: float = float(fs[2])
		var fmat: Material = _palette.secondary_mat if i % 2 == 0 else _palette.primary_mat
		builder.add_box("FlankPlate_%d" % i, Vector3(float(fs[2]), float(fs[3]), 0.34), Vector3(fx, fy, fz), fmat, Vector3(0.0, 0.0, float(fs[4])))
		# One short accent dash per plate, alternating cyan (mostly) / magenta / amber.
		var dash_mat: Material = cyan_glow
		if i == 3:
			dash_mat = magenta_glow
		elif i == 6:
			dash_mat = amber_glow
		builder.add_box("FlankDash_%d" % i, Vector3(1.15, 0.10, 0.10), Vector3(fx, fy - float(fs[3]) * 0.62, fz + 0.22), dash_mat, Vector3(0.0, 0.0, float(fs[4])))

	# ---- Shoulder sponson with glowing tip engine pod (concept top-view shoulder) ----
	builder.add_lofted_body("ShoulderSponson", [
		{"x": 11.0, "y": 0.55, "h": 1.15, "w": 1.5, "top_bevel": 0.52, "bot_bevel": 0.52, "chine_h": 0.40},
		{"x": 16.5, "y": 0.65, "h": 1.35, "w": 2.0, "top_bevel": 0.52, "bot_bevel": 0.52, "chine_h": 0.40},
		{"x": 20.5, "y": 0.60, "h": 0.85, "w": 1.4, "top_bevel": 0.52, "bot_bevel": 0.52, "chine_h": 0.40},
	], Vector3(0.0, 0.0, 4.35), _palette.secondary_mat, Vector3.ZERO, false)
	builder.add_lathe_body("SponsonPod", [
		Vector2(-1.15, 0.18), Vector2(-0.55, 0.42), Vector2(0.55, 0.42), Vector2(1.05, 0.30), Vector2(1.30, 0.10),
	], Vector3(16.2, 0.65, 5.45), _palette.dark_frame_mat, 16)
	builder.add_sphere("SponsonGlow", 0.17, Vector3(1.6, 1.0, 1.0), Vector3(15.0, 0.65, 5.45), cyan_glow)

	# ---- Belly keel + reactor bay bulge (reactor itself built in _build_reactor) ----
	builder.add_lofted_body("BellyKeel", [
		{"x": -16.0, "y": -1.55, "h": 0.55, "w": 2.6, "top_bevel": 0.88, "bot_bevel": 0.45, "chine_h": 0.38},
		{"x":  -6.0, "y": -1.85, "h": 0.85, "w": 4.4, "top_bevel": 0.88, "bot_bevel": 0.42, "chine_h": 0.38},
		{"x":   4.0, "y": -1.90, "h": 0.90, "w": 5.2, "top_bevel": 0.88, "bot_bevel": 0.44, "chine_h": 0.38},
		{"x":  14.0, "y": -1.75, "h": 0.75, "w": 4.6, "top_bevel": 0.88, "bot_bevel": 0.46, "chine_h": 0.38},
		{"x":  21.0, "y": -1.45, "h": 0.45, "w": 3.2, "top_bevel": 0.88, "bot_bevel": 0.50, "chine_h": 0.38},
	], Vector3.ZERO, _palette.dark_frame_mat, Vector3.ZERO, false)
	builder.add_lofted_body("ReactorBay", [
		{"x": -5.6, "y": -2.45, "h": 1.15, "w": 3.4, "top_bevel": 0.62, "bot_bevel": 0.40, "chine_h": 0.38},
		{"x": -3.0, "y": -2.70, "h": 1.45, "w": 4.1, "top_bevel": 0.62, "bot_bevel": 0.36, "chine_h": 0.38},
		{"x": -0.4, "y": -2.45, "h": 1.15, "w": 3.4, "top_bevel": 0.62, "bot_bevel": 0.40, "chine_h": 0.38},
	], Vector3(0.0, 0.0, 1.15), _palette.secondary_mat, Vector3.ZERO, false)
	builder.add_box("ReactorBayDash_L", Vector3(1.0, 0.10, 0.10), Vector3(-5.2, -2.30, 3.05), cyan_glow)
	builder.add_box("ReactorBayDash_R", Vector3(1.0, 0.10, 0.10), Vector3(-0.8, -2.30, 3.05), magenta_glow)

	# ---- Small running lights along flank (short segments) ----
	var lights: Array = [
		[-15.0, 0.30, 2.25, 0], [-12.5, 0.95, 2.75, 1], [-9.5, 0.15, 3.25, 0], [-6.5, 1.25, 3.75, 0],
		[-3.5, 0.35, 4.05, 2], [0.5, 1.35, 4.40, 0], [3.5, 0.45, 4.60, 0], [7.0, 1.30, 4.75, 1],
		[11.0, 0.55, 4.80, 0], [14.0, 1.35, 4.60, 0], [18.0, 0.60, 4.10, 2], [20.5, 1.05, 3.45, 0],
	]
	for i in range(lights.size()):
		var d: Array = lights[i]
		var lmat: Material = cyan_glow
		if int(d[3]) == 1:
			lmat = magenta_glow
		elif int(d[3]) == 2:
			lmat = amber_glow
		builder.add_box("Window_%d" % i, Vector3(0.42, 0.13, 0.10), Vector3(float(d[0]), float(d[1]), float(d[2])), lmat)

	# ---- Stern cluster: tapered engine block + 2x2 blue nozzle bells (concept inset) ----
	builder.add_lofted_body("EngineBlock", [
		{"x": 20.5, "y": 0.35, "h": 2.6, "w": 5.4, "top_bevel": 0.58, "bot_bevel": 0.60, "chine_h": 0.42},
		{"x": 23.0, "y": 0.40, "h": 3.1, "w": 6.2, "top_bevel": 0.58, "bot_bevel": 0.60, "chine_h": 0.42},
		{"x": 24.6, "y": 0.42, "h": 2.9, "w": 5.8, "top_bevel": 0.58, "bot_bevel": 0.60, "chine_h": 0.42},
	], Vector3.ZERO, _palette.dark_frame_mat, Vector3.ZERO, false)
	builder.add_box("EngineStripe", Vector3(0.14, 0.45, 3.6), Vector3(24.68, 1.55, 0.0), cyan_glow)

	var nozzle_profile := [
		Vector2(0.00, 0.62),
		Vector2(0.35, 0.72),
		Vector2(0.70, 0.88),
		Vector2(0.95, 1.00),
		Vector2(1.05, 0.92),
	]
	# Blue-cyan plasma (matches concept engine glow), violet only deep inside the core.
	var plume_outer_mat := _make_plume_mat(
		Color(0.55, 0.90, 1.0),
		Color(0.10, 0.45, 1.0),
		1.05, 3.2, 0.55, 28.0, 0.1
	)
	var plume_inner_mat := _make_plume_mat(
		Color(0.92, 0.99, 1.0),
		Color(0.45, 0.55, 1.0),
		1.25, 2.4, 0.30, 40.0, 0.37
	)

	var nozzle_slots: Array = [
		Vector3(24.3, 1.25, -1.55), Vector3(24.3, 1.25, 1.55),
		Vector3(24.3, -0.45, -1.55), Vector3(24.3, -0.45, 1.55),
	]
	for i in range(nozzle_slots.size()):
		var slot: Vector3 = nozzle_slots[i]
		builder.add_lathe_body("Nozzle_%d" % i, nozzle_profile, slot, _palette.secondary_mat, 18)
		var po := builder.add_lathe_body("PlumeOuter_%d" % i, PLUME_PROFILE, slot + Vector3(1.15, 0.0, 0.0), plume_outer_mat, 18, Vector3(0.0, 180.0, 0.0))
		var base_o := Vector3(4.0, 0.80, 0.80)
		po.scale = base_o
		po.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_plumes.append({"node": po, "base": base_o, "speed": 22.0 + float(i) * 3.5, "phase": float(i) * 1.7})
		var pi := builder.add_lathe_body("PlumeInner_%d" % i, PLUME_PROFILE, slot + Vector3(1.15, 0.0, 0.0), plume_inner_mat, 16, Vector3(0.0, 180.0, 0.0))
		var base_i := Vector3(2.6, 0.42, 0.42)
		pi.scale = base_i
		pi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_plumes.append({"node": pi, "base": base_i, "speed": 30.0 + float(i) * 4.0, "phase": 0.6 + float(i) * 2.1})

	var engine_light := OmniLight3D.new()
	engine_light.name = "EngineLight"
	engine_light.position = Vector3(25.5, 0.4, 2.6)
	engine_light.light_color = Color(0.45, 0.75, 1.0)
	engine_light.light_energy = 3.0
	engine_light.omni_range = 14.0
	engine_light.omni_attenuation = 1.4
	engine_light.shadow_enabled = false
	_hull_root.add_child(engine_light)

	_build_reactor()


func _build_reactor() -> void:
	_reactor_root = Node3D.new()
	_reactor_root.name = "Reactor"
	_reactor_root.position = REACTOR_LOCAL
	# A compact belly unit rather than a billboard-sized weak point; the root is
	# scaled here and re-applied with the pulse in _update_reactor().
	_reactor_root.scale = Vector3(REACTOR_SCALE, REACTOR_SCALE / 1.45, REACTOR_SCALE)
	_hull_root.add_child(_reactor_root)

	var armor := _make_metal(Color(0.11, 0.13, 0.17), 0.82, 0.34)
	var dark := _make_metal(Color(0.04, 0.045, 0.065), 0.72, 0.46)

	# Faceted armored bay frame: segmented octagonal shroud around the drum,
	# echoing the concept inset (hex bay, glowing core, cyan containment ring).
	var shroud := CylinderMesh.new()
	shroud.top_radius = 2.30
	shroud.bottom_radius = 2.55
	shroud.height = 0.72
	shroud.radial_segments = 8
	shroud.rings = 1
	_add_mesh(_reactor_root, "ReactorShroud", shroud, armor, Vector3(0.0, 0.0, 0.05), Vector3(90.0, 0.0, 22.5))

	# Dark recessed cavity behind the core so the bay reads inset, not stuck on.
	var cavity := CylinderMesh.new()
	cavity.top_radius = 1.95
	cavity.bottom_radius = 2.15
	cavity.height = 0.90
	cavity.radial_segments = 8
	cavity.rings = 1
	_add_mesh(_reactor_root, "ReactorCavity", cavity, dark, Vector3(0.0, 0.0, 0.18), Vector3(90.0, 0.0, 22.5))

	# Cyan containment ring (turns amber in phase two).
	_reactor_ring_mat = _make_glow(_reactor_ring_color, 3.2)
	var outer_ring := TorusMesh.new()
	outer_ring.inner_radius = 1.50
	outer_ring.outer_radius = 1.82
	outer_ring.rings = 28
	outer_ring.ring_segments = 10
	_add_mesh(_reactor_root, "ReactorRingOuter", outer_ring, _reactor_ring_mat, Vector3(0.0, 0.0, 0.62), Vector3(90.0, 0.0, 0.0))

	# Magenta inner ring hugging the core.
	var inner_ring_mat := _make_glow(Color(1.0, 0.18, 0.64), 3.4)
	var inner_ring := TorusMesh.new()
	inner_ring.inner_radius = 1.10
	inner_ring.outer_radius = 1.30
	inner_ring.rings = 24
	inner_ring.ring_segments = 10
	_add_mesh(_reactor_root, "ReactorRingInner", inner_ring, inner_ring_mat, Vector3(0.0, 0.0, 0.82), Vector3(90.0, 0.0, 0.0))

	# Glowing core + white-hot centre.
	_reactor_core_mat = _make_glow(_reactor_core_color, 6.0)
	var core_mesh := SphereMesh.new()
	core_mesh.radius = 1.08
	core_mesh.height = 2.16
	core_mesh.radial_segments = 24
	core_mesh.rings = 12
	var core := _add_mesh(_reactor_root, "ReactorCore", core_mesh, _reactor_core_mat, Vector3(0.0, 0.0, 0.52), Vector3.ZERO)
	core.scale = Vector3(1.0, 1.0, 0.62)

	_reactor_hot_mat = _make_glow(_reactor_hot_color, 9.0)
	var hot_mesh := SphereMesh.new()
	hot_mesh.radius = 0.52
	hot_mesh.height = 1.04
	hot_mesh.radial_segments = 20
	hot_mesh.rings = 10
	var hot := _add_mesh(_reactor_root, "ReactorHotCore", hot_mesh, _reactor_hot_mat, Vector3(0.0, 0.0, 0.95), Vector3.ZERO)
	hot.scale = Vector3(1.0, 1.0, 0.7)

	# Framing shield plates that blow off in phase two.
	var shutter_specs: Array = [
		["ShutterTop", Vector3(3.7, 0.85, 0.55), Vector3(0.0, 1.88, 0.55)],
		["ShutterBottom", Vector3(3.7, 0.85, 0.55), Vector3(0.0, -1.88, 0.55)],
		["ShutterLeft", Vector3(0.85, 3.0, 0.55), Vector3(2.02, 0.0, 0.5)],
		["ShutterRight", Vector3(0.85, 3.0, 0.55), Vector3(-2.02, 0.0, 0.5)],
	]
	for spec in shutter_specs:
		var box := BoxMesh.new()
		box.size = spec[1]
		var plate := _add_mesh(_reactor_root, String(spec[0]), box, armor, spec[2], Vector3.ZERO)
		_reactor_shutters.append(plate)

	_reactor_light = OmniLight3D.new()
	_reactor_light.name = "ReactorLight"
	_reactor_light.position = Vector3(0.0, 0.0, 3.2)
	_reactor_light.light_color = Color(1.0, 0.26, 0.68)
	_reactor_light.light_energy = 4.0
	_reactor_light.omni_range = 18.0
	_reactor_light.omni_attenuation = 1.3
	_reactor_light.shadow_enabled = false
	_reactor_root.add_child(_reactor_light)

	# Weak-point hit area (kept at z = 0 so 2D bullets on the gameplay plane hit it).
	_reactor_hp = BossHardpoint.new()
	_reactor_hp.name = "ReactorHardpoint"
	_reactor_hp.boss = self
	_reactor_hp.kind = "reactor"
	_reactor_hp.hp = 1
	_reactor_hp.max_hp = 1
	# Scaled to match the visual hull at every resolution/aspect ratio. The
	# hardpoint Area and its CollisionShape3D are direct children of the boss /
	# hardpoint because Godot ignores collision shapes nested deeper.
	_reactor_hp.position = Vector3(REACTOR_LOCAL.x, REACTOR_LOCAL.y * 1.45, 0.0) * _scale
	var rshape := BoxShape3D.new()
	rshape.size = Vector3(2.4, 2.2 * 1.45, 5.0) * _scale
	var rcol := CollisionShape3D.new()
	rcol.shape = rshape
	_reactor_hp.add_child(rcol)
	add_child(_reactor_hp)


func _build_turrets() -> void:
	# Turret origins sit 0.45 above the deck (the turret adds a pedestal below
	# its mount ring): forward deck top ~1.96, raised mid deck top ~3.75.
	var specs: Array = [
		{"pos": Vector3(-7.5, 2.41, 0.0), "delay": 0.5},
		{"pos": Vector3(2.2, 4.20, 0.0), "delay": 1.1},
	]
	for i in range(specs.size()):
		var turret := BossTurret.new()
		turret.name = "Turret_%d" % i
		turret.boss = self
		turret.turret_index = i
		turret.hp = turret_hp
		turret.max_hp = turret_hp
		turret.initial_cooldown = float(specs[i]["delay"])
		turret.position = specs[i]["pos"]
		_hull_root.add_child(turret)
		turret.set_active(false)
		_turrets.append(turret)


func _build_collision() -> void:
	# Hull boxes leave clear vertical corridors (in hull-local units) so a bullet
	# aimed at a hardpoint overlaps that hardpoint only, never the armor:
	#   forward turret  x [-9.65, -6.15], y >= 1.96
	#   mid turret      x [ 0.05,  4.55], y >= 3.75 (open from the left over the
	#                   lower mid deck; the bridge tower starts further aft)
	#   reactor         x [-4.20, -1.80], y <= -1.70
	_add_box_shape("HullCore", Vector3(36.0, 3.0, 5.0), Vector3(1.0, 0.0, 0.0))
	_add_box_shape("UpperForward", Vector3(7.25, 1.0, 5.0), Vector3(-13.375, 2.0, 0.0))
	_add_box_shape("UpperMid", Vector3(11.65, 1.9, 5.0), Vector3(-0.225, 2.45, 0.0))
	_add_box_shape("UpperAft", Vector3(14.45, 2.25, 5.0), Vector3(11.775, 2.625, 0.0))
	_add_box_shape("BellyForward", Vector3(11.95, 1.6, 5.0), Vector3(-11.025, -1.8, 0.0))
	_add_box_shape("BellyAft", Vector3(19.95, 2.0, 5.0), Vector3(9.025, -2.0, 0.0))
	_add_box_shape("ProwShape", Vector3(5.4, 1.8, 4.0), Vector3(-20.6, 0.12, 0.0))
	_add_box_shape("ProwMidShape", Vector3(3.2, 2.6, 4.0), Vector3(-16.4, 0.10, 0.0))
	_add_box_shape("SternShape", Vector3(4.6, 3.0, 5.0), Vector3(21.0, 0.30, 0.0))
	_add_box_shape("BridgeShape", Vector3(3.8, 2.2, 4.0), Vector3(9.6, 4.30, 0.0))


func _add_box_shape(shape_name: String, size: Vector3, pos: Vector3) -> void:
	var shape := BoxShape3D.new()
	shape.size = Vector3(size.x * _scale, size.y * _scale * 1.45, size.z * _scale)
	var col := CollisionShape3D.new()
	col.name = shape_name
	col.shape = shape
	col.position = Vector3(pos.x * _scale, pos.y * _scale * 1.45, pos.z * _scale)
	add_child(col)


# ---------------------------------------------------------------------------
# Frame updates
# ---------------------------------------------------------------------------

func _process(delta: float) -> void:
	if _dead:
		return
	if _dying:
		_process_death(delta)
		return

	_time += delta
	_update_entry(delta)
	_update_flash(delta)
	_update_reactor(delta)
	_update_plumes()

	if not _entered:
		return

	# Gentle hover so the weak point drifts a little and stays lively to aim at.
	global_position.y = _anchor.y + sin(_time * 0.85) * 0.5 * _scale
	global_position.x = _anchor.x
	global_position.z = 0.0

	_update_orb_volley(delta)


func _update_entry(delta: float) -> void:
	if _entered:
		return
	# Stage one: a cloaked flyover sweeping left-to-right past the player.
	if not _flyover_done:
		_flyover_time += delta
		var ft: float = clampf(_flyover_time / maxf(flyover_duration, 0.05), 0.0, 1.0)
		if cinematic_intro:
			# Sweep right-to-left (nose first) behind the skyline, high up.
			global_position.x = lerpf(_start_x + 20.0 * _scale, _flyover_start_x - 20.0 * _scale, ft)
			global_position.y = _anchor.y + 7.0 * _scale
			global_position.z = -34.0
		else:
			global_position.x = lerpf(_flyover_start_x, _start_x, ft)
			global_position.y = _anchor.y
			global_position.z = 0.0
		if ft >= 1.0:
			_flyover_done = true
			_enter_time = 0.0
			# Stage two: decloak off the right edge and slide into station.
			_set_cloaked(false)
		return
	_enter_time += delta
	var t: float = clampf(_enter_time / maxf(enter_duration, 0.1), 0.0, 1.0)
	var eased: float = 1.0 - pow(1.0 - t, 3.0)
	global_position.x = lerpf(_start_x, _anchor.x, eased)
	global_position.y = _anchor.y
	global_position.z = 0.0
	if t >= 1.0:
		_entered = true
		_orb_timer = 1.0
		for turret in _turrets:
			if is_instance_valid(turret) and turret.alive:
				turret.set_active(true)


func _update_flash(delta: float) -> void:
	if _hull_flash > 0.0:
		_hull_flash = maxf(_hull_flash - delta * (1.0 / 0.09), 0.0)
		for mat in _flash_mats:
			if mat:
				mat.set_shader_parameter("flash", _hull_flash)


func _update_reactor(delta: float) -> void:
	_reactor_flash = maxf(_reactor_flash - delta * 5.0, 0.0)
	_reactor_time += delta * (1.0 if phase == 1 else 1.7)
	var pulse: float = 0.5 + 0.5 * sin(_reactor_time * 4.2)
	var base_energy: float = 2.5 if phase == 1 else 3.0
	_set_glow(_reactor_core_mat, _reactor_core_color, base_energy * (0.8 + 0.45 * pulse) + _reactor_flash * 4.0)
	if _reactor_hot_mat:
		var hot_base: float = 3.2 if phase == 1 else 4.0
		_set_glow(_reactor_hot_mat, _reactor_hot_color, hot_base * (0.85 + 0.35 * pulse) + _reactor_flash * 5.0)
	if _reactor_light:
		var light_base: float = 3.4 if phase == 1 else 6.0
		_reactor_light.light_energy = light_base * (0.8 + 0.4 * pulse) + _reactor_flash * 5.0
	if _reactor_root:
		var s: float = REACTOR_SCALE * (1.0 + 0.035 * sin(_reactor_time * 4.2) + _reactor_flash * 0.07)
		_reactor_root.scale = Vector3(s, s / 1.45, s)


func _update_plumes() -> void:
	for p in _plumes:
		var node: MeshInstance3D = p["node"]
		if node == null or not is_instance_valid(node):
			continue
		var base: Vector3 = p["base"]
		var speed: float = float(p["speed"])
		var ph: float = float(p["phase"])
		var f: float = 1.0 + 0.06 * sin(_time * speed + ph)
		var fw: float = 1.0 + 0.035 * sin(_time * speed * 1.7 + ph)
		node.scale = Vector3(base.x * f, base.y * fw, base.z * fw)


func _update_orb_volley(delta: float) -> void:
	if phase < 2:
		return
	_orb_timer -= delta
	if _orb_timer > 0.0:
		return
	_orb_timer = orb_interval_phase_two
	_fire_orb_fan()


func _fire_orb_fan() -> void:
	if _cloaked:
		return
	var root := _get_root()
	if root == null:
		return
	var player := root.get_node_or_null("Player") as Node3D
	if player == null or not is_instance_valid(player):
		return
	var st: Variant = player.get("state")
	if st != null and int(st) != 0:
		return
	var port_world: Vector3 = _hull_root.to_global(Vector3(-11.0, -2.3, 0.0))
	var to_player := Vector3(player.global_position.x - port_world.x, player.global_position.y - port_world.y, 0.0)
	if to_player.length_squared() < 0.01:
		return
	var base_angle: float = atan2(to_player.y, to_player.x)
	var count: int = 5
	for i in range(count):
		var a: float = base_angle + deg_to_rad(lerpf(-34.0, 34.0, float(i) / float(count - 1)))
		var bullet := enemy_bullet_scene.instantiate()
		bullet.direction = Vector3(cos(a), sin(a), 0.0)
		bullet.speed = 17.0
		bullet.damage = 1
		root.add_child(bullet)
		bullet.global_position = Vector3(port_world.x, port_world.y, 0.0)
	Sfx.play_enemy_laser(self)


# ---------------------------------------------------------------------------
# Damage handling
# ---------------------------------------------------------------------------

func take_damage(amount: int) -> void:
	if _cloaked or _dying or _dead or amount <= 0:
		return
	# Missile / blast kills are clamped: chipping the capital ship takes work.
	var dmg: int = amount if amount <= 40 else 10
	_apply_hull_damage(dmg)


func damage_hardpoint(hp: BossHardpoint, amount: int) -> void:
	if _cloaked or _dying or _dead or amount <= 0:
		return
	if hp == null or not is_instance_valid(hp) or not hp.alive:
		return
	if hp.kind == "reactor":
		var mult: float = reactor_multiplier_phase_two if phase >= 2 else reactor_multiplier
		var dmg: int = maxi(1, int(round(float(amount) * mult)))
		_apply_hull_damage(dmg)
		_reactor_flash = 1.0
		Sfx.play_hit(self)
	elif hp.kind == "turret":
		var turret: BossTurret = hp.turret as BossTurret
		if turret != null and is_instance_valid(turret):
			turret.take_hardpoint_hit(amount)
			hp.hp = turret.hp
		else:
			hp.hp -= amount
		if hp.hp <= 0:
			_destroy_turret(hp)
		else:
			Sfx.play_hit(self)


func _apply_hull_damage(dmg: int) -> void:
	if _dying or _dead:
		return
	hull_hp = maxi(hull_hp - dmg, 0)
	_hull_flash = 1.0
	if hull_hp <= 0:
		_die()
		return
	if phase == 1 and float(hull_hp) <= float(max_hull_hp) * phase_two_threshold:
		_enter_phase_two()


## Debug helper (F9 menu): instantly kill the boss, bypassing damage clamps.
func debug_kill() -> void:
	if _dying or _dead:
		return
	_cloaked = false
	_apply_hull_damage(999999)


func _destroy_turret(hp: BossHardpoint) -> void:
	var turret: BossTurret = hp.turret as BossTurret
	var pos := hp.global_position + Vector3(0.0, 1.0 * _scale, 0.0)
	if turret != null and is_instance_valid(turret):
		pos = turret.global_position + Vector3(0.0, 1.0 * _scale, 0.0)
		turret.break_apart()
	hp.disable()
	var root := _get_root()
	if root != null:
		ExplosionVFX.spawn(root, pos, 1.05)
		ExplosionVFX.spawn(root, pos + Vector3(randf_range(-1.3, 1.3), randf_range(0.2, 0.9), 0.6), 0.7)
		ExplosionVFX.spawn(root, pos + Vector3(randf_range(-1.6, 1.6), randf_range(-0.3, 0.5), 0.6), 0.55)
		if root.has_method("add_score"):
			root.add_score(turret_score)
	Sfx.play_explosion(self, false)


func _enter_phase_two() -> void:
	phase = 2
	_orb_timer = 0.7
	var root := _get_root()
	var rpos := _reactor_world_pos()
	for shutter in _reactor_shutters:
		if is_instance_valid(shutter):
			shutter.visible = false
	if root != null:
		ExplosionVFX.spawn(root, rpos, 1.4)
		ExplosionVFX.spawn(root, rpos + Vector3(randf_range(-0.9, 0.9), randf_range(-0.6, 0.8), 0.6), 0.9)
	# The core goes white-hot; the containment ring shifts cyan -> amber.
	_reactor_core_color = Color(1.0, 0.42, 0.72)
	_reactor_hot_color = Color(1.0, 0.94, 0.98)
	_reactor_ring_color = Color(1.0, 0.62, 0.22)
	_set_glow(_reactor_core_mat, _reactor_core_color, 3.0)
	_set_glow(_reactor_hot_mat, _reactor_hot_color, 4.0)
	_set_glow(_reactor_ring_mat, _reactor_ring_color, 3.2)
	if _reactor_light:
		_reactor_light.light_color = Color(1.0, 0.55, 0.34)
	for turret in _turrets:
		if is_instance_valid(turret) and turret.alive:
			turret.set_phase(2)
	Sfx.play_explosion(self, true)


func _reactor_world_pos() -> Vector3:
	var p: Vector3 = _hull_root.to_global(Vector3(REACTOR_LOCAL.x, REACTOR_LOCAL.y, 0.0))
	p.z = 2.0
	return p


func _on_body_entered(body: Node3D) -> void:
	if _cloaked or _dying or _dead:
		return
	if body.name == "Player" and body.has_method("take_hit"):
		body.take_hit(1)


# ---------------------------------------------------------------------------
# Death sequence
# ---------------------------------------------------------------------------

func _die() -> void:
	if _dying or _dead:
		return
	_dying = true
	hull_hp = 0
	for turret in _turrets:
		if is_instance_valid(turret) and turret.has_method("break_apart"):
			turret.break_apart()
	if _reactor_hp != null and is_instance_valid(_reactor_hp):
		_reactor_hp.disable()
	monitoring = false
	set_deferred("monitorable", false)
	set_deferred("monitoring", false)

	_death_timer = 0.0
	_death_burst_timer = 0.0
	_death_bursts_left = 16
	_death_finalized = false
	_death_linger = 0.0

	var root := _get_root()
	if root != null and root.has_method("add_score"):
		root.add_score(score_value)
	var c := global_position
	c.z = 2.0
	if root != null:
		ExplosionVFX.spawn_white(root, c, 2.4)
	Sfx.play_explosion(self, true)
	defeated.emit()


func _process_death(delta: float) -> void:
	_death_timer += delta
	_update_plumes()

	if not _death_finalized:
		_death_burst_timer -= delta
		if _death_bursts_left > 0 and _death_burst_timer <= 0.0:
			_death_bursts_left -= 1
			_death_burst_timer = randf_range(0.06, 0.15)
			var root := _get_root()
			if root != null:
				var local := Vector3(randf_range(-21.0, 21.0), randf_range(-4.4, 4.0), 0.0)
				var pos: Vector3 = _hull_root.to_global(local)
				pos.z = randf_range(1.5, 3.5)
				ExplosionVFX.spawn(root, pos, randf_range(0.85, 1.7))
			if _death_bursts_left % 3 == 0:
				Sfx.play_explosion(self, _death_bursts_left % 6 == 0)
		# The wounded hull lists and sinks while it breaks apart.
		global_position.y -= delta * (0.6 + _death_timer * 1.4) * _scale
		_hull_root.rotation.z = lerp_angle(_hull_root.rotation.z, deg_to_rad(-5.0), minf(delta * 1.2, 1.0))
		if _death_bursts_left <= 0:
			_death_finalized = true
			_death_linger = 0.0
			var root := _get_root()
			var c := global_position
			c.z = 2.0
			if root != null:
				ExplosionVFX.spawn_white(root, c, 3.1)
				for i in range(6):
					var off := Vector3(
						randf_range(-19.0, 19.0) * _scale,
						randf_range(-3.4, 3.2) * _scale,
						1.5
					)
					ExplosionVFX.spawn(root, c + off, randf_range(1.4, 2.3))
			Sfx.play_explosion(self, true)
	else:
		_death_linger += delta
		if _death_linger >= 0.35:
			_dead = true
			queue_free()


# ---------------------------------------------------------------------------
# Helpers
# ---------------------------------------------------------------------------

func _get_root() -> Node:
	return get_tree().current_scene if get_tree().current_scene else get_parent()


func _make_metal(color: Color, metallic: float, roughness: float) -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.albedo_color = color
	mat.metallic = metallic
	mat.roughness = roughness
	return mat


func _make_glow(color: Color, energy: float) -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.emission_enabled = true
	_set_glow(mat, color, energy)
	return mat


## Unshaded materials render albedo only, so brightness is pushed into an HDR
## albedo (which also feeds bloom) and the emission fields are kept in sync.
func _set_glow(mat: StandardMaterial3D, color: Color, energy: float) -> void:
	if mat == null:
		return
	var m: float = clampf(energy * 0.42, 0.0, 2.2)
	mat.albedo_color = Color(color.r * m, color.g * m, color.b * m, 1.0)
	mat.emission = color
	mat.emission_energy_multiplier = energy


func _make_plume_mat(core: Color, edge: Color, intensity: float, diamonds: float, diamond_strength: float, flicker: float, seed: float) -> ShaderMaterial:
	var mat := ShaderMaterial.new()
	mat.shader = ShipPalette.PLUME_SHADER
	mat.set_shader_parameter("core_color", core)
	mat.set_shader_parameter("edge_color", edge)
	mat.set_shader_parameter("intensity", intensity)
	mat.set_shader_parameter("diamond_count", diamonds)
	mat.set_shader_parameter("diamond_strength", diamond_strength)
	mat.set_shader_parameter("flicker_speed", flicker)
	mat.set_shader_parameter("seed", seed)
	return mat


func _add_mesh(parent: Node3D, mesh_name: String, mesh: Mesh, mat: Material, pos: Vector3, rot_deg: Vector3) -> MeshInstance3D:
	var inst := MeshInstance3D.new()
	inst.name = mesh_name
	inst.mesh = mesh
	inst.position = pos
	inst.rotation_degrees = rot_deg
	inst.material_override = mat
	parent.add_child(inst)
	return inst
