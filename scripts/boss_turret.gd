class_name BossTurret
extends Node3D

## Dorsal railgun turret on the dreadnought. Swings toward the player, telegraphs
## the shot with a growing laser sight and muzzle glow, then fires a fast slug.
## Destroyed by repeated bullet hits through its BossHardpoint child.

const ARMOR_COLOR := Color(0.55, 0.60, 0.74)
const DARK_COLOR := Color(0.075, 0.085, 0.12)
const RAIL_COLOR := Color(0.30, 0.34, 0.44)
const IDLE_CORE_COLOR := Color(0.16, 0.84, 1.0)
const MAX_DIP_ANGLE := 0.30   # radians below horizontal the barrel can show over the deck
const MAX_RAISE_ANGLE := -1.0 # radians above horizontal
const CHARGE_TIME_P1 := 1.0
const CHARGE_TIME_P2 := 0.75
const COOLDOWN_P1_MIN := 1.6
const COOLDOWN_P1_MAX := 2.1
const COOLDOWN_P2_MIN := 1.0
const COOLDOWN_P2_MAX := 1.4
const BURST_SPACING := 0.2

var boss: Node = null
var turret_index: int = 0
var hp: int = 24
var max_hp: int = 24
var phase: int = 1
var alive: bool = true
var active: bool = false
var initial_cooldown: float = 1.5

var _pivot: Node3D
var _muzzle: Node3D
var _muzzle_glow: MeshInstance3D
var _muzzle_glow_mat: StandardMaterial3D
var _charge_core_mat: StandardMaterial3D
var _aim_beam: MeshInstance3D
var _aim_beam_mat: StandardMaterial3D
var _hardpoint: BossHardpoint
var _light: OmniLight3D
var _base_root: Node3D

var _cooldown: float = 1.5
var _charging: bool = false
var _charge: float = 0.0
var _charge_duration: float = CHARGE_TIME_P1
var _burst_left: int = 0
var _burst_timer: float = 0.0
var _flash: float = 0.0


func _ready() -> void:
	_cooldown = initial_cooldown
	_build()


func set_active(enabled: bool) -> void:
	active = enabled
	if enabled:
		_cooldown = maxf(initial_cooldown, 0.35) + randf_range(0.0, 0.35)
	else:
		_charging = false
		_burst_left = 0
		_hide_charge_visuals()


func set_phase(new_phase: int) -> void:
	phase = new_phase
	if _charging:
		_cooldown = minf(_cooldown, 0.4)


## Turns the shootable hardpoint area on/off (used while the boss is cloaked).
func set_hardpoint_enabled(enabled: bool) -> void:
	if _hardpoint != null and is_instance_valid(_hardpoint):
		_hardpoint.set_enabled(enabled)


func take_hardpoint_hit(amount: int) -> void:
	_flash = 1.0
	hp -= amount
	if _charge_core_mat and not _charging:
		_set_glow(_charge_core_mat, Color(1.0, 0.95, 0.85), 9.0)


func flash_hit() -> void:
	_flash = 1.0


## Called by the boss when the hardpoint's HP reaches zero.
func break_apart() -> void:
	if not alive:
		return
	alive = false
	active = false
	_charging = false
	_burst_left = 0
	_hide_charge_visuals()
	if _hardpoint != null and is_instance_valid(_hardpoint):
		_hardpoint.disable()
	if _pivot != null and is_instance_valid(_pivot):
		_pivot.visible = false
	if _light != null and is_instance_valid(_light):
		_light.light_energy = 0.0
	# Leave a scorched, blackened mount behind.
	if _base_root != null and is_instance_valid(_base_root):
		_base_root.scale = Vector3(1.02, 0.55, 1.02)


func _build() -> void:
	_hardpoint = BossHardpoint.new()
	_hardpoint.name = "Hardpoint"
	_hardpoint.boss = boss
	_hardpoint.turret = self
	_hardpoint.kind = "turret"
	_hardpoint.hp = hp
	_hardpoint.max_hp = max_hp
	var shape := BoxShape3D.new()
	shape.size = Vector3(3.5, 2.9, 4.0)
	var col := CollisionShape3D.new()
	col.shape = shape
	col.position = Vector3(-0.4, 1.0, 0.0)
	_hardpoint.add_child(col)
	add_child(_hardpoint)

	var armor := _make_metal(ARMOR_COLOR, 0.82, 0.34)
	var dark := _make_metal(DARK_COLOR, 0.72, 0.44)
	var rail := _make_metal(RAIL_COLOR, 0.88, 0.26)
	var trim := _make_metal(Color(0.78, 0.16, 0.52), 0.5, 0.28)

	_base_root = Node3D.new()
	_base_root.name = "TurretBase"
	_base_root.scale = Vector3.ONE * 1.35
	add_child(_base_root)

	var builder := ShipPart.new()
	builder.name = "TurretBuilder"
	_base_root.add_child(builder)

	# Pedestal bridging the 0.45 gap down to the deck surface.
	_add_box(_base_root, "Pedestal", Vector3(2.9, 0.5, 2.7), Vector3(0.0, -0.25, 0.0), dark)
	_add_box(_base_root, "PedestalCollar", Vector3(3.4, 0.22, 3.0), Vector3(0.0, -0.33, 0.0), armor)
	_add_cylinder(_base_root, "MountRing", 1.50, 1.68, 0.42, Vector3(0.0, 0.21, 0.0), dark, 8)
	_add_cylinder(_base_root, "MountCollar", 1.34, 1.46, 0.20, Vector3(0.0, 0.50, 0.0), armor, 8)

	# Faceted angular housing: lofted, sloped-front, with a raised rear block.
	builder.add_lofted_body("TurretBody", [
		{"x": -1.25, "y": 0.95, "h": 0.78, "w": 1.85, "top_bevel": 0.52, "bot_bevel": 0.70, "chine_h": 0.38},
		{"x": -0.35, "y": 1.02, "h": 0.95, "w": 2.10, "top_bevel": 0.50, "bot_bevel": 0.72, "chine_h": 0.38},
		{"x":  0.65, "y": 1.00, "h": 0.90, "w": 2.00, "top_bevel": 0.52, "bot_bevel": 0.72, "chine_h": 0.38},
		{"x":  1.20, "y": 0.92, "h": 0.68, "w": 1.70, "top_bevel": 0.55, "bot_bevel": 0.70, "chine_h": 0.38},
	], Vector3.ZERO, armor, Vector3.ZERO, false)
	builder.add_lofted_body("TurretTop", [
		{"x": -0.55, "y": 1.52, "h": 0.34, "w": 1.25, "top_bevel": 0.55, "bot_bevel": 0.88, "chine_h": 0.38},
		{"x":  0.65, "y": 1.52, "h": 0.34, "w": 1.25, "top_bevel": 0.55, "bot_bevel": 0.88, "chine_h": 0.38},
	], Vector3.ZERO, dark, Vector3.ZERO, false)
	# Short cyan housing dashes (camera flank + far flank), magenta cheek accent.
	_add_box(_base_root, "TurretStripe", Vector3(1.15, 0.11, 0.10), Vector3(-0.15, 1.02, 1.03), _make_glow(Color(0.16, 0.84, 1.0), 3.6))
	_add_box(_base_root, "TurretStripeBack", Vector3(1.15, 0.11, 0.10), Vector3(-0.15, 1.02, -1.03), _make_glow(Color(1.0, 0.18, 0.62), 3.2))
	_add_box(_base_root, "TurretSideCheek", Vector3(0.55, 0.42, 0.22), Vector3(-0.95, 0.98, 0.95), trim, Vector3(0.0, 0.0, -18.0))

	# Aiming pivot: local -X is the barrel direction (rotation.z swings the gun).
	_pivot = Node3D.new()
	_pivot.name = "AimPivot"
	_pivot.scale = Vector3.ONE * 1.35
	_pivot.position = Vector3(0.1, 1.05, 0.0)
	add_child(_pivot)

	var pivot_builder := ShipPart.new()
	pivot_builder.name = "PivotBuilder"
	_pivot.add_child(pivot_builder)
	pivot_builder.add_lofted_body("BarrelHousing", [
		{"x": -0.95, "y": 0.0, "h": 0.62, "w": 1.05, "top_bevel": 0.50, "bot_bevel": 0.58, "chine_h": 0.38},
		{"x": -0.10, "y": 0.0, "h": 0.74, "w": 1.22, "top_bevel": 0.50, "bot_bevel": 0.58, "chine_h": 0.38},
		{"x":  0.55, "y": 0.0, "h": 0.66, "w": 1.10, "top_bevel": 0.52, "bot_bevel": 0.58, "chine_h": 0.38},
	], Vector3.ZERO, armor, Vector3.ZERO, false)

	# Twin parallel barrels with lathe-stepped muzzles and cyan coil rings.
	for side in [-1.0, 1.0]:
		var tag := "R" if side > 0.0 else "L"
		var zoff: float = side * 0.34
		pivot_builder.add_lathe_body("Barrel_" + tag, [
			Vector2(-0.60, 0.17), Vector2(-1.70, 0.145), Vector2(-2.85, 0.125),
			Vector2(-3.30, 0.19), Vector2(-3.55, 0.15),
		], Vector3(0.0, 0.0, zoff), rail, 12)
		pivot_builder.add_lathe_body("Coil_" + tag, [
			Vector2(-2.95, 0.175), Vector2(-3.12, 0.175),
		], Vector3(0.0, 0.0, zoff), _make_glow(Color(0.16, 0.84, 1.0), 3.4), 12)
		pivot_builder.add_lathe_body("Breech_" + tag, [
			Vector2(0.35, 0.21), Vector2(0.70, 0.24), Vector2(0.92, 0.18),
		], Vector3(0.0, 0.0, zoff), dark, 12)

	_charge_core_mat = _make_glow(IDLE_CORE_COLOR, 2.2)
	_add_box(_pivot, "ChargeCore", Vector3(2.6, 0.10, 0.68), Vector3(-1.85, 0.0, 0.0), _charge_core_mat)

	_muzzle = Node3D.new()
	_muzzle.name = "Muzzle"
	_muzzle.position = Vector3(-3.7, 0.0, 0.0)
	_pivot.add_child(_muzzle)

	_muzzle_glow_mat = _make_glow(Color(1.0, 0.5, 0.2), 0.0)
	_muzzle_glow = MeshInstance3D.new()
	_muzzle_glow.name = "MuzzleGlow"
	var sphere := SphereMesh.new()
	sphere.radius = 0.40
	sphere.height = 0.80
	sphere.radial_segments = 16
	sphere.rings = 8
	_muzzle_glow.mesh = sphere
	_muzzle_glow.material_override = _muzzle_glow_mat
	_muzzle_glow.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_muzzle_glow.visible = false
	_muzzle.add_child(_muzzle_glow)

	# Telegraph laser sight stretching from the muzzle across the screen.
	_aim_beam_mat = StandardMaterial3D.new()
	_aim_beam_mat.albedo_color = Color(1.0, 0.42, 0.18, 0.2)
	_aim_beam_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_aim_beam_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_aim_beam_mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	_aim_beam_mat.emission_enabled = true
	_aim_beam_mat.emission = Color(1.0, 0.38, 0.16)
	_aim_beam_mat.emission_energy_multiplier = 1.2
	_aim_beam_mat.no_depth_test = true
	_aim_beam_mat.render_priority = 8

	_aim_beam = MeshInstance3D.new()
	_aim_beam.name = "AimBeam"
	var beam_mesh := BoxMesh.new()
	beam_mesh.size = Vector3(78.0, 0.07, 0.07)
	_aim_beam.mesh = beam_mesh
	_aim_beam.material_override = _aim_beam_mat
	_aim_beam.position = Vector3(-42.0, 0.0, 0.0)
	_aim_beam.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_aim_beam.visible = false
	_pivot.add_child(_aim_beam)

	_light = OmniLight3D.new()
	_light.name = "MuzzleLight"
	_light.position = Vector3(-3.8, 0.3, 1.4)
	_light.light_color = Color(1.0, 0.52, 0.24)
	_light.light_energy = 0.0
	_light.omni_range = 10.0
	_light.shadow_enabled = false
	_pivot.add_child(_light)

	_pivot.rotation.z = 0.0  # pointing left


func _process(delta: float) -> void:
	if _flash > 0.0:
		_flash = maxf(_flash - delta * 7.0, 0.0)
		if _flash <= 0.0 and _charge_core_mat and not _charging:
			_set_glow(_charge_core_mat, IDLE_CORE_COLOR, 2.2)

	if not alive or not active:
		return
	if boss == null or not is_instance_valid(boss):
		return
	if not boss.is_entered() or not boss.is_alive():
		_hide_charge_visuals()
		return

	if _burst_left > 0:
		_burst_timer -= delta
		if _burst_timer <= 0.0:
			_fire_slug()
			_burst_left -= 1
			_burst_timer = BURST_SPACING
			if _burst_left <= 0:
				_start_cooldown()
		return

	if not _charging:
		_cooldown -= delta
		if _cooldown <= 0.0:
			_begin_charge()
		return

	_charge += delta
	var ratio: float = clampf(_charge / _charge_duration, 0.0, 1.0)
	# Track the player for most of the wind-up, then lock the firing line.
	if _charge < _charge_duration * 0.72:
		_track_player(delta, 4.2)
	_update_telegraph(ratio)

	if _charge >= _charge_duration:
		_fire_slug()
		if phase >= 2:
			_burst_left = 1
			_burst_timer = BURST_SPACING
		else:
			_start_cooldown()


func _get_player() -> Node3D:
	var root := get_tree().current_scene if get_tree().current_scene else get_tree().root
	if root == null:
		return null
	var player := root.get_node_or_null("Player") as Node3D
	return player


func _player_is_flying(player: Node3D) -> bool:
	if player == null or not is_instance_valid(player):
		return false
	var st: Variant = player.get("state")
	if st != null and int(st) != 0:
		return false
	return true


func _track_player(delta: float, rate: float) -> void:
	var player := _get_player()
	if not _player_is_flying(player):
		return
	var to_player: Vector3 = player.global_position - _pivot.global_position
	to_player.z = 0.0
	if to_player.length_squared() < 0.01:
		return
	var desired_angle: float = wrapf(atan2(to_player.y, to_player.x) + PI, -PI, PI)
	# The guns are centreline deck mounts seen side-on: dip the barrels no
	# lower than the deck silhouette or the hull face hides them. Negative
	# rotation aims up, positive aims down.
	desired_angle = clampf(desired_angle, MAX_RAISE_ANGLE, MAX_DIP_ANGLE)
	_pivot.rotation.z = lerp_angle(_pivot.rotation.z, desired_angle, minf(delta * rate, 1.0))


func _begin_charge() -> void:
	var player := _get_player()
	if not _player_is_flying(player):
		_cooldown = 0.6
		return
	_charging = true
	_charge = 0.0
	_charge_duration = CHARGE_TIME_P2 if phase >= 2 else CHARGE_TIME_P1
	_track_player(0.25, 40.0)
	_aim_beam.visible = true
	_muzzle_glow.visible = true
	_muzzle_glow.scale = Vector3.ONE * 0.5
	_aim_beam.scale = Vector3(1.0, 0.5, 0.5)


func _update_telegraph(ratio: float) -> void:
	var pulse: float = 0.65 + 0.35 * sin(_charge * (10.0 + ratio * 36.0) + float(turret_index) * 1.3)
	var hot: Color = Color(1.0, 0.44, 0.16).lerp(Color(1.0, 0.92, 0.74), ratio * ratio)

	_set_glow(_charge_core_mat, hot, lerpf(2.6, 10.0, ratio) * pulse)
	_set_glow(_muzzle_glow_mat, hot, lerpf(1.0, 13.0, ratio) * pulse)
	var s: float = lerpf(0.55, 1.85, ratio) + 0.12 * sin(_charge * 48.0)
	_muzzle_glow.scale = Vector3(s, s, s)

	var w: float = lerpf(0.5, 2.5, ratio)
	_aim_beam.scale = Vector3(1.0, w, w)
	_aim_beam_mat.albedo_color = Color(hot.r, hot.g * 0.8, hot.b, lerpf(0.16, 0.85, ratio))
	_aim_beam_mat.emission = hot
	_aim_beam_mat.emission_energy_multiplier = lerpf(1.2, 6.5, ratio)

	if _light:
		_light.light_color = hot
		_light.light_energy = lerpf(0.6, 5.5, ratio) * pulse


func _fire_slug() -> void:
	_hide_charge_visuals()
	var dir := Vector3(-cos(_pivot.rotation.z), -sin(_pivot.rotation.z), 0.0)
	if dir.length_squared() < 0.01:
		dir = Vector3.LEFT
	dir = dir.normalized()
	if dir.x > -0.15:
		dir = Vector3(-absf(dir.x) - 0.4, dir.y, 0.0).normalized()

	var root := get_tree().current_scene if get_tree().current_scene else get_tree().root
	if root == null:
		return
	var slug := RailSlug.new()
	slug.direction = dir
	slug.speed = 58.0 if phase < 2 else 66.0
	slug.damage = 1
	root.add_child(slug)
	slug.global_position = _muzzle.global_position + dir * 1.2
	Sfx.play_railgun(self)
	ExplosionVFX.spawn(root, _muzzle.global_position, 0.3)


func _start_cooldown() -> void:
	_charging = false
	_charge = 0.0
	_burst_left = 0
	_hide_charge_visuals()
	_cooldown = (
		randf_range(COOLDOWN_P2_MIN, COOLDOWN_P2_MAX)
		if phase >= 2
		else randf_range(COOLDOWN_P1_MIN, COOLDOWN_P1_MAX)
	)


func _hide_charge_visuals() -> void:
	if _aim_beam:
		_aim_beam.visible = false
	if _muzzle_glow:
		_muzzle_glow.visible = false
	if _light:
		_light.light_energy = 0.0
	_set_glow(_charge_core_mat, IDLE_CORE_COLOR, 2.2)


# ---------------------------------------------------------------------------
# Visual helpers
# ---------------------------------------------------------------------------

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


## Unshaded materials show albedo only, so brightness goes into an HDR albedo
## (which bloom picks up) while emission fields are kept in sync.
func _set_glow(mat: StandardMaterial3D, color: Color, energy: float) -> void:
	if mat == null:
		return
	var m: float = clampf(energy * 0.42, 0.0, 2.2)
	mat.albedo_color = Color(color.r * m, color.g * m, color.b * m, 1.0)
	mat.emission = color
	mat.emission_energy_multiplier = energy


func _add_box(parent: Node3D, mesh_name: String, size: Vector3, pos: Vector3, mat: Material, rot_deg: Vector3 = Vector3.ZERO) -> MeshInstance3D:
	var mesh := BoxMesh.new()
	mesh.size = size
	var inst := MeshInstance3D.new()
	inst.name = mesh_name
	inst.mesh = mesh
	inst.position = pos
	inst.rotation_degrees = rot_deg
	inst.material_override = mat
	inst.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(inst)
	return inst


func _add_cylinder(parent: Node3D, mesh_name: String, top_r: float, bottom_r: float, height: float, pos: Vector3, mat: Material, segments: int = 16) -> MeshInstance3D:
	var mesh := CylinderMesh.new()
	mesh.top_radius = top_r
	mesh.bottom_radius = bottom_r
	mesh.height = height
	mesh.radial_segments = segments
	mesh.rings = 1
	var inst := MeshInstance3D.new()
	inst.name = mesh_name
	inst.mesh = mesh
	inst.position = pos
	inst.material_override = mat
	inst.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(inst)
	return inst
