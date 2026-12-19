extends Area3D
class_name Hunter

## Aggressive phase-2 patrol craft. Unlike the side-view raiders it STAYS on
## screen: it flies in from the right edge (world +X, the direction the player
## is firing toward), then strafes left-to-right across the top-down arena,
## weaving in depth (Z) and banking hard, firing 3-round bursts at the player.
## Leaves the arena briefly (or dies) once shot down a few times --
## main.gd keeps up to 3 hunters airborne during the patrol window.

@export var health: int = 6
@export var score_value: int = 400
@export var cruise_speed: float = 10.5
@export var weave_amplitude: float = 4.5
@export var weave_frequency: float = 1.9
@export var bullet_scene: PackedScene = preload("res://scenes/enemy_bullet.tscn")

const ARENA_HALF_X := 30.0
const ARENA_HALF_Z := 16.0
const SPAWN_X := 46.0

var _time: float = 0.0
var _base_x: float = 0.0
var _base_z: float = 0.0
var _dir: float = 1.0
var _entered: bool = false
var _fire_timer: float = 1.4
var _burst_left: int = 0
var _burst_timer: float = 0.0
var _hit_flash_timer: float = 0.0
var _visual_root: Node3D
var _palette: ShipPalette
var _flash_mats: Array[ShaderMaterial] = []


func _ready() -> void:
	# Generous flat collision so the player's -Z bolts connect reliably.
	var shape := BoxShape3D.new()
	shape.size = Vector3(3.4, 2.8, 4.6)
	var col := CollisionShape3D.new()
	col.shape = shape
	add_child(col)
	_base_x = global_position.x
	_base_z = global_position.z
	_dir = -1.0
	body_entered.connect(_on_body_entered)
	_build_mesh()


func is_targetable() -> bool:
	return _entered


func _build_mesh() -> void:
	_visual_root = Node3D.new()
	_visual_root.name = "HunterVisual"
	add_child(_visual_root)

	# Sleeker violet raider, nose toward +Z in local space (we yaw the visual
	# root to face travel direction each frame).
	_palette = ShipPalette.new(
		Color(0.30, 0.16, 0.44),
		Color(0.10, 0.06, 0.20),
		Color(1.0, 0.35, 0.20),
		Color(1.0, 0.55, 0.18)
	)
	_flash_mats = [_palette.primary_mat, _palette.secondary_mat, _palette.dark_frame_mat]

	var builder := ShipPart.new()
	builder.name = "HunterBuilder"
	_visual_root.add_child(builder)

	builder.add_lofted_body("Hull", [
		{"x": -1.5, "y": 0.0, "h": 0.62, "w": 0.80, "top_bevel": 0.45, "bot_bevel": 0.45, "chine_h": 0.35},
		{"x":  0.0, "y": 0.0, "h": 0.85, "w": 1.10, "top_bevel": 0.42, "bot_bevel": 0.42, "chine_h": 0.32},
		{"x":  1.5, "y": 0.05, "h": 0.42, "w": 0.60, "top_bevel": 0.38, "bot_bevel": 0.38, "chine_h": 0.30},
	], Vector3.ZERO, _palette.primary_mat, Vector3.ZERO, true)

	for side in [-1.0, 1.0]:
		var s := "R" if side > 0.0 else "L"
		builder.add_airfoil_wing("Wing_" + s, side, 1.5, 0.42, 1.7, 0.62, -0.22, 0.20, 0.06, Vector3(-0.15, 0.0, side * 0.5), _palette.accent_mat, 0.15)
		builder.add_airfoil_fin("Fin_" + s, 1.0, 0.38, 0.85, -0.5, 0.12, 0.05, Vector3(0.25, -0.18, side * 2.0), _palette.secondary_mat, Vector3(side * -26.0, 0.0, 0.0))

	var glow_mat := _palette.accent_mat
	builder.add_sphere("Eye", 0.20, Vector3(1.6, 0.55, 0.9), Vector3(0.5, 0.18, 0.0), glow_mat)

	# Twin exhausts at the tail.
	var plume_profile := [
		Vector2(0.00, 0.84), Vector2(-0.10, 1.00), Vector2(-0.30, 0.78),
		Vector2(-0.60, 0.44), Vector2(-0.85, 0.16), Vector2(-1.00, 0.02),
	]
	for side in [-1.0, 1.0]:
		var s2 := "R" if side > 0.0 else "L"
		var po := builder.add_lathe_body("PlumeOuter_" + s2, plume_profile, Vector3(-1.55, 0.0, side * 0.28), _palette.plume_outer_mat, 14)
		po.scale = Vector3(1.7, 0.34, 0.34)
		po.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		var pi := builder.add_lathe_body("PlumeInner_" + s2, plume_profile, Vector3(-1.55, 0.0, side * 0.28), _palette.plume_inner_mat, 12)
		pi.scale = Vector3(1.0, 0.18, 0.18)
		pi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF


func _physics_process(delta: float) -> void:
	_time += delta
	var pos := global_position

	if not _entered:
		# Glide in from the right edge (+X) toward the patrol line.
		pos.x = move_toward(pos.x, ARENA_HALF_X - 3.0, 9.0 * delta)
		pos.z = move_toward(pos.z, _base_z, 6.0 * delta)
		if pos.x <= ARENA_HALF_X - 3.0 + 0.01:
			_entered = true
			_dir = -1.0
	else:
		# Strafe back and forth along X (left-to-right arena), weaving in Z.
		pos.x += _dir * cruise_speed * delta
		if pos.x > ARENA_HALF_X:
			pos.x = ARENA_HALF_X
			_dir = -1.0
		elif pos.x < -ARENA_HALF_X:
			pos.x = -ARENA_HALF_X
			_dir = 1.0
		pos.z = _base_z + sin(_time * weave_frequency) * weave_amplitude * 0.5

	global_position = pos

	# Face travel direction, bank into the weave. Local +X is the nose.
	# Godot yaw about +Y: rotation.y = atan2(-h.z, h.x) points local +X
	# along heading h in the ground plane (h = +X -> 0, -X -> PI, -Z -> PI/2).
	if _visual_root:
		var heading := Vector3(_dir, 0.0, 0.0) if _entered else Vector3(-1.0, 0.0, 0.0)
		var yaw: float = atan2(-heading.z, heading.x)
		_visual_root.rotation.y = lerp_angle(_visual_root.rotation.y, yaw, minf(delta * 6.0, 1.0))
		var bank: float = clampf(cos(_time * weave_frequency) * weave_amplitude * 0.05, -0.5, 0.5) * _dir
		_visual_root.rotation.x = lerp_angle(_visual_root.rotation.x, bank, minf(delta * 6.0, 1.0))

	if _hit_flash_timer > 0.0:
		_hit_flash_timer -= delta
		if _hit_flash_timer <= 0.0:
			_set_hit_flash(0.0)

	if _entered:
		_update_firing(delta)


func _update_firing(delta: float) -> void:
	if _burst_left > 0:
		_burst_timer -= delta
		if _burst_timer <= 0.0:
			_burst_timer = 0.16
			_burst_left -= 1
			_fire_bolt()
		return
	_fire_timer -= delta
	if _fire_timer <= 0.0:
		_fire_timer = randf_range(1.5, 2.6)
		_burst_left = 3
		_burst_timer = 0.0


func _fire_bolt() -> void:
	if bullet_scene == null:
		return
	var root := get_tree().current_scene
	if root == null:
		return
	var player := root.get_node_or_null("Player") as Node3D
	if player == null or not is_instance_valid(player):
		return
	# Aim at the player's actual position in the ground plane.
	var spawn_pos := global_position + Vector3(-1.6, 0.0, 0.0)
	var to_player := player.global_position - spawn_pos
	to_player.y = 0.0
	if to_player.length_squared() < 0.01:
		return
	var bullet = bullet_scene.instantiate()
	bullet.set("direction", to_player.normalized())
	root.add_child(bullet)
	bullet.global_position = spawn_pos
	Sfx.play_enemy_laser(self)


func take_damage(amount: int) -> void:
	health -= amount
	if health <= 0:
		die()
	else:
		Sfx.play_hit(self)
		_hit_flash_timer = 0.09
		_set_hit_flash(1.0)


func _set_hit_flash(amount: float) -> void:
	for mat in _flash_mats:
		if mat:
			mat.set_shader_parameter("flash", amount)


func die() -> void:
	var root_parent := get_tree().current_scene if get_tree().current_scene else get_parent()
	if root_parent:
		ExplosionVFX.spawn(root_parent, global_position, randf_range(0.95, 1.3))
		if root_parent.has_method("add_score"):
			root_parent.add_score(score_value)
	Sfx.play_explosion(self, false)
	queue_free()


func _on_body_entered(body: Node3D) -> void:
	if body.name == "Player":
		if body.has_method("take_hit"):
			body.take_hit(1)
		die()
