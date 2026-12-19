extends Area3D

## Final boss of the stage: the "Seraphim" -- a six-winged capital ship that
## hovers over the night canyon in the top-down phase.
##
## Look: dark armoured fuselage with forward prongs cradling a glowing eye
## (shuttered in phase 1, opened in phase 2), three pairs of slowly flapping
## blade wings with neon veins, a rotating halo above the stern, magenta
## engine plumes and a searchlight that sweeps the city under the player.
##
## Fight: cycles through readable bullet patterns instead of one repeated
## volley -- aimed fans, spiral bursts from the halo, telegraphed lance
## beams, mines that burst into rings, and walls with a drifting gap. Wing
## turrets add aimed shots on top. At half hull it enters phase 2: the eye
## opens, the screen is cleared, and every pattern gets denser/faster
## variants (counter-spirals, triple lances, bigger mine bursts) plus
## hunter escorts.
##
## HUD contract (same as the dreadnought): hull_hp / max_hull_hp / phase /
## boss_name, is_entered(), is_defeated(), get_turret_alive_flags(),
## take_damage(), damage_hardpoint().

signal defeated

const BossShotScript := preload("res://scripts/boss_shot.gd")
const BEAM_SHADER := preload("res://shaders/boss_beam.gdshader")

@export var max_hull_hp: int = 720
@export var phase_two_threshold: float = 0.5
@export var turret_hp: int = 36
@export var score_value: int = 25000

const ARENA_HALF_Z := 7.0
const Z_CENTER := -1.0
const HOME_X := 15.0
const SPAWN_X := 62.0
## Distance from the boss origin to its nose (toward -X, screen-left).
const NOSE_OFFSET := 10.0
const LEFT_EDGE_X := -62.0
## Cinematic entrance: rises out of the canyon mist with folded wings,
## unfurls them, flares the eye/halo, then the fight begins.
const INTRO_TIME := 6.6
const INTRO_RISE := 4.0
const INTRO_DEPTH := -44.0

enum Atk { FAN, SPIRAL, LANCE, MINES, GATE }

const COL_MAGENTA := Color(1.0, 0.22, 0.62)
const COL_VIOLET := Color(0.66, 0.36, 1.0)
const COL_CYAN := Color(0.35, 0.85, 1.0)
const COL_AMBER := Color(1.0, 0.66, 0.25)

var hull_hp: int = 720
var phase: int = 1
## Read by the HUD boss bar for its title.
var boss_name: String = "SERAPHIM"

var _entered: bool = false
var _dying: bool = false
var _dead: bool = false
var _time: float = 0.0
var _flash: float = 0.0

# Attack state machine.
var _atk: int = -1
var _last_atk: int = -1
var _atk_t: float = 0.0
var _atk_acc: float = 0.0
var _atk_count: int = 0
var _atk_cool: float = 1.6
var _spin: float = 0.0
var _gap_base: float = 0.0
var _lances: Array[Dictionary] = []  # {start, offset, z, node, mat, state, sfx}
var _target_z: float = 0.0
var _hold_z: bool = false
var _sfx_cool: float = 0.0

# Phase-two transition.
var _transition: float = 0.0
var _escort_timer: float = 6.0

# Death.
var _death_timer: float = 0.0
var _death_bursts_left: int = 0
var _death_burst_timer: float = 0.0
var _death_finalized: bool = false

# Visual nodes.
var _hull_root: Node3D
var _palette: ShipPalette
var _flash_mats: Array[ShaderMaterial] = []
var _turrets: Array[Dictionary] = []  # {node, alive, pivot, muzzle, cooldown}
var _wings: Array[Dictionary] = []  # {pivot, base_yaw, phase}
var _plumes: Array[Dictionary] = []
var _halo: Node3D
var _halo_emitters: Array[Node3D] = []
var _eye_mat: StandardMaterial3D
var _eye_light: OmniLight3D
var _lids: Array[Node3D] = []
var _spot: SpotLight3D
var _spot_target: Vector3 = Vector3(0.0, -50.0, 0.0)
var _vein_mat: StandardMaterial3D
var _intro_t: float = 0.0
var _intro_roared: bool = false
var _wing_fold: float = 0.0
var _halo_boost: float = 0.0


func _ready() -> void:
	add_to_group("boss")
	hull_hp = max_hull_hp
	_build_mesh()
	_build_turrets()
	_build_collision()
	body_entered.connect(_on_body_entered)


func is_entered() -> bool:
	return _entered


func is_defeated() -> bool:
	return _dying or _dead


func get_turret_count() -> int:
	return _turrets.size()


func get_turret_alive_flags() -> Array[bool]:
	var flags: Array[bool] = []
	for t in _turrets:
		flags.append(bool(t["alive"]))
	return flags


# ---------------------------------------------------------------------------
# Mesh. Inside _hull_root local +X is the nose; the root is yawed 180 deg so
# the nose points at world -X (screen-left, toward the player).
# ---------------------------------------------------------------------------

func _build_mesh() -> void:
	_hull_root = Node3D.new()
	_hull_root.name = "SeraphimHull"
	_hull_root.rotation_degrees.y = 180.0
	add_child(_hull_root)

	_palette = ShipPalette.new(
		Color(0.16, 0.16, 0.22),
		Color(0.060, 0.058, 0.090),
		COL_MAGENTA,
		Color(0.80, 0.50, 1.0)
	)
	# Dark steel hull: keep the neon in the veins/halo, not on the armour.
	for m in [_palette.primary_mat, _palette.secondary_mat]:
		m.set_shader_parameter("rim_strength", 0.18)
	_flash_mats = [_palette.primary_mat, _palette.secondary_mat, _palette.dark_frame_mat]
	_vein_mat = _make_glow(COL_MAGENTA, 4.2)
	var violet_glow := _make_glow(COL_VIOLET, 3.4)
	var gold_glow := _make_glow(COL_AMBER, 4.0)

	var b := ShipPart.new()
	b.name = "Builder"
	_hull_root.add_child(b)

	# Central fuselage.
	b.add_lofted_body("Fuselage", [
		{"x": 9.0, "y": 0.0, "h": 0.8, "w": 1.6, "top_bevel": 0.45, "bot_bevel": 0.5, "chine_h": 0.4},
		{"x": 5.5, "y": 0.0, "h": 1.7, "w": 3.4, "top_bevel": 0.45, "bot_bevel": 0.5, "chine_h": 0.4},
		{"x": 1.5, "y": 0.0, "h": 2.4, "w": 4.8, "top_bevel": 0.46, "bot_bevel": 0.5, "chine_h": 0.42},
		{"x": -3.0, "y": 0.0, "h": 2.6, "w": 5.4, "top_bevel": 0.48, "bot_bevel": 0.52, "chine_h": 0.42},
		{"x": -6.5, "y": 0.0, "h": 2.2, "w": 4.6, "top_bevel": 0.5, "bot_bevel": 0.55, "chine_h": 0.44},
		{"x": -8.8, "y": 0.0, "h": 1.6, "w": 3.6, "top_bevel": 0.55, "bot_bevel": 0.6, "chine_h": 0.46},
	], Vector3.ZERO, _palette.primary_mat, Vector3.ZERO, true)

	# Dorsal armour crest.
	b.add_lofted_body("Crest", [
		{"x": 4.0, "y": 1.1, "h": 0.5, "w": 1.0, "top_bevel": 0.5, "bot_bevel": 0.85, "chine_h": 0.35},
		{"x": 0.0, "y": 1.45, "h": 1.0, "w": 2.2, "top_bevel": 0.5, "bot_bevel": 0.85, "chine_h": 0.35},
		{"x": -5.5, "y": 1.35, "h": 0.9, "w": 2.0, "top_bevel": 0.5, "bot_bevel": 0.85, "chine_h": 0.35},
		{"x": -8.0, "y": 1.0, "h": 0.5, "w": 1.2, "top_bevel": 0.5, "bot_bevel": 0.85, "chine_h": 0.35},
	], Vector3.ZERO, _palette.secondary_mat, Vector3.ZERO, true)
	for i in range(5):
		b.add_box("CrestVein_%d" % i, Vector3(0.9, 0.08, 0.12), Vector3(3.0 - float(i) * 2.2, 1.98 - absf(float(i) - 1.5) * 0.08, 0.0), _vein_mat)

	# Forward prongs cradling the eye.
	for side in [-1.0, 1.0]:
		b.add_lofted_body("Prong", [
			{"x": 13.0, "y": 0.1, "h": 0.25, "w": 0.35, "top_bevel": 0.5, "bot_bevel": 0.5, "chine_h": 0.4},
			{"x": 10.0, "y": 0.2, "h": 0.65, "w": 0.95, "top_bevel": 0.5, "bot_bevel": 0.5, "chine_h": 0.4},
			{"x": 6.0, "y": 0.2, "h": 1.0, "w": 1.4, "top_bevel": 0.5, "bot_bevel": 0.5, "chine_h": 0.4},
		], Vector3(0.0, 0.0, side * 2.1), _palette.secondary_mat, Vector3(0.0, side * 5.0, 0.0), true)
		b.add_box("ProngVein", Vector3(5.0, 0.07, 0.10), Vector3(9.2, 0.62, side * 2.0), violet_glow, Vector3(0.0, side * 5.0, 0.0))

	# The eye: a glowing orb, shuttered by two armour lids in phase 1.
	_eye_mat = _make_glow(COL_MAGENTA, 3.0)
	b.add_sphere("Eye", 1.2, Vector3(1.25, 0.8, 1.0), Vector3(7.0, 0.7, 0.0), _eye_mat)
	b.add_sphere("EyeHot", 0.5, Vector3.ONE, Vector3(7.5, 1.05, 0.0), _make_glow(Color(1.0, 0.9, 0.96), 5.0))
	for side in [-1.0, 1.0]:
		var lid := Node3D.new()
		lid.name = "EyeLid"
		lid.position = Vector3(7.0, 1.25, side * 0.72)
		_hull_root.add_child(lid)
		var lb := ShipPart.new()
		lid.add_child(lb)
		lb.add_lofted_body("Lid", [
			{"x": 1.7, "y": 0.0, "h": 0.3, "w": 0.6, "top_bevel": 0.5, "bot_bevel": 0.7, "chine_h": 0.4},
			{"x": 0.0, "y": 0.0, "h": 0.55, "w": 1.5, "top_bevel": 0.5, "bot_bevel": 0.7, "chine_h": 0.4},
			{"x": -1.6, "y": 0.0, "h": 0.4, "w": 1.0, "top_bevel": 0.5, "bot_bevel": 0.7, "chine_h": 0.4},
		], Vector3.ZERO, _palette.secondary_mat, Vector3.ZERO, true)
		_lids.append(lid)

	# Six blade wings: three per side, fanned forward / out / back.
	var defs := [
		{"theta": 120.0, "len": 10.0, "root_x": 2.5, "chord": 3.0},
		{"theta": 88.0, "len": 12.5, "root_x": -1.0, "chord": 3.5},
		{"theta": 55.0, "len": 10.5, "root_x": -4.5, "chord": 3.0},
	]
	var wi: int = 0
	for side in [-1.0, 1.0]:
		for wd in defs:
			var theta: float = float(wd["theta"])
			var length: float = float(wd["len"])
			var chord: float = float(wd["chord"])
			var pivot := Node3D.new()
			pivot.name = "WingPivot_%d" % wi
			pivot.position = Vector3(float(wd["root_x"]), 0.1, side * 2.2)
			var yaw: float = deg_to_rad(180.0 + theta) if side > 0.0 else deg_to_rad(180.0 - theta)
			pivot.rotation.y = yaw
			_hull_root.add_child(pivot)
			var wb := ShipPart.new()
			pivot.add_child(wb)
			wb.add_lofted_body("Wing", [
				{"x": 0.0, "y": 0.0, "h": 0.6, "w": chord, "top_bevel": 0.4, "bot_bevel": 0.5, "chine_h": 0.4},
				{"x": length * 0.45, "y": 0.05, "h": 0.42, "w": chord * 0.74, "top_bevel": 0.4, "bot_bevel": 0.5, "chine_h": 0.4},
				{"x": length * 0.85, "y": 0.1, "h": 0.24, "w": chord * 0.40, "top_bevel": 0.4, "bot_bevel": 0.5, "chine_h": 0.4},
				{"x": length, "y": 0.12, "h": 0.10, "w": 0.22, "top_bevel": 0.4, "bot_bevel": 0.5, "chine_h": 0.4},
			], Vector3.ZERO, _palette.primary_mat, Vector3.ZERO, true)
			# Neon veins along the blade + a dim secondary feather line.
			wb.add_box("Vein", Vector3(length * 0.92, 0.07, 0.14), Vector3(length * 0.47, 0.34, 0.0), _vein_mat)
			wb.add_box("Feather", Vector3(length * 0.55, 0.06, 0.10), Vector3(length * 0.32, 0.30, chord * 0.24 * -side), violet_glow)
			wb.add_sphere("Tip", 0.3, Vector3.ONE, Vector3(length, 0.15, 0.0), gold_glow)
			# Folded pose points the blade back along the hull (theta -> ~0).
			var fold_off: float = -deg_to_rad(theta) * 0.78 * side
			_wings.append({"pivot": pivot, "base_yaw": yaw, "phase": float(wi) * 0.7, "fold": fold_off})
			wi += 1

	# Halo: two counter-rotating rings over the stern with six emitter pods.
	_halo = Node3D.new()
	_halo.name = "Halo"
	_halo.position = Vector3(-3.0, 3.0, 0.0)
	_hull_root.add_child(_halo)
	var ring := TorusMesh.new()
	ring.inner_radius = 4.5
	ring.outer_radius = 4.85
	ring.rings = 48
	ring.ring_segments = 8
	var ring_inst := MeshInstance3D.new()
	ring_inst.mesh = ring
	ring_inst.material_override = _vein_mat
	ring_inst.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_halo.add_child(ring_inst)
	var ring2 := TorusMesh.new()
	ring2.inner_radius = 5.35
	ring2.outer_radius = 5.48
	ring2.rings = 48
	ring2.ring_segments = 4
	var ring2_inst := MeshInstance3D.new()
	ring2_inst.mesh = ring2
	ring2_inst.material_override = gold_glow
	ring2_inst.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_halo.add_child(ring2_inst)
	var pod_mesh := SphereMesh.new()
	pod_mesh.radius = 0.5
	pod_mesh.height = 1.0
	for i in range(6):
		var a: float = TAU * float(i) / 6.0
		var pod := MeshInstance3D.new()
		pod.mesh = pod_mesh
		pod.material_override = gold_glow
		pod.position = Vector3(cos(a) * 4.7, 0.0, sin(a) * 4.7)
		pod.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_halo.add_child(pod)
		_halo_emitters.append(pod)

	# Three engines at the stern with magenta plasma plumes.
	var plume_profile := [
		Vector2(0.00, 0.84), Vector2(-0.10, 1.00), Vector2(-0.28, 0.84),
		Vector2(-0.55, 0.54), Vector2(-0.82, 0.24), Vector2(-1.00, 0.02),
	]
	for i in range(3):
		var z: float = (float(i) - 1.0) * 1.6
		var slot := Vector3(-8.6, 0.0, z)
		var r: float = 0.72 if i == 1 else 0.6
		b.add_lathe_body("Bell_%d" % i, [
			Vector2(0.10, r * 0.96), Vector2(-0.3, r * 1.06), Vector2(-0.7, r * 0.98), Vector2(-1.1, r * 0.86),
		], slot, _palette.dark_frame_mat, 18)
		var flame_len: float = 5.5 if i == 1 else 4.2
		var po := b.add_lathe_body("Flame_%d" % i, plume_profile, slot + Vector3(-1.0, 0.0, 0.0), _palette.plume_outer_mat, 18)
		var so := Vector3(flame_len, r * 1.1, r * 1.1)
		po.scale = so
		po.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_plumes.append({"node": po, "base": so, "speed": 21.0 + float(i) * 3.0, "phase": float(i) * 1.7})
		var pi := b.add_lathe_body("FlameCore_%d" % i, plume_profile, slot + Vector3(-0.98, 0.0, 0.0), _palette.plume_inner_mat, 14)
		var si := Vector3(flame_len * 0.6, r * 0.55, r * 0.55)
		pi.scale = si
		pi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_plumes.append({"node": pi, "base": si, "speed": 29.0 + float(i) * 3.0, "phase": 0.4 + float(i) * 1.3})

	_eye_light = OmniLight3D.new()
	_eye_light.name = "EyeLight"
	_eye_light.position = Vector3(8.0, 2.5, 0.0)
	_eye_light.light_color = COL_MAGENTA
	_eye_light.light_energy = 1.6
	_eye_light.omni_range = 14.0
	_hull_root.add_child(_eye_light)

	var halo_light := OmniLight3D.new()
	halo_light.position = Vector3(-3.0, 5.0, 0.0)
	halo_light.light_color = Color(1.0, 0.55, 0.85)
	halo_light.light_energy = 1.0
	halo_light.omni_range = 18.0
	_hull_root.add_child(halo_light)

	# Searchlight sweeping the canyon below the player.
	_spot = SpotLight3D.new()
	_spot.name = "Searchlight"
	_spot.position = Vector3(-6.0, -1.5, 0.0)
	_spot.light_color = Color(1.0, 0.72, 0.90)
	_spot.light_energy = 9.0
	_spot.spot_range = 90.0
	_spot.spot_angle = 11.0
	_spot.spot_attenuation = 0.6
	_spot.shadow_enabled = false
	add_child(_spot)


func _make_glow(color: Color, energy: float) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = color
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.emission_enabled = true
	m.emission = color
	m.emission_energy_multiplier = energy
	return m


func _build_turrets() -> void:
	# Two turrets on the forward wing roots (HUD shows them as two pips).
	for idx in range(2):
		var side: float = -1.0 if idx == 0 else 1.0
		var root := Node3D.new()
		root.name = "Turret_%d" % idx
		root.position = Vector3(1.8, 1.0, side * 3.9)
		_hull_root.add_child(root)

		var pivot := Node3D.new()
		pivot.name = "TurretPivot"
		root.add_child(pivot)
		var tb := ShipPart.new()
		pivot.add_child(tb)
		tb.add_lofted_body("Housing", [
			{"x": -1.0, "y": 0.0, "h": 0.6, "w": 1.1, "top_bevel": 0.5, "bot_bevel": 0.6, "chine_h": 0.4},
			{"x": 0.0, "y": 0.0, "h": 0.75, "w": 1.3, "top_bevel": 0.5, "bot_bevel": 0.6, "chine_h": 0.4},
			{"x": 0.8, "y": 0.0, "h": 0.6, "w": 1.1, "top_bevel": 0.5, "bot_bevel": 0.6, "chine_h": 0.4},
		], Vector3.ZERO, _palette.secondary_mat, Vector3.ZERO, true)
		tb.add_lathe_body("Barrel", [
			Vector2(0.5, 0.17), Vector2(1.6, 0.14), Vector2(2.7, 0.12), Vector2(3.1, 0.19), Vector2(3.35, 0.14),
		], Vector3(0.0, 0.05, 0.0), _palette.dark_frame_mat, 12)
		tb.add_sphere("Lens", 0.26, Vector3.ONE, Vector3(0.3, 0.42, 0.0), _make_glow(COL_CYAN, 4.0))

		var muzzle := Marker3D.new()
		muzzle.position = Vector3(3.5, 0.05, 0.0)
		pivot.add_child(muzzle)

		var hp := preload("res://scripts/boss_hardpoint.gd").new()
		hp.name = "TurretHardpoint_%d" % idx
		hp.set("boss", self)
		hp.set("kind", "turret")
		hp.set("hp", turret_hp)
		hp.set("max_hp", turret_hp)
		hp.position = Vector3(0.0, 0.4, 0.0)
		root.add_child(hp)
		var shape := BoxShape3D.new()
		shape.size = Vector3(3.2, 3.0, 3.2)
		var col := CollisionShape3D.new()
		col.shape = shape
		hp.add_child(col)
		hp.set_meta("final_turret_index", idx)
		_turrets.append({"node": hp, "alive": true, "pivot": pivot, "muzzle": muzzle, "cooldown": randf_range(1.5, 2.5)})


func _build_collision() -> void:
	# Fuselage + wing fan (wings sweep back toward world +X). Generous in Y.
	var body := BoxShape3D.new()
	body.size = Vector3(22.0, 6.0, 7.0)
	var c1 := CollisionShape3D.new()
	c1.name = "HullCollision"
	c1.shape = body
	c1.position = Vector3(-1.5, 0.0, 0.0)
	add_child(c1)
	var wings := BoxShape3D.new()
	wings.size = Vector3(12.0, 6.0, 22.0)
	var c2 := CollisionShape3D.new()
	c2.name = "WingCollision"
	c2.shape = wings
	c2.position = Vector3(4.0, 0.0, 0.0)
	add_child(c2)


func _on_body_entered(body: Node3D) -> void:
	if _dying or _dead:
		return
	if body.name == "Player" and body.has_method("take_hit"):
		body.take_hit(1)


# ---------------------------------------------------------------------------
# Behaviour
# ---------------------------------------------------------------------------

func _physics_process(delta: float) -> void:
	_animate(delta)
	if _dying:
		_process_death(delta)
		return
	if _dead:
		return
	_time += delta
	_sfx_cool = maxf(_sfx_cool - delta, 0.0)

	if not _entered:
		_update_intro(delta)
		return

	_update_movement(delta)

	if _transition > 0.0:
		_transition -= delta
		_update_transition_fx()
	else:
		_update_attacks(delta)
		_update_turrets(delta)
		if phase == 2:
			_update_escorts(delta)

	if _flash > 0.0:
		_flash = maxf(_flash - delta * 6.0, 0.0)
		_set_flash(_flash)


func _update_intro(delta: float) -> void:
	if _intro_t == 0.0:
		global_position = Vector3(HOME_X + 5.0, INTRO_DEPTH, Z_CENTER)
		_wing_fold = 1.0
	_intro_t += delta
	var rise: float = clampf(_intro_t / INTRO_RISE, 0.0, 1.0)
	var e: float = 1.0 - pow(1.0 - rise, 3.0)
	global_position.y = lerpf(INTRO_DEPTH, 0.0, e)
	global_position.x = lerpf(HOME_X + 5.0, HOME_X, e)
	global_position.z = Z_CENTER
	# Nose pitched up while climbing, levelling off at the top.
	_hull_root.rotation.z = deg_to_rad(14.0) * (1.0 - e)
	# Wings unfurl during the second half of the climb.
	_wing_fold = 1.0 - clampf((_intro_t - 1.6) / 2.6, 0.0, 1.0)
	if _intro_t >= INTRO_RISE + 0.2 and not _intro_roared:
		_intro_roared = true
		_halo_boost = 6.0
		var root := _scene_root()
		if root:
			ExplosionVFX.spawn_white(root, _nose_pos() + Vector3(2.5, 1.0, 0.0), 1.4)
		Sfx.play_explosion(self, true)
		Sfx.play_railgun(self)
	if _intro_t >= INTRO_TIME:
		_hull_root.rotation.z = 0.0
		_wing_fold = 0.0
		_entered = true
		_atk_cool = 0.8


func _update_movement(delta: float) -> void:
	var player := _get_player()
	var want_z: float = Z_CENTER + sin(_time * 0.33) * ARENA_HALF_Z
	if _hold_z:
		want_z = clampf(_target_z, Z_CENTER - ARENA_HALF_Z - 2.0, Z_CENTER + ARENA_HALF_Z + 2.0)
	var want_x: float = HOME_X + sin(_time * 0.6) * 1.6
	var zs: float = 6.0 if _hold_z else (3.0 if phase == 1 else 4.5)
	global_position.z = move_toward(global_position.z, want_z, zs * delta)
	global_position.x = move_toward(global_position.x, want_x, 3.0 * delta)
	# Bank into the drift.
	var bank: float = clampf((want_z - global_position.z) * 0.06, -0.12, 0.12)
	_hull_root.rotation.x = lerp_angle(_hull_root.rotation.x, bank, minf(delta * 2.5, 1.0))

	# Searchlight trails the player across the canyon floor.
	if player != null and is_instance_valid(player):
		var goal := Vector3(player.global_position.x + sin(_time * 1.3) * 4.0, -50.0, player.global_position.z + cos(_time * 0.9) * 3.0)
		_spot_target = _spot_target.lerp(goal, minf(delta * 1.6, 1.0))
	if _spot != null and _spot.is_inside_tree():
		var from: Vector3 = _spot.global_position
		if from.distance_to(_spot_target) > 1.0:
			_spot.look_at(_spot_target, Vector3(0.0, 0.0, -1.0))


func _animate(delta: float) -> void:
	for w in _wings:
		var pivot: Node3D = w["pivot"]
		var ph: float = float(w["phase"])
		var fold_e: float = _wing_fold * _wing_fold * (3.0 - 2.0 * _wing_fold)
		pivot.rotation.y = float(w["base_yaw"]) + float(w["fold"]) * fold_e + sin(_time * 0.9 + ph) * 0.04
		pivot.rotation.z = sin(_time * 1.4 + ph) * 0.08
	if _halo != null:
		_halo_boost = maxf(_halo_boost - delta * 2.5, 0.0)
		_halo.rotation.y += delta * ((0.6 if phase == 1 else 1.6) + _halo_boost)
		_halo.position.y = 3.0 + sin(_time * 1.1) * 0.25
	for p in _plumes:
		var node: MeshInstance3D = p["node"]
		if is_instance_valid(node):
			var base: Vector3 = p["base"]
			var flicker: float = 0.88 + 0.16 * sin(_time * float(p["speed"]) + float(p["phase"]))
			node.scale = Vector3(base.x * flicker, base.y, base.z)
	if _eye_mat != null:
		var pulse: float = 0.5 + 0.5 * sin(_time * (2.0 if phase == 1 else 5.0))
		_eye_mat.emission_energy_multiplier = (2.4 if phase == 1 else 5.0) + pulse * 1.6 + _halo_boost * 1.5
	# Eyelids slide open in phase 2.
	var open_t: float = 1.0 if phase == 2 else 0.0
	for i in range(_lids.size()):
		var lid: Node3D = _lids[i]
		var side: float = -1.0 if i == 0 else 1.0
		var want: float = side * lerpf(0.72, 2.0, open_t)
		lid.position.z = move_toward(lid.position.z, want, delta * 1.2)


# ---------------------------------------------------------------------------
# Attack patterns
# ---------------------------------------------------------------------------

func _update_attacks(delta: float) -> void:
	if _atk < 0:
		_atk_cool -= delta
		if _atk_cool <= 0.0:
			_start_attack(_pick_attack())
		return
	_atk_t += delta
	var done: bool = false
	match _atk:
		Atk.FAN:
			done = _do_fan(delta)
		Atk.SPIRAL:
			done = _do_spiral(delta)
		Atk.LANCE:
			done = _do_lance(delta)
		Atk.MINES:
			done = _do_mines(delta)
		Atk.GATE:
			done = _do_gate(delta)
	if done:
		_end_attack()


func _pick_attack() -> int:
	var options: Array[int] = [Atk.FAN, Atk.SPIRAL, Atk.LANCE, Atk.MINES, Atk.GATE]
	options.erase(_last_atk)
	return options[randi() % options.size()]


func _start_attack(kind: int) -> void:
	_atk = kind
	_atk_t = 0.0
	_atk_acc = 0.0
	_atk_count = 0
	_spin = randf() * TAU
	var player := _get_player()
	var pz: float = player.global_position.z if player != null else 0.0
	_gap_base = clampf(pz, -9.0, 9.0)
	if kind == Atk.LANCE:
		_lances.clear()
		var offsets: Array[float] = [0.0]
		if phase == 2:
			offsets = [0.0, 7.0, -7.0]
		for i in range(offsets.size()):
			_lances.append({"start": float(i) * 0.55, "offset": offsets[i], "z": 0.0, "node": null, "mat": null, "state": 0})


func _end_attack() -> void:
	_last_atk = _atk
	_atk = -1
	_hold_z = false
	_atk_cool = randf_range(0.9, 1.3) if phase == 1 else randf_range(0.45, 0.7)
	_clear_lances()


func _nose_pos() -> Vector3:
	return Vector3(global_position.x - NOSE_OFFSET, 0.0, global_position.z)


func _halo_pos() -> Vector3:
	if _halo != null:
		var p: Vector3 = _halo.global_position
		return Vector3(p.x, 0.0, p.z)
	return Vector3(global_position.x + 3.0, 0.0, global_position.z)


func _dir_to_player(from: Vector3) -> Vector3:
	var player := _get_player()
	if player == null or not is_instance_valid(player):
		return Vector3.LEFT
	var d: Vector3 = player.global_position - from
	d.y = 0.0
	if d.length_squared() < 0.01:
		return Vector3.LEFT
	return d.normalized()


## Aimed fans from the eye. Phase 2 interleaves offset fans.
func _do_fan(delta: float) -> bool:
	var interval: float = 0.5 if phase == 1 else 0.36
	var count: int = 5 if phase == 1 else 7
	var spd: float = 15.0 if phase == 1 else 17.0
	_atk_acc -= delta
	if _atk_acc <= 0.0:
		_atk_acc = interval
		var from := _nose_pos()
		var aim := _dir_to_player(from)
		var spread: float = 0.17
		var offset: float = (0.5 if _atk_count % 2 == 1 and phase == 2 else 0.0)
		for i in range(count):
			var a: float = (float(i) - float(count - 1) * 0.5 + offset) * spread
			_shot(from, aim.rotated(Vector3.UP, a), spd, COL_MAGENTA, 0.55)
		_atk_count += 1
		_play_shot_sfx()
	return _atk_t >= 2.6


## Rotating spiral arms from the halo; phase 2 adds counter-rotating arms.
func _do_spiral(delta: float) -> bool:
	var interval: float = 0.085
	_atk_acc -= delta
	if _atk_acc <= 0.0:
		_atk_acc = interval
		var from := _halo_pos()
		var arms: int = 4
		for i in range(arms):
			var a: float = _spin + TAU * float(i) / float(arms)
			_shot(from, Vector3(cos(a), 0.0, sin(a)), 10.5, COL_VIOLET, 0.5)
		if phase == 2:
			for i in range(3):
				var a2: float = -_spin * 1.3 + TAU * float(i) / 3.0
				_shot(from, Vector3(cos(a2), 0.0, sin(a2)), 9.0, COL_CYAN, 0.45)
		_spin += 0.21
		_play_shot_sfx()
	return _atk_t >= 3.6


## Telegraphed lance beams along the player's lane.
func _do_lance(delta: float) -> bool:
	const TELE := 1.0
	const LIVE := 1.0
	var player := _get_player()
	var all_done: bool = true
	for L in _lances:
		var local_t: float = _atk_t - float(L["start"])
		var state: int = int(L["state"])
		if local_t < 0.0:
			all_done = false
			continue
		if state == 0:
			var pz: float = player.global_position.z if player != null else 0.0
			L["z"] = clampf(pz + float(L["offset"]), -24.0, 18.0)
			_target_z = float(L["z"])
			_hold_z = true
			_create_lance(L)
			L["state"] = 1
			state = 1
		var mat: ShaderMaterial = L["mat"]
		var node: MeshInstance3D = L["node"]
		if state == 1:
			all_done = false
			if mat != null:
				mat.set_shader_parameter("warn", clampf(local_t * 3.0, 0.0, 1.0))
			if local_t >= TELE:
				L["state"] = 2
				if mat != null:
					mat.set_shader_parameter("live", 1.0)
				if node != null:
					node.scale = Vector3(1.0, 1.0, 1.0)
				Sfx.play_railgun(self)
		elif state == 2:
			all_done = false
			var live_t: float = local_t - TELE
			if node != null:
				# Swell in, then taper out.
				var w: float = clampf(live_t * 8.0, 0.0, 1.0) * clampf((LIVE - live_t) * 6.0, 0.0, 1.0)
				node.scale = Vector3(1.0, maxf(w, 0.05), 1.0)
			if player != null and is_instance_valid(player) and live_t > 0.06 and live_t < LIVE - 0.1:
				var pp: Vector3 = player.global_position
				if absf(pp.z - float(L["z"])) < 1.15 and pp.x < global_position.x - NOSE_OFFSET + 1.0:
					if player.has_method("take_hit"):
						player.take_hit(1)
			if live_t >= LIVE:
				L["state"] = 3
				if node != null and is_instance_valid(node):
					node.queue_free()
				L["node"] = null
	return all_done and _atk_t > 0.5


func _create_lance(L: Dictionary) -> void:
	var root := _scene_root()
	if root == null:
		return
	var start_x: float = global_position.x - NOSE_OFFSET
	var length: float = start_x - LEFT_EDGE_X
	var quad := QuadMesh.new()
	quad.size = Vector2(length, 3.2)
	var mat := ShaderMaterial.new()
	mat.shader = BEAM_SHADER
	mat.set_shader_parameter("color", COL_MAGENTA if phase == 1 else COL_AMBER)
	mat.set_shader_parameter("live", 0.0)
	mat.set_shader_parameter("warn", 0.0)
	var inst := MeshInstance3D.new()
	inst.name = "SeraphimLance"
	inst.mesh = quad
	inst.material_override = mat
	inst.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(inst)
	# Lay the quad flat; UV.x runs from the far-left end to the nose, so flip
	# it (yaw 180) to start the beam at the nose.
	inst.global_transform = Transform3D(Basis.from_euler(Vector3(-PI * 0.5, PI, 0.0)), Vector3(start_x - length * 0.5, 0.3, float(L["z"])))
	L["node"] = inst
	L["mat"] = mat


func _clear_lances() -> void:
	for L in _lances:
		var node = L.get("node")
		if node != null and is_instance_valid(node):
			node.queue_free()
		L["node"] = null
	_lances.clear()


## Slow mines that coast toward the player then burst into rings.
func _do_mines(delta: float) -> bool:
	var count: int = 3 if phase == 1 else 5
	var gap: float = 0.28
	_atk_acc -= delta
	if _atk_count < count and _atk_acc <= 0.0:
		_atk_acc = gap
		var from := _nose_pos()
		var aim := _dir_to_player(from)
		var spread: float = (float(_atk_count) - float(count - 1) * 0.5) * 0.36
		var s := _shot(from, aim.rotated(Vector3.UP, spread), 15.0, COL_AMBER, 1.05)
		if s != null:
			s.accel = -8.0
			s.min_speed = 1.2
			s.split_time = 1.5 if phase == 1 else 1.3
			s.split_count = 10 if phase == 1 else 14
			s.split_speed = 8.5 if phase == 1 else 9.5
			s.split_color = COL_MAGENTA
		_atk_count += 1
		Sfx.play_missile_detach(self)
	return _atk_t >= 3.6


## Walls of shots with a drifting gap the player has to thread.
func _do_gate(delta: float) -> bool:
	var interval: float = 0.62 if phase == 1 else 0.5
	var gap_half: float = 3.6 if phase == 1 else 3.0
	var freq: float = 0.8 if phase == 1 else 1.2
	_atk_acc -= delta
	if _atk_acc <= 0.0:
		_atk_acc = interval
		var gap_z: float = clampf(_gap_base + sin(_atk_t * freq) * 9.0, -20.0, 15.0)
		var x: float = global_position.x - NOSE_OFFSET - 1.0
		var z: float = -26.0
		while z <= 19.0:
			if absf(z - gap_z) > gap_half:
				_shot(Vector3(x, 0.0, z), Vector3.LEFT, 11.0, COL_VIOLET, 0.5)
			z += 2.1
		# Gap markers: brighter cyan shots on the gap edges.
		_play_shot_sfx()
	return _atk_t >= (5.0 if phase == 1 else 5.5)


func _update_turrets(delta: float) -> void:
	var player := _get_player()
	for t in _turrets:
		if not bool(t["alive"]):
			continue
		var pivot: Node3D = t["pivot"]
		var muzzle: Marker3D = t["muzzle"]
		if player != null and is_instance_valid(player):
			var to_player: Vector3 = player.global_position - muzzle.global_position
			to_player.y = 0.0
			if to_player.length_squared() > 0.01:
				# Barrels point along the pivot's local +X; steer in hull space.
				var parent_basis: Basis = (pivot.get_parent() as Node3D).global_transform.basis
				var ld: Vector3 = parent_basis.inverse() * to_player.normalized()
				var yaw: float = atan2(-ld.z, ld.x)
				pivot.rotation.y = lerp_angle(pivot.rotation.y, yaw, minf(delta * 2.5, 1.0))
		t["cooldown"] = float(t["cooldown"]) - delta
		if float(t["cooldown"]) <= 0.0:
			t["cooldown"] = randf_range(2.2, 3.0) if phase == 1 else randf_range(1.4, 1.9)
			var from: Vector3 = muzzle.global_position
			var aim := _dir_to_player(from)
			_shot(from, aim, 18.0, COL_CYAN, 0.5)
			if phase == 2:
				_shot(from, aim.rotated(Vector3.UP, 0.12), 18.0, COL_CYAN, 0.45)
				_shot(from, aim.rotated(Vector3.UP, -0.12), 18.0, COL_CYAN, 0.45)
			Sfx.play_enemy_laser(self)


func _update_escorts(delta: float) -> void:
	_escort_timer -= delta
	if _escort_timer > 0.0:
		return
	_escort_timer = 15.0
	var root := _scene_root()
	if root == null:
		return
	var enemies_root: Node = root.get_node_or_null("Enemies")
	if enemies_root == null:
		return
	var alive: int = 0
	for c in enemies_root.get_children():
		if c.has_meta("hunter") and not c.is_queued_for_deletion():
			alive += 1
	for i in range(2 - alive):
		var hunter = preload("res://scripts/hunter.gd").new()
		hunter.name = "Hunter"
		enemies_root.add_child(hunter)
		hunter.global_position = Vector3(global_position.x + 4.0, 0.0, global_position.z + (-9.0 if i == 0 else 9.0))
		hunter.set_meta("hunter", true)


func _shot(from: Vector3, dir: Vector3, spd: float, col: Color, rad: float) -> BossShot:
	var root := _scene_root()
	if root == null:
		return null
	return BossShotScript.spawn(root, from, dir, spd, col, rad)


func _play_shot_sfx() -> void:
	if _sfx_cool > 0.0:
		return
	_sfx_cool = 0.16
	Sfx.play_enemy_laser(self)


func _clear_shots() -> void:
	var root := _scene_root()
	for n in get_tree().get_nodes_in_group("boss_shot"):
		if is_instance_valid(n):
			if root != null and randf() < 0.15:
				ExplosionVFX.spawn(root, (n as Node3D).global_position, 0.35)
			n.queue_free()


func _scene_root() -> Node:
	return get_tree().current_scene if get_tree().current_scene else get_parent()


func _get_player() -> Node3D:
	var root := _scene_root()
	if root == null:
		return null
	return root.get_node_or_null("Player") as Node3D


func _set_flash(amount: float) -> void:
	for mat in _flash_mats:
		if mat:
			mat.set_shader_parameter("flash", amount)


# ---------------------------------------------------------------------------
# Damage
# ---------------------------------------------------------------------------

func take_damage(amount: int) -> void:
	if _dying or _dead or not _entered:
		return
	hull_hp -= amount
	_flash = 1.0
	_set_flash(1.0)
	Sfx.play_hit(self)
	if phase == 1 and float(hull_hp) <= float(max_hull_hp) * phase_two_threshold:
		_enter_phase_two()
	if hull_hp <= 0:
		_die()


## Debug helper (F9 menu): instantly kill the boss, even mid-entry.
func debug_kill() -> void:
	if _dying or _dead:
		return
	_entered = true
	hull_hp = 0
	_die()


## BossHardpoint contract: turret hits are forwarded here.
func damage_hardpoint(hp_node, amount: int) -> void:
	if _dying or _dead or not _entered or amount <= 0:
		return
	if hp_node == null or not is_instance_valid(hp_node) or not bool(hp_node.get("alive")):
		return
	var index: int = int(hp_node.get_meta("final_turret_index", -1))
	if index < 0 or index >= _turrets.size() or not bool(_turrets[index]["alive"]):
		return
	var hp_left: int = int(hp_node.get("hp")) - amount
	hp_node.set("hp", hp_left)
	if hp_left <= 0:
		on_turret_destroyed(index)
	else:
		Sfx.play_hit(self)
		_flash = 1.0
		_set_flash(1.0)


func on_turret_destroyed(index: int) -> void:
	if index < 0 or index >= _turrets.size():
		return
	_turrets[index]["alive"] = false
	var pivot: Node3D = _turrets[index]["pivot"]
	pivot.rotation.z = deg_to_rad(30.0)
	var hp_node: Node = _turrets[index]["node"]
	if hp_node != null and is_instance_valid(hp_node) and hp_node.has_method("disable"):
		hp_node.call("disable")
	var root := _scene_root()
	if root:
		ExplosionVFX.spawn(root, pivot.global_position, 1.6)
	Sfx.play_explosion(self, false)
	take_damage(30)


func _enter_phase_two() -> void:
	phase = 2
	_transition = 2.0
	_atk = -1
	_hold_z = false
	_atk_cool = 0.3
	_escort_timer = 5.0
	_clear_lances()
	_clear_shots()
	_eye_mat.albedo_color = COL_AMBER
	_eye_mat.emission = COL_AMBER
	_eye_light.light_color = COL_AMBER
	_eye_light.light_energy = 4.0
	_vein_mat.albedo_color = Color(1.0, 0.45, 0.30)
	_vein_mat.emission = Color(1.0, 0.45, 0.30)
	_spot.light_color = Color(1.0, 0.62, 0.40)
	var root := _scene_root()
	if root:
		ExplosionVFX.spawn_white(root, _nose_pos() + Vector3(2.0, 0.0, 0.0), 2.2)
	Sfx.play_explosion(self, true)


func _update_transition_fx() -> void:
	# Brief shudder while the eye opens.
	var k: float = clampf(_transition / 2.0, 0.0, 1.0)
	_hull_root.position = Vector3(randf_range(-1.0, 1.0), 0.0, randf_range(-1.0, 1.0)) * 0.18 * k
	if _transition <= 0.0:
		_hull_root.position = Vector3.ZERO


func _die() -> void:
	if _dying or _dead:
		return
	_dying = true
	hull_hp = 0
	set_deferred("monitorable", false)
	set_deferred("monitoring", false)
	for t in _turrets:
		var hp_node: Node = t["node"]
		if hp_node != null and is_instance_valid(hp_node) and hp_node.has_method("disable"):
			hp_node.call("disable")
	_clear_lances()
	_clear_shots()
	_death_timer = 0.0
	_death_burst_timer = 0.0
	_death_bursts_left = 22
	_death_finalized = false
	var root := _scene_root()
	if root != null and root.has_method("add_score"):
		root.add_score(score_value)
	if root != null:
		ExplosionVFX.spawn_white(root, _nose_pos() + Vector3(3.0, 0.0, 0.0), 3.0)
	Sfx.play_explosion(self, true)
	defeated.emit()


func _process_death(delta: float) -> void:
	_death_timer += delta
	_time += delta
	if not _death_finalized:
		_death_burst_timer -= delta
		if _death_bursts_left > 0 and _death_burst_timer <= 0.0:
			_death_bursts_left -= 1
			_death_burst_timer = randf_range(0.06, 0.14)
			var root := _scene_root()
			if root:
				ExplosionVFX.spawn(root, global_position + Vector3(randf_range(-10.0, 12.0), 0.0, randf_range(-10.0, 10.0)), randf_range(0.9, 1.8))
			if _death_bursts_left % 3 == 0:
				Sfx.play_explosion(self, _death_bursts_left % 6 == 0)
		global_position.y -= delta * (0.5 + _death_timer * 1.2) * 0.5
		_hull_root.rotation.x = lerp_angle(_hull_root.rotation.x, deg_to_rad(9.0), minf(delta * 1.2, 1.0))
		_hull_root.position = Vector3(randf_range(-1.0, 1.0), 0.0, randf_range(-1.0, 1.0)) * 0.25
		if _spot != null:
			_spot.light_energy = randf_range(2.0, 9.0)
		if _death_bursts_left <= 0:
			_death_finalized = true
			_death_timer = 0.0
	elif _death_timer > 1.4:
		_dead = true
		var root2 := _scene_root()
		if root2:
			ExplosionVFX.spawn_white(root2, global_position, 3.4)
		Sfx.play_explosion(self, true)
		queue_free()
