extends Area3D

enum FlightPattern { STRAIGHT, SINE_WAVE, SWOOP }

@export var speed: float = 11.0
@export var health: int = 2
@export var flight_pattern: FlightPattern = FlightPattern.SINE_WAVE
@export var wave_amplitude: float = 3.2
@export var wave_frequency: float = 2.2
@export var enemy_bullet_scene: PackedScene = preload("res://scenes/enemy_bullet.tscn")
@export var fire_interval_min: float = 1.6
@export var fire_interval_max: float = 3.4
@export var fire_chance: float = 0.65
@export var score_value: int = 100

var _time: float = 0.0
var _base_y: float = 0.0
var _hit_flash_timer: float = 0.0
var _fire_timer: float = 1.2
var _visual_root: Node3D
var _palette: ShipPalette
var _flash_mats: Array[ShaderMaterial] = []


func _ready() -> void:
	_base_y = global_position.y
	_fire_timer = randf_range(0.7, fire_interval_max)
	if not body_entered.is_connected(_on_body_entered):
		body_entered.connect(_on_body_entered)
	_build_drone_mesh()


func _build_drone_mesh() -> void:
	# Hide placeholder box mesh if present in scene
	var old_mesh := get_node_or_null("MeshInstance3D")
	if old_mesh:
		old_mesh.visible = false

	_visual_root = Node3D.new()
	_visual_root.name = "DroneVisual"
	add_child(_visual_root)

	# Dark raider armor with hot red-orange glow (enemy readability against the neon skyline).
	_palette = ShipPalette.new(
		Color(0.105, 0.105, 0.165),
		Color(0.045, 0.048, 0.082),
		Color(0.82, 0.09, 0.13),
		Color(1.0, 0.30, 0.12)
	)
	_flash_mats = [_palette.primary_mat, _palette.secondary_mat, _palette.dark_frame_mat]

	var glow_mat := StandardMaterial3D.new()
	glow_mat.albedo_color = Color(1.0, 0.45, 0.25)
	glow_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	glow_mat.emission_enabled = true
	glow_mat.emission = Color(1.0, 0.28, 0.10)
	glow_mat.emission_energy_multiplier = 5.0

	# Enemy faces -X (left toward player), using ShipPart helpers rotated 180 deg on Y
	var builder := ShipPart.new()
	builder.rotation_degrees = Vector3(0.0, 180.0, 0.0)
	_visual_root.add_child(builder)

	# Sleek angular alien/raider fuselage
	builder.add_lofted_body("EnemyHull", [
		{"x": -1.35, "y": 0.0, "h": 0.72, "w": 0.92, "top_bevel": 0.45, "bot_bevel": 0.45, "chine_h": 0.35},
		{"x":  0.00, "y": 0.0, "h": 0.95, "w": 1.25, "top_bevel": 0.42, "bot_bevel": 0.42, "chine_h": 0.32},
		{"x":  1.55, "y": -0.06, "h": 0.32, "w": 0.40, "top_bevel": 0.38, "bot_bevel": 0.38, "chine_h": 0.28},
	], Vector3.ZERO, _palette.primary_mat, Vector3.ZERO, true)

	# Dark armored belly keel
	builder.add_lofted_body("EnemyBelly", [
		{"x": -1.30, "y": -0.34, "h": 0.34, "w": 0.74, "top_bevel": 0.9, "bot_bevel": 0.34, "chine_h": 0.35},
		{"x":  0.10, "y": -0.42, "h": 0.40, "w": 0.92, "top_bevel": 0.9, "bot_bevel": 0.32, "chine_h": 0.35},
		{"x":  1.20, "y": -0.28, "h": 0.24, "w": 0.48, "top_bevel": 0.9, "bot_bevel": 0.36, "chine_h": 0.35},
	], Vector3.ZERO, _palette.dark_frame_mat, Vector3.ZERO, true)

	# Swept predator wings with red leading-edge blades
	for side in [-1.0, 1.0]:
		var s := "R" if side > 0.0 else "L"
		builder.add_airfoil_wing("Wing_" + s, side, 1.55, 0.45, 1.65, 0.65, -0.25, 0.22, 0.07, Vector3(-0.2, 0.0, side * 0.55), _palette.accent_mat, 0.15)
		builder.add_airfoil_wing("WingBlade_" + s, side, 0.6, 0.28, 1.5, 0.62, -0.22, 0.10, 0.04, Vector3(0.42, 0.09, side * 0.62), _palette.dark_frame_mat, 0.18)
		# Canted wingtip blade fins
		builder.add_airfoil_fin("WingFin_" + s, 1.05, 0.38, 0.82, -0.5, 0.12, 0.05, Vector3(0.28, -0.22, side * 2.05), _palette.secondary_mat, Vector3(side * -28.0, 0.0, 0.0))

	# Dorsal spine blade
	builder.add_airfoil_fin("DorsalFin", 1.5, 0.42, 0.9, -0.7, 0.14, 0.05, Vector3(-0.45, 0.36, 0.0), _palette.secondary_mat)

	# Glowing crimson sensor eye
	builder.add_sphere("VisorEye", 0.24, Vector3(1.7, 0.50, 0.88), Vector3(0.46, 0.20, 0.0), glow_mat)

	# Additive twin plasma exhaust trails (unit lathe scaled to length / radius)
	var plume_profile := [
		Vector2( 0.00, 0.84),
		Vector2(-0.10, 1.00),
		Vector2(-0.30, 0.78),
		Vector2(-0.60, 0.44),
		Vector2(-0.85, 0.16),
		Vector2(-1.00, 0.02),
	]
	for side in [-1.0, 1.0]:
		var s := "R" if side > 0.0 else "L"
		var plume_outer := builder.add_lathe_body("PlumeOuter_" + s, plume_profile, Vector3(-1.45, 0.0, side * 0.30), _palette.plume_outer_mat, 16)
		plume_outer.scale = Vector3(2.1, 0.42, 0.42)
		plume_outer.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		var plume_inner := builder.add_lathe_body("PlumeInner_" + s, plume_profile, Vector3(-1.45, 0.0, side * 0.30), _palette.plume_inner_mat, 14)
		plume_inner.scale = Vector3(1.25, 0.22, 0.22)
		plume_inner.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF



func _physics_process(delta: float) -> void:
	_time += delta
	global_position.x -= speed * delta

	var prev_y := global_position.y
	match flight_pattern:
		FlightPattern.SINE_WAVE:
			global_position.y = _base_y + sin(_time * wave_frequency) * wave_amplitude
		FlightPattern.SWOOP:
			global_position.y = _base_y + sin(_time * wave_frequency * 0.75) * (wave_amplitude * 1.45)
		_:
			pass

	# Subtle banking tilt matching vertical motion
	if _visual_root:
		var vy := (global_position.y - prev_y) / maxf(delta, 0.001)
		var target_roll: float = clampf(-vy * 0.06, -0.65, 0.65)
		_visual_root.rotation.x = lerp_angle(_visual_root.rotation.x, target_roll, 0.12)

	if _hit_flash_timer > 0.0:
		_hit_flash_timer -= delta
		if _hit_flash_timer <= 0.0:
			_set_hit_flash(0.0)

	_fire_timer -= delta
	if _fire_timer <= 0.0:
		_fire_timer = randf_range(fire_interval_min, fire_interval_max)
		if randf() <= fire_chance:
			_try_fire_at_player()

	# Clean up well off the left edge
	if global_position.x < -50.0:
		queue_free()


func _try_fire_at_player() -> void:
	if enemy_bullet_scene == null:
		return
	var root := get_tree().current_scene
	if root == null:
		return
	var player := root.get_node_or_null("Player") as Node3D
	if player == null or not is_instance_valid(player):
		return
	# Only fire while on-screen and ahead of the player.
	if global_position.x > 34.0 or global_position.x < player.global_position.x + 4.0:
		return

	var spawn_pos := global_position + Vector3(-1.55, -0.06, 0.0)
	var to_player := Vector3(
		player.global_position.x - spawn_pos.x,
		player.global_position.y - spawn_pos.y,
		0.0
	)
	if to_player.length_squared() < 0.01:
		return
	var dir := to_player.normalized()
	if dir.x > -0.35:
		return

	var bullet := enemy_bullet_scene.instantiate()
	bullet.direction = dir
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
