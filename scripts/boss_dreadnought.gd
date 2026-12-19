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
const REACTOR_LOCAL := Vector3(-3.0, -2.8, 4.3)

@export var max_hull_hp: int = 220
@export var reactor_multiplier: float = 2.0
@export var reactor_multiplier_phase_two: float = 3.25
@export var phase_two_threshold: float = 0.5
@export var turret_hp: int = 8
@export var flyover_duration: float = 2.6
@export var enter_duration: float = 3.2
@export var turret_score: int = 500
@export var score_value: int = 10000
@export var orb_interval_phase_two: float = 2.1
@export var enemy_bullet_scene: PackedScene = preload("res://scenes/enemy_bullet.tscn")

var hull_hp: int = 220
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
	visible = not cloaked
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
		rect.x + view_w * 0.54,
		center_y + view_h * 0.13,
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
	_hull_root.scale = Vector3.ONE * _scale
	add_child(_hull_root)

	_palette = ShipPalette.new(
		Color(0.21, 0.23, 0.29),
		Color(0.075, 0.082, 0.115),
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

	# ---- Main gunmetal hull (nose at -X, stern at +X) ----
	builder.add_lofted_body("MainHull", [
		{"x": -23.0, "y": 0.15, "h": 0.36, "w": 0.6, "top_bevel": 0.5, "bot_bevel": 0.5, "chine_h": 0.45},
		{"x": -20.5, "y": 0.12, "h": 1.25, "w": 2.0, "top_bevel": 0.46, "bot_bevel": 0.56, "chine_h": 0.44},
		{"x": -16.0, "y": 0.10, "h": 2.25, "w": 3.6, "top_bevel": 0.44, "bot_bevel": 0.58, "chine_h": 0.44},
		{"x": -10.0, "y": 0.12, "h": 3.35, "w": 5.6, "top_bevel": 0.42, "bot_bevel": 0.58, "chine_h": 0.42},
		{"x":  -3.0, "y": 0.18, "h": 4.35, "w": 7.2, "top_bevel": 0.40, "bot_bevel": 0.58, "chine_h": 0.42},
		{"x":   5.0, "y": 0.22, "h": 5.20, "w": 8.4, "top_bevel": 0.40, "bot_bevel": 0.58, "chine_h": 0.42},
		{"x":  13.0, "y": 0.28, "h": 5.60, "w": 8.8, "top_bevel": 0.42, "bot_bevel": 0.58, "chine_h": 0.42},
		{"x":  19.5, "y": 0.32, "h": 5.20, "w": 7.6, "top_bevel": 0.46, "bot_bevel": 0.58, "chine_h": 0.44},
		{"x":  23.5, "y": 0.35, "h": 3.80, "w": 5.6, "top_bevel": 0.52, "bot_bevel": 0.6, "chine_h": 0.46},
	], Vector3.ZERO, _palette.primary_mat, Vector3.ZERO, true)

	# ---- Dark belly keel ----
	builder.add_lofted_body("BellyKeel", [
		{"x": -17.5, "y": -0.90, "h": 0.70, "w": 2.8, "top_bevel": 0.8, "bot_bevel": 0.5, "chine_h": 0.4},
		{"x": -10.0, "y": -1.30, "h": 1.25, "w": 4.6, "top_bevel": 0.8, "bot_bevel": 0.5, "chine_h": 0.4},
		{"x":  -1.0, "y": -1.55, "h": 1.60, "w": 6.2, "top_bevel": 0.8, "bot_bevel": 0.52, "chine_h": 0.4},
		{"x":   9.0, "y": -1.60, "h": 1.65, "w": 6.6, "top_bevel": 0.8, "bot_bevel": 0.52, "chine_h": 0.4},
		{"x":  17.5, "y": -1.45, "h": 1.25, "w": 5.4, "top_bevel": 0.8, "bot_bevel": 0.54, "chine_h": 0.4},
		{"x":  22.0, "y": -1.10, "h": 0.70, "w": 4.0, "top_bevel": 0.8, "bot_bevel": 0.56, "chine_h": 0.4},
	], Vector3.ZERO, _palette.secondary_mat, Vector3.ZERO, true)

	# ---- Armored prow ram under the nose ----
	builder.add_lofted_body("ProwRam", [
		{"x": -24.2, "y": -0.55, "h": 0.22, "w": 0.5, "top_bevel": 0.5, "bot_bevel": 0.5, "chine_h": 0.5},
		{"x": -21.0, "y": -0.62, "h": 0.65, "w": 1.6, "top_bevel": 0.55, "bot_bevel": 0.5, "chine_h": 0.45},
		{"x": -16.0, "y": -0.70, "h": 0.95, "w": 3.2, "top_bevel": 0.62, "bot_bevel": 0.52, "chine_h": 0.42},
		{"x": -12.0, "y": -0.75, "h": 0.80, "w": 3.8, "top_bevel": 0.72, "bot_bevel": 0.56, "chine_h": 0.4},
	], Vector3.ZERO, _palette.dark_frame_mat, Vector3.ZERO, false)

	# ---- Dorsal superstructure & command tower ----
	builder.add_box("DeckArmor_A", Vector3(19.0, 0.80, 5.4), Vector3(4.0, 2.75, 0.0), _palette.primary_mat)
	builder.add_box("DeckArmor_B", Vector3(12.0, 0.60, 4.2), Vector3(7.0, 3.45, 0.0), _palette.secondary_mat)
	builder.add_box("CommandTower", Vector3(3.8, 1.50, 3.6), Vector3(9.6, 4.40, 0.0), _palette.primary_mat)
	builder.add_box("BridgeCap", Vector3(2.8, 0.50, 2.8), Vector3(9.6, 5.30, 0.0), _palette.secondary_mat)
	builder.add_box("BridgeWindows", Vector3(2.1, 0.20, 0.16), Vector3(8.65, 5.10, 1.46), cyan_glow)
	builder.add_box("BridgeWindowsFront", Vector3(0.16, 0.20, 2.0), Vector3(7.72, 5.10, 0.0), cyan_glow)
	builder.add_box("ForeBridge", Vector3(4.4, 0.55, 3.2), Vector3(-3.2, 3.35, 0.0), _palette.secondary_mat)
	builder.add_box("ForeBridgeStrip", Vector3(3.4, 0.14, 0.12), Vector3(-3.2, 3.44, 1.68), magenta_glow)

	# VLS / vent cells along the forward deck.
	for i in range(4):
		builder.add_box("VlsCell_%d" % i, Vector3(0.72, 0.46, 2.2), Vector3(-4.9 + float(i) * 1.02, 3.28, 0.0), _palette.dark_frame_mat)
		builder.add_box("VlsGlow_%d" % i, Vector3(0.34, 0.1, 0.3), Vector3(-4.9 + float(i) * 1.02, 3.54, 1.0), cyan_glow)

	# Vent blister behind the forward turret.
	builder.add_box("VentBlister", Vector3(2.4, 0.5, 3.2), Vector3(-11.0, 1.95, 0.0), _palette.secondary_mat)

	# Mast, antennas, and beacon on the command tower.
	builder.add_cylinder("Mast", 0.06, 0.09, 1.8, Vector3(11.0, 5.15, 0.0), _palette.dark_frame_mat)
	builder.add_box("MastCrossbar", Vector3(1.2, 0.08, 0.08), Vector3(11.0, 5.72, 0.0), _palette.dark_frame_mat)
	builder.add_sphere("MastBeacon", 0.13, Vector3.ONE, Vector3(11.0, 6.05, 0.0), magenta_glow)
	builder.add_cylinder("Antenna_A", 0.035, 0.06, 1.35, Vector3(5.2, 4.4, 0.8), _palette.dark_frame_mat)
	builder.add_cylinder("Antenna_B", 0.035, 0.06, 1.1, Vector3(3.9, 4.25, -0.9), _palette.dark_frame_mat)

	# ---- Flank armor plates on the camera-facing side (+Z) ----
	builder.add_box("FlankPlate_A", Vector3(5.0, 1.10, 0.42), Vector3(-6.5, 0.35, 3.25), _palette.secondary_mat)
	builder.add_box("FlankPlate_B", Vector3(5.4, 1.30, 0.46), Vector3(1.0, 0.50, 3.95), _palette.primary_mat)
	builder.add_box("FlankPlate_C", Vector3(5.8, 1.40, 0.46), Vector3(9.0, 0.60, 4.35), _palette.secondary_mat)
	builder.add_box("FlankPlate_D", Vector3(4.6, 1.20, 0.42), Vector3(16.5, 0.60, 4.05), _palette.primary_mat)
	builder.add_box("FlankPlate_E", Vector3(4.0, 0.70, 0.36), Vector3(-14.0, 0.15, 2.25), _palette.secondary_mat)

	# ---- Cyan & magenta emissive strips ----
	builder.add_box("Strip_Lower_Magenta_A", Vector3(5.0, 0.13, 0.1), Vector3(-6.5, -0.85, 3.52), magenta_glow)
	builder.add_box("Strip_Lower_Cyan_B", Vector3(5.5, 0.13, 0.1), Vector3(1.0, -0.95, 4.24), cyan_glow)
	builder.add_box("Strip_Lower_Magenta_C", Vector3(5.8, 0.13, 0.1), Vector3(9.0, -1.0, 4.64), magenta_glow)
	builder.add_box("Strip_Lower_Cyan_D", Vector3(4.6, 0.13, 0.1), Vector3(16.5, -0.95, 4.32), cyan_glow)
	builder.add_box("Strip_Upper_Cyan_A", Vector3(4.2, 0.12, 0.1), Vector3(-5.5, 0.85, 3.42), cyan_glow)
	builder.add_box("Strip_Upper_Cyan_B", Vector3(4.8, 0.12, 0.1), Vector3(8.5, 0.95, 4.62), cyan_glow)
	builder.add_box("Strip_Prow_Magenta", Vector3(3.6, 0.12, 0.1), Vector3(-14.5, 0.42, 2.42), magenta_glow)
	builder.add_box("Strip_Belly_Cyan", Vector3(7.0, 0.1, 0.1), Vector3(8.0, -2.18, 3.95), cyan_glow)
	builder.add_box("Strip_Belly_Magenta", Vector3(5.0, 0.1, 0.1), Vector3(-8.0, -1.7, 2.95), magenta_glow)
	builder.add_box("Prow_Chevron", Vector3(0.14, 1.0, 0.14), Vector3(-19.0, 0.2, 0.63), cyan_glow, Vector3(0.0, 0.0, 35.0))

	# ---- Running lights / windows along the flank ----
	var lights: Array = [
		[-12.0, 0.35, 2.50, 0], [-11.1, 0.55, 2.66, 1], [-9.0, 0.72, 3.10, 0], [-8.1, 0.78, 3.16, 2],
		[-4.0, 0.55, 3.52, 0], [-3.2, 0.76, 3.62, 0], [-1.0, 0.45, 3.92, 1], [0.2, 0.70, 4.12, 2],
		[3.5, 0.50, 4.22, 0], [4.4, 0.76, 4.28, 0], [6.0, 0.50, 4.36, 1], [7.0, 0.80, 4.42, 0],
		[10.5, 0.45, 4.50, 2], [11.6, 0.72, 4.54, 0], [14.0, 0.50, 4.26, 1], [15.0, 0.76, 4.20, 0],
		[18.5, 0.50, 3.88, 0], [19.5, 0.35, 3.74, 2],
	]
	for i in range(lights.size()):
		var d: Array = lights[i]
		var mat: Material = cyan_glow
		if int(d[3]) == 1:
			mat = magenta_glow
		elif int(d[3]) == 2:
			mat = amber_glow
		builder.add_box("Window_%d" % i, Vector3(0.58, 0.16, 0.12), Vector3(float(d[0]), float(d[1]), float(d[2])), mat)

	# ---- Stern engine block & orange-violet thrusters ----
	builder.add_box("EngineBlock", Vector3(2.2, 3.2, 6.2), Vector3(22.2, 0.4, 0.0), _palette.dark_frame_mat)
	builder.add_box("EngineBlockStripe", Vector3(0.16, 0.6, 5.0), Vector3(23.35, 1.4, 0.0), magenta_glow)

	var nozzle_profile := [
		Vector2(0.00, 0.52),
		Vector2(0.35, 0.60),
		Vector2(0.70, 0.74),
		Vector2(0.95, 0.86),
		Vector2(1.05, 0.80),
	]
	var plume_outer_mat := _make_plume_mat(
		Color(1.0, 0.80, 0.42),
		Color(0.55, 0.24, 1.0),
		1.05, 3.2, 0.55, 28.0, 0.1
	)
	var plume_inner_mat := _make_plume_mat(
		Color(1.0, 0.95, 0.86),
		Color(0.85, 0.40, 1.0),
		1.25, 2.4, 0.30, 40.0, 0.37
	)

	var nozzles_z: Array[float] = [-2.1, 0.0, 2.1]
	for i in range(nozzles_z.size()):
		var z: float = nozzles_z[i]
		builder.add_lathe_body("Nozzle_%d" % i, nozzle_profile, Vector3(22.8, 0.4, z), _palette.secondary_mat, 18)
		var po := builder.add_lathe_body("PlumeOuter_%d" % i, PLUME_PROFILE, Vector3(24.0, 0.4, z), plume_outer_mat, 18, Vector3(0.0, 180.0, 0.0))
		# Compact flames: short and narrow so the stern doesn't dominate the view.
		var base_o := Vector3(4.4, 0.80, 0.80)
		po.scale = base_o
		po.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_plumes.append({"node": po, "base": base_o, "speed": 22.0 + float(i) * 3.5, "phase": float(i) * 1.7})
		var pi := builder.add_lathe_body("PlumeInner_%d" % i, PLUME_PROFILE, Vector3(24.0, 0.4, z), plume_inner_mat, 16, Vector3(0.0, 180.0, 0.0))
		var base_i := Vector3(2.8, 0.42, 0.42)
		pi.scale = base_i
		pi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_plumes.append({"node": pi, "base": base_i, "speed": 30.0 + float(i) * 4.0, "phase": 0.6 + float(i) * 2.1})

	var engine_light := OmniLight3D.new()
	engine_light.name = "EngineLight"
	engine_light.position = Vector3(25.0, 0.4, 2.6)
	engine_light.light_color = Color(1.0, 0.56, 0.30)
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
	_reactor_root.scale = Vector3.ONE * REACTOR_SCALE
	_hull_root.add_child(_reactor_root)

	var armor := _make_metal(Color(0.11, 0.13, 0.17), 0.82, 0.34)
	var dark := _make_metal(Color(0.04, 0.045, 0.065), 0.72, 0.46)

	# Armored drum housing set into the belly.
	var drum := CylinderMesh.new()
	drum.top_radius = 1.95
	drum.bottom_radius = 2.12
	drum.height = 0.95
	drum.radial_segments = 28
	drum.rings = 1
	_add_mesh(_reactor_root, "ReactorDrum", drum, dark, Vector3(0.0, 0.0, -0.25), Vector3(90.0, 0.0, 0.0))

	# Cyan containment ring (turns amber in phase two).
	_reactor_ring_mat = _make_glow(_reactor_ring_color, 3.2)
	var outer_ring := TorusMesh.new()
	outer_ring.inner_radius = 1.50
	outer_ring.outer_radius = 1.82
	outer_ring.rings = 28
	outer_ring.ring_segments = 10
	_add_mesh(_reactor_root, "ReactorRingOuter", outer_ring, _reactor_ring_mat, Vector3(0.0, 0.0, 0.42), Vector3(90.0, 0.0, 0.0))

	# Magenta inner ring hugging the core.
	var inner_ring_mat := _make_glow(Color(1.0, 0.18, 0.64), 3.4)
	var inner_ring := TorusMesh.new()
	inner_ring.inner_radius = 1.10
	inner_ring.outer_radius = 1.30
	inner_ring.rings = 24
	inner_ring.ring_segments = 10
	_add_mesh(_reactor_root, "ReactorRingInner", inner_ring, inner_ring_mat, Vector3(0.0, 0.0, 0.68), Vector3(90.0, 0.0, 0.0))

	# Glowing core + white-hot centre.
	_reactor_core_mat = _make_glow(_reactor_core_color, 6.0)
	var core_mesh := SphereMesh.new()
	core_mesh.radius = 1.08
	core_mesh.height = 2.16
	core_mesh.radial_segments = 24
	core_mesh.rings = 12
	var core := _add_mesh(_reactor_root, "ReactorCore", core_mesh, _reactor_core_mat, Vector3(0.0, 0.0, 0.36), Vector3.ZERO)
	core.scale = Vector3(1.0, 1.0, 0.62)

	_reactor_hot_mat = _make_glow(_reactor_hot_color, 9.0)
	var hot_mesh := SphereMesh.new()
	hot_mesh.radius = 0.52
	hot_mesh.height = 1.04
	hot_mesh.radial_segments = 20
	hot_mesh.rings = 10
	var hot := _add_mesh(_reactor_root, "ReactorHotCore", hot_mesh, _reactor_hot_mat, Vector3(0.0, 0.0, 0.82), Vector3.ZERO)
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
	_reactor_hp.position = Vector3(REACTOR_LOCAL.x, REACTOR_LOCAL.y, 0.0) * _scale
	var rshape := BoxShape3D.new()
	rshape.size = Vector3(2.4, 2.2, 5.0) * _scale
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
	shape.size = size * _scale
	var col := CollisionShape3D.new()
	col.name = shape_name
	col.shape = shape
	col.position = pos * _scale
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
		_reactor_root.scale = Vector3(s, s, s)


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
