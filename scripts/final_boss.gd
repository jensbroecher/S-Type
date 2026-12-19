extends Area3D

## Final boss of the stage: the "Seraphim Carrier" -- a top-down phase-2
## capital ship that hovers over the avenues at the far end of the arena.
##
## Design: a broad arrowhead hull (nose toward the player, +Z) with two
## wing-root railgun turrets, four engine bells, and a glowing core. It
## strafes slowly side-to-side and periodically surges toward the player,
## firing aimed bursts and spiral fans. At half hull it enters phase 2:
## faster strafing, denser fans, and periodic hunter escorts.
##
## Contract mirrors the dreadnought: hull_hp / max_hull_hp / phase,
## is_entered(), is_defeated(), get_turret_alive_flags(), take_damage().
## The HUD boss bar reads hull_hp/max_hull_hp and the turret pips, so this
## boss reuses the same interface. Turrets are simple hardpoint turrets
## (BossHardpoint kind "turret") that disable their firing when destroyed
## but stay part of the hull visually.

signal defeated

@export var max_hull_hp: int = 640
@export var phase_two_threshold: float = 0.5
@export var turret_hp: int = 30
@export var score_value: int = 25000
@export var phase_two_hp_bonus: int = 0
@export var enemy_bullet_scene: PackedScene = preload("res://scenes/enemy_bullet.tscn")

const ARENA_HALF_X := 20.0
const HOME_Z := -13.5
const SURGE_Z := -4.0

var hull_hp: int = 640
var phase: int = 1
## Read by the HUD boss bar for its title ("DREADNOUGHT" in phase 1).
var boss_name: String = "SERAPHIM CARRIER"

var _entered: bool = false
var _dying: bool = false
var _dead: bool = false
var _time: float = 0.0
var _strafe_dir: float = 1.0
var _surge_timer: float = 6.0
var _surging: bool = false
var _burst_timer: float = 0.0
var _fan_timer: float = 0.0
var _escort_timer: float = 9.0
var _flash: float = 0.0
var _death_timer: float = 0.0
var _death_bursts_left: int = 0
var _death_burst_timer: float = 0.0
var _death_finalized: bool = false

var _hull_root: Node3D
var _palette: ShipPalette
var _flash_mats: Array[ShaderMaterial] = []
var _turrets: Array[Dictionary] = []  # {hp_node: BossHardpoint, alive: bool, pivot: Node3D, muzzle: Marker3D}
var _core_mat: StandardMaterial3D
var _plumes: Array[Dictionary] = []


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
# Mesh: arrowhead carrier, nose toward +Z (the player), engines at -Z.
# Local convention inside the builders: +X = nose, so we yaw the hull root
# 90 degrees to bring the nose to +Z. ShipPart lofts along X.
# ---------------------------------------------------------------------------

func _build_mesh() -> void:
	_hull_root = Node3D.new()
	_hull_root.name = "SeraphimHull"
	_hull_root.rotation_degrees.y = -90.0  # local +X (nose) -> world +Z
	add_child(_hull_root)

	_palette = ShipPalette.new(
		Color(0.34, 0.30, 0.46),
		Color(0.16, 0.14, 0.26),
		Color(0.95, 0.30, 0.55),
		Color(0.45, 0.85, 1.0)
	)
	_flash_mats = [_palette.primary_mat, _palette.secondary_mat, _palette.dark_frame_mat]

	var builder := ShipPart.new()
	builder.name = "Builder"
	_hull_root.add_child(builder)

	# Broad arrowhead main hull: narrow at the nose (local +X), wide wing roots.
	builder.add_lofted_body("MainHull", [
		{"x": 13.5, "y": 0.0, "h": 0.55, "w": 0.9, "top_bevel": 0.45, "bot_bevel": 0.45, "chine_h": 0.40},
		{"x":  9.0, "y": 0.0, "h": 0.95, "w": 3.4, "top_bevel": 0.44, "bot_bevel": 0.47, "chine_h": 0.40},
		{"x":  3.0, "y": 0.0, "h": 1.35, "w": 6.4, "top_bevel": 0.44, "bot_bevel": 0.48, "chine_h": 0.40},
		{"x": -3.0, "y": 0.0, "h": 1.55, "w": 8.6, "top_bevel": 0.46, "bot_bevel": 0.50, "chine_h": 0.40},
		{"x": -8.0, "y": 0.0, "h": 1.45, "w": 9.4, "top_bevel": 0.48, "bot_bevel": 0.52, "chine_h": 0.42},
		{"x": -11.5, "y": 0.0, "h": 1.10, "w": 8.2, "top_bevel": 0.52, "bot_bevel": 0.55, "chine_h": 0.44},
	], Vector3.ZERO, _palette.primary_mat, Vector3.ZERO, false)

	# Raised spine running nose-to-stern.
	builder.add_lofted_body("Spine", [
		{"x": 10.5, "y": 0.55, "h": 0.35, "w": 0.8, "top_bevel": 0.5, "bot_bevel": 0.85, "chine_h": 0.35},
		{"x":  4.0, "y": 0.75, "h": 0.55, "w": 1.8, "top_bevel": 0.5, "bot_bevel": 0.85, "chine_h": 0.35},
		{"x": -4.0, "y": 0.85, "h": 0.70, "w": 2.6, "top_bevel": 0.5, "bot_bevel": 0.85, "chine_h": 0.35},
		{"x": -10.0, "y": 0.70, "h": 0.50, "w": 2.0, "top_bevel": 0.5, "bot_bevel": 0.85, "chine_h": 0.35},
	], Vector3.ZERO, _palette.secondary_mat, Vector3.ZERO, false)

	# Wing-root sponsons (shoulder blocks) where the turrets mount.
	for side in [-1.0, 1.0]:
		builder.add_lofted_body("Sponson_" + ("R" if side > 0.0 else "L"), [
			{"x": 5.5, "y": 0.0, "h": 1.15, "w": 1.4, "top_bevel": 0.52, "bot_bevel": 0.52, "chine_h": 0.40},
			{"x":  0.5, "y": 0.0, "h": 1.45, "w": 2.0, "top_bevel": 0.52, "bot_bevel": 0.52, "chine_h": 0.40},
			{"x": -4.5, "y": 0.0, "h": 1.05, "w": 1.5, "top_bevel": 0.52, "bot_bevel": 0.52, "chine_h": 0.40},
		], Vector3(0.0, 0.0, side * 5.6), _palette.secondary_mat, Vector3.ZERO, false)

	# Glowing core eye on the spine (brightens in phase 2).
	_core_mat = _make_glow(Color(1.0, 0.30, 0.60), 3.2)
	builder.add_sphere("Core", 0.85, Vector3(1.0, 1.0, 1.0), Vector3(1.0, 0.95, 0.0), _core_mat)
	builder.add_sphere("CoreHot", 0.38, Vector3.ONE, Vector3(1.0, 1.15, 0.0), _make_glow(Color(1.0, 0.85, 0.95), 5.0))

	# Cyan spine dashes + magenta wingtip running lights.
	var cyan_glow := _make_glow(Color(0.20, 0.85, 1.0), 3.0)
	var magenta_glow := _make_glow(Color(1.0, 0.28, 0.62), 3.0)
	for i in range(4):
		builder.add_box("SpineDash_%d" % i, Vector3(1.1, 0.10, 0.12), Vector3(7.5 - float(i) * 4.2, 1.02, 0.0), cyan_glow)
	for side in [-1.0, 1.0]:
		builder.add_box("WingtipLight", Vector3(1.4, 0.12, 0.12), Vector3(-7.5, 0.75, side * 4.7), magenta_glow, Vector3(0.0, side * -18.0, 0.0))

	# Four engine bells at the stern (local -X), blue plasma.
	var nozzle_profile := [
		Vector2(0.00, 0.52), Vector2(0.35, 0.62), Vector2(0.70, 0.78),
		Vector2(0.95, 0.90), Vector2(1.05, 0.82),
	]
	var plume_profile := [
		Vector2(0.00, 0.84), Vector2(-0.10, 1.00), Vector2(-0.30, 0.78),
		Vector2(-0.60, 0.44), Vector2(-0.85, 0.16), Vector2(-1.00, 0.02),
	]
	var plume_mat := _make_plume_mat(Color(0.55, 0.90, 1.0), Color(0.10, 0.45, 1.0), 1.05, 3.2, 0.55, 28.0, 0.1)
	var plume_inner_mat := _make_plume_mat(Color(0.92, 0.99, 1.0), Color(0.45, 0.55, 1.0), 1.25, 2.4, 0.30, 40.0, 0.37)
	var engine_slots := [
		Vector3(-11.8, 0.0, -3.2), Vector3(-11.8, 0.0, -1.1),
		Vector3(-11.8, 0.0, 1.1), Vector3(-11.8, 0.0, 3.2),
	]
	for i in range(engine_slots.size()):
		var slot: Vector3 = engine_slots[i]
		builder.add_lathe_body("Nozzle_%d" % i, nozzle_profile, slot, _palette.dark_frame_mat, 16)
		var po := builder.add_lathe_body("PlumeOuter_%d" % i, plume_profile, slot + Vector3(-1.1, 0.0, 0.0), plume_mat, 16, Vector3(0.0, 180.0, 0.0))
		var base_o := Vector3(3.6, 0.66, 0.66)
		po.scale = base_o
		po.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_plumes.append({"node": po, "base": base_o, "speed": 20.0 + float(i) * 3.0, "phase": float(i) * 1.5})
		var pi := builder.add_lathe_body("PlumeInner_%d" % i, plume_profile, slot + Vector3(-1.1, 0.0, 0.0), plume_inner_mat, 14, Vector3(0.0, 180.0, 0.0))
		var base_i := Vector3(2.3, 0.36, 0.36)
		pi.scale = base_i
		pi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_plumes.append({"node": pi, "base": base_i, "speed": 27.0 + float(i) * 3.5, "phase": 0.5 + float(i) * 1.9})

	var light := OmniLight3D.new()
	light.name = "CoreLight"
	light.position = Vector3(1.0, 2.4, 0.0)
	light.light_color = Color(0.65, 0.55, 1.0)
	light.light_energy = 2.6
	light.omni_range = 16.0
	light.shadow_enabled = false
	_hull_root.add_child(light)


func _make_glow(color: Color, energy: float) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = color
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.emission_enabled = true
	m.emission = color
	m.emission_energy_multiplier = energy
	return m


func _make_plume_mat(edge: Color, core: Color, intensity: float, step: float, base: float, speed: float, offset: float) -> ShaderMaterial:
	# Reuse the dreadnought plume shader setup if available; fall back to glow.
	var plume_shader: Shader = load("res://shaders/engine_plume.gdshader") if ResourceLoader.exists("res://shaders/engine_plume.gdshader") else null
	if plume_shader == null:
		var m := ShaderMaterial.new()
		return m
	var mat := ShaderMaterial.new()
	mat.shader = plume_shader
	mat.set_shader_parameter("edge_color", edge)
	mat.set_shader_parameter("core_color", core)
	mat.set_shader_parameter("intensity", intensity)
	mat.set_shader_parameter("step", step)
	mat.set_shader_parameter("base", base)
	mat.set_shader_parameter("speed", speed)
	mat.set_shader_parameter("offset", offset)
	return mat


func _build_turrets() -> void:
	# Two wing-root turrets (local X is nose -> after yaw they sit at world
	# X/Z offsets that read as the left/right shoulders from above).
	for idx in range(2):
		var side: float = -1.0 if idx == 0 else 1.0
		var root := Node3D.new()
		root.name = "Turret_%d" % idx
		# Local hull coords: x along nose axis, z across. Mount on the sponsons.
		root.position = Vector3(0.5, 1.15, side * 5.6)
		_hull_root.add_child(root)

		var pivot := Node3D.new()
		pivot.name = "TurretPivot"
		root.add_child(pivot)

		var builder := ShipPart.new()
		builder.name = "TurretBuilder"
		pivot.add_child(builder)
		builder.add_lofted_body("BarrelHousing", [
			{"x": -0.9, "y": 0.0, "h": 0.55, "w": 0.95, "top_bevel": 0.50, "bot_bevel": 0.58, "chine_h": 0.38},
			{"x":  0.0, "y": 0.0, "h": 0.66, "w": 1.10, "top_bevel": 0.50, "bot_bevel": 0.58, "chine_h": 0.38},
			{"x":  0.6, "y": 0.0, "h": 0.58, "w": 1.00, "top_bevel": 0.50, "bot_bevel": 0.58, "chine_h": 0.38},
		], Vector3.ZERO, _palette.secondary_mat, Vector3.ZERO, false)
		builder.add_lathe_body("Barrel", [
			Vector2(-0.5, 0.15), Vector2(-1.6, 0.13), Vector2(-2.8, 0.11), Vector2(-3.2, 0.17), Vector2(-3.45, 0.13),
		], Vector3(0.0, 0.0, 0.0), _palette.dark_frame_mat, 12)
		builder.add_box("TurretStripe", Vector3(1.0, 0.10, 0.10), Vector3(0.1, 0.30, 0.58), _make_glow(Color(1.0, 0.30, 0.60), 3.2))

		var muzzle := Marker3D.new()
		muzzle.name = "Muzzle"
		muzzle.position = Vector3(-3.6, 0.0, 0.0)
		pivot.add_child(muzzle)

		# Shooter hardpoint (BossHardpoint kind "turret") driven by this script.
		# BossHardpoint.take_damage() calls boss.damage_hardpoint(self, n),
		# so point `boss` back at this carrier and tag the turret index.
		var hp := preload("res://scripts/boss_hardpoint.gd").new()
		hp.name = "TurretHardpoint_%d" % idx
		hp.set("boss", self)
		hp.set("kind", "turret")
		hp.set("hp", turret_hp)
		hp.set("max_hp", turret_hp)
		hp.position = Vector3(0.0, 0.4, 0.0)
		root.add_child(hp)
		var shape := BoxShape3D.new()
		shape.size = Vector3(3.4, 2.4, 3.4)
		var col := CollisionShape3D.new()
		col.shape = shape
		hp.add_child(col)
		hp.set_meta("final_turret_index", idx)
		_turrets.append({"node": hp, "alive": true, "pivot": pivot, "muzzle": muzzle, "root": root, "cooldown": randf_range(1.2, 2.2)})


func _build_collision() -> void:
	# Wide flat hull collider (generous in Y so flight altitude never misses).
	var shape := BoxShape3D.new()
	shape.size = Vector3(19.0, 6.0, 26.0)
	var col := CollisionShape3D.new()
	col.name = "HullCollision"
	col.shape = shape
	col.position = Vector3(0.0, 0.0, -1.0)
	add_child(col)


func _on_body_entered(body: Node3D) -> void:
	if _dying or _dead:
		return
	if body.name == "Player" and body.has_method("take_hit"):
		body.take_hit(1)


# ---------------------------------------------------------------------------
# Behaviour
# ---------------------------------------------------------------------------

func _physics_process(delta: float) -> void:
	if _dying:
		_process_death(delta)
		return
	if _dead:
		return
	_time += delta

	# Entry: glide from the far edge to the home line, then it is targetable.
	if not _entered:
		global_position.z = move_toward(global_position.z, HOME_Z, 7.5 * delta)
		if global_position.z >= HOME_Z - 0.05:
			_entered = true
		return

	# Strafe side to side; surge toward the player every few seconds.
	var strafe_speed: float = 3.2 if phase == 1 else 5.0
	global_position.x += _strafe_dir * strafe_speed * delta
	if global_position.x > ARENA_HALF_X:
		global_position.x = ARENA_HALF_X
		_strafe_dir = -1.0
	elif global_position.x < -ARENA_HALF_X:
		global_position.x = -ARENA_HALF_X
		_strafe_dir = 1.0

	_surge_timer -= delta
	if _surge_timer <= 0.0 and not _surging:
		_surging = true
		_surge_timer = randf_range(5.0, 7.5) if phase == 1 else randf_range(3.6, 5.2)
	var target_z: float = SURGE_Z if _surging else HOME_Z
	global_position.z = move_toward(global_position.z, target_z, (4.5 if _surging else 3.0) * delta)
	if _surging and absf(global_position.z - SURGE_Z) < 0.4:
		_surging = false

	# Gentle hover bob + bank into the strafe.
	_hull_root.rotation.z = lerpf(_hull_root.rotation.z, -_strafe_dir * deg_to_rad(4.0), minf(delta * 3.0, 1.0))

	_update_plumes()
	_update_turrets(delta)
	_update_fans(delta)
	if phase == 2:
		_update_escorts(delta)

	if _flash > 0.0:
		_flash = maxf(_flash - delta * 6.0, 0.0)
		_set_flash(_flash)


func _update_turrets(delta: float) -> void:
	var player := _get_player()
	for t in _turrets:
		if not bool(t["alive"]):
			continue
		var pivot: Node3D = t["pivot"]
		var muzzle: Marker3D = t["muzzle"]
		if player != null and is_instance_valid(player):
			# Aim the pivot yaw at the player in the ground plane. The pivot
			# lives under the yawed hull root; steer in hull-local space by
			# aiming -X (barrel dir) at the target transformed into hull space.
			var to_player_world: Vector3 = player.global_position - muzzle.global_position
			to_player_world.y = 0.0
			if to_player_world.length_squared() > 0.01:
				var local_dir: Vector3 = _hull_root.global_transform.basis.inverse() * to_player_world.normalized()
				var target_yaw: float = atan2(-local_dir.z, -local_dir.x)
				pivot.rotation.y = lerp_angle(pivot.rotation.y, target_yaw, minf(delta * 2.2, 1.0))
		t["cooldown"] = float(t["cooldown"]) - delta
		if float(t["cooldown"]) <= 0.0:
			t["cooldown"] = randf_range(1.9, 2.8) if phase == 1 else randf_range(1.3, 2.0)
			_fire_from(muzzle.global_position, player)


func _update_fans(delta: float) -> void:
	_fan_timer -= delta
	if _fan_timer > 0.0:
		return
	_fan_timer = 3.4 if phase == 1 else 2.4
	var base_angles: Array[float] = [0.0, -0.28, 0.28] as Array[float] if phase == 1 else [0.0, -0.42, -0.18, 0.18, 0.42] as Array[float]
	var forward := Vector3(0.0, 0.0, 1.0)
	for a in base_angles:
		var dir: Vector3 = forward.rotated(Vector3.UP, a)
		_spawn_bolt(global_position + Vector3(-2.0, 0.0, 13.0), dir)
		_spawn_bolt(global_position + Vector3(2.0, 0.0, 13.0), dir)


func _update_escorts(delta: float) -> void:
	_escort_timer -= delta
	if _escort_timer > 0.0:
		return
	_escort_timer = 10.0
	var root := get_tree().current_scene if get_tree().current_scene else get_parent()
	if root == null:
		return
	var enemies_root: Node = root.get_node_or_null("Enemies")
	if enemies_root == null or not is_instance_valid(enemies_root):
		return
	for i in range(2):
		var hunter = preload("res://scripts/hunter.gd").new()
		hunter.name = "Hunter"
		enemies_root.add_child(hunter)
		hunter.global_position = Vector3(global_position.x + (-6.0 if i == 0 else 6.0), 0.0, global_position.z - 4.0)
		hunter.set_meta("hunter", true)


func _fire_from(from_pos: Vector3, player: Node3D) -> void:
	if player == null or not is_instance_valid(player):
		return
	var to_player: Vector3 = player.global_position - from_pos
	to_player.y = 0.0
	if to_player.length_squared() < 0.01:
		return
	_spawn_bolt(from_pos, to_player.normalized())
	Sfx.play_enemy_laser(self)


func _spawn_bolt(from_pos: Vector3, dir: Vector3) -> void:
	if enemy_bullet_scene == null:
		return
	var root := get_tree().current_scene if get_tree().current_scene else get_parent()
	if root == null:
		return
	var bullet = enemy_bullet_scene.instantiate()
	bullet.set("direction", dir.normalized())
	root.add_child(bullet)
	bullet.global_position = from_pos


func _get_player() -> Node3D:
	var root := get_tree().current_scene if get_tree().current_scene else get_parent()
	if root == null:
		return null
	return root.get_node_or_null("Player") as Node3D


func _update_plumes() -> void:
	for p in _plumes:
		var node: MeshInstance3D = p["node"]
		if not is_instance_valid(node):
			continue
		var base: Vector3 = p["base"]
		var flicker: float = 0.88 + 0.16 * sin(_time * float(p["speed"]) + float(p["phase"]))
		node.scale = Vector3(base.x * flicker, base.y, base.z)


func _set_flash(amount: float) -> void:
	for mat in _flash_mats:
		if mat:
			mat.set_shader_parameter("flash", amount)


# ---------------------------------------------------------------------------
# Damage: the hull itself takes damage; turret hardpoints report back here.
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


## BossHardpoint contract: bullets hit the turret hardpoint, which forwards
## here. Non-lethal hits just play the hit sound/flash; lethal ones destroy
## the turret (stops its firing, updates HUD pips) and chip the hull.
## `final_turret_index` metadata ties each hardpoint to its turret slot.
func damage_hardpoint(hp_node, amount: int) -> void:
	if _dying or _dead or not _entered or amount <= 0:
		return
	if hp_node == null or not is_instance_valid(hp_node) or not bool(hp_node.get("alive")):
		return
	if String(hp_node.get("kind")) != "turret":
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
	pivot.rotation.z = deg_to_rad(35.0)
	var hp_node: Node = _turrets[index]["node"]
	if hp_node != null and is_instance_valid(hp_node) and hp_node.has_method("disable"):
		hp_node.call("disable")
	var root := get_tree().current_scene if get_tree().current_scene else get_parent()
	if root:
		ExplosionVFX.spawn(root, (pivot as Node3D).global_position, 1.6)
	Sfx.play_explosion(self, false)
	# Turret kill rewards damage straight to the hull as well.
	take_damage(20)
	# take_damage() may have started the death sequence; make sure the
	# hardpoint stays disabled either way.
	var hp_after: Node = _turrets[index]["node"]
	if hp_after != null and is_instance_valid(hp_after) and hp_after.has_method("disable"):
		hp_after.call("disable")


func _enter_phase_two() -> void:
	phase = 2
	if _core_mat:
		_core_mat.albedo_color = Color(1.0, 0.62, 0.28)
		_core_mat.emission = Color(1.0, 0.62, 0.28)
		_core_mat.emission_energy_multiplier = 5.0
	_surge_timer = 1.5
	_fan_timer = 0.6
	_escort_timer = 4.0
	var root := get_tree().current_scene if get_tree().current_scene else get_parent()
	if root:
		ExplosionVFX.spawn(root, global_position + Vector3(0.0, 0.0, 8.0), 2.2)
	Sfx.play_explosion(self, true)


func _die() -> void:
	if _dying or _dead:
		return
	_dying = true
	hull_hp = 0
	monitorable = false
	set_deferred("monitorable", false)
	monitoring = false
	set_deferred("monitoring", false)
	for t in _turrets:
		var hp_node: Node = t["node"]
		if hp_node != null and is_instance_valid(hp_node) and hp_node.has_method("disable"):
			hp_node.call("disable")
	_death_timer = 0.0
	_death_burst_timer = 0.0
	_death_bursts_left = 20
	_death_finalized = false
	var root := get_tree().current_scene if get_tree().current_scene else get_parent()
	if root != null and root.has_method("add_score"):
		root.add_score(score_value)
	if root != null:
		ExplosionVFX.spawn_white(root, global_position + Vector3(0.0, 0.0, 4.0), 3.0)
	Sfx.play_explosion(self, true)
	defeated.emit()


func _process_death(delta: float) -> void:
	_death_timer += delta
	_update_plumes()
	if not _death_finalized:
		_death_burst_timer -= delta
		if _death_bursts_left > 0 and _death_burst_timer <= 0.0:
			_death_bursts_left -= 1
			_death_burst_timer = randf_range(0.06, 0.14)
			var root := get_tree().current_scene if get_tree().current_scene else get_parent()
			if root:
				ExplosionVFX.spawn(root, global_position + Vector3(randf_range(-9.0, 9.0), 0.0, randf_range(-11.0, 13.0)), randf_range(0.9, 1.8))
			if _death_bursts_left % 3 == 0:
				Sfx.play_explosion(self, _death_bursts_left % 6 == 0)
		global_position.y -= delta * (0.5 + _death_timer * 1.2) * 0.4
		_hull_root.rotation.z = lerp_angle(_hull_root.rotation.z, deg_to_rad(7.0), minf(delta * 1.2, 1.0))
		if _death_bursts_left <= 0:
			_death_finalized = true
			_death_timer = 0.0
	else:
		if _death_timer > 1.6:
			_dead = true
			var root2 := get_tree().current_scene if get_tree().current_scene else get_parent()
			if root2:
				ExplosionVFX.spawn_white(root2, global_position, 3.4)
			Sfx.play_explosion(self, true)
			queue_free()
