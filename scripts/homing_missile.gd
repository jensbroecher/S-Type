class_name HomingMissile
extends Area3D

@export var detach_duration: float = 0.24
@export var detach_speed_y: float = 11.5
@export var max_speed: float = 46.0
@export var acceleration: float = 95.0
@export var turn_rate: float = 5.4
@export var blast_radius: float = 9.5
@export var max_lifetime: float = 4.6

var launch_side: float = 1.0  # +1.0 detaches upward, -1.0 detaches downward
## Detach direction for the pre-ignition drift (defaults to +/-Y). Top-down
## sets this to +/-Z so missiles peel off sideways on the ground plane.
var launch_axis: Vector3 = Vector3.UP
var initial_velocity: Vector3 = Vector3.ZERO
var preferred_target: Node3D = null

var _age: float = 0.0
var _ignited: bool = false
var _velocity: Vector3 = Vector3.ZERO
var _detonated: bool = false
var _target: Node3D = null
var _trail_timer: float = 0.0
var _plume_outer: MeshInstance3D
var _plume_inner: MeshInstance3D
var _trail_mat: StandardMaterial3D


func _ready() -> void:
	area_entered.connect(_on_area_entered)
	body_entered.connect(_on_body_entered)

	_velocity = Vector3(
		initial_velocity.x * 0.25 - 2.0,
		initial_velocity.y * 0.25,
		initial_velocity.z * 0.25
	) + launch_axis * detach_speed_y * launch_side
	_build_visuals()
	_update_orientation()


func _build_visuals() -> void:
	# Collision shape
	var shape := SphereShape3D.new()
	shape.radius = 0.45
	var col := CollisionShape3D.new()
	col.shape = shape
	add_child(col)

	# Sleek white/silver missile body oriented along +X
	var body_mat := StandardMaterial3D.new()
	body_mat.albedo_color = Color(0.90, 0.93, 0.98)
	body_mat.metallic = 0.65
	body_mat.roughness = 0.28

	var tip_mat := StandardMaterial3D.new()
	tip_mat.albedo_color = Color(0.95, 0.22, 0.18)
	tip_mat.metallic = 0.3
	tip_mat.roughness = 0.35
	tip_mat.emission_enabled = true
	tip_mat.emission = Color(1.0, 0.25, 0.18)
	tip_mat.emission_energy_multiplier = 0.8

	var fin_mat := StandardMaterial3D.new()
	fin_mat.albedo_color = Color(0.24, 0.28, 0.36)
	fin_mat.metallic = 0.7
	fin_mat.roughness = 0.35

	var cyl := CylinderMesh.new()
	cyl.top_radius = 0.11
	cyl.bottom_radius = 0.11
	cyl.height = 0.92
	cyl.radial_segments = 10
	var body := MeshInstance3D.new()
	body.mesh = cyl
	body.material_override = body_mat
	body.rotation_degrees.z = -90.0
	body.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(body)

	var cone := CylinderMesh.new()
	cone.top_radius = 0.01
	cone.bottom_radius = 0.11
	cone.height = 0.34
	cone.radial_segments = 10
	var nose := MeshInstance3D.new()
	nose.mesh = cone
	nose.material_override = tip_mat
	nose.position = Vector3(0.62, 0.0, 0.0)
	nose.rotation_degrees.z = -90.0
	nose.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(nose)

	# Tail fins
	for angle in [0.0, 90.0]:
		var fin_mesh := BoxMesh.new()
		fin_mesh.size = Vector3(0.26, 0.38, 0.03)
		var fin := MeshInstance3D.new()
		fin.mesh = fin_mesh
		fin.material_override = fin_mat
		fin.position = Vector3(-0.34, 0.0, 0.0)
		fin.rotation_degrees.x = angle
		fin.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(fin)

	# Thruster flame cones (hidden until engine ignites)
	var outer_mat := StandardMaterial3D.new()
	outer_mat.albedo_color = Color(0.85, 0.94, 1.0)
	outer_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	outer_mat.emission_enabled = true
	outer_mat.emission = Color(0.75, 0.92, 1.0)
	outer_mat.emission_energy_multiplier = 5.5

	var inner_mat := StandardMaterial3D.new()
	inner_mat.albedo_color = Color(1.0, 1.0, 1.0)
	inner_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	inner_mat.emission_enabled = true
	inner_mat.emission = Color(1.0, 1.0, 1.0)
	inner_mat.emission_energy_multiplier = 8.0

	var p_outer := CylinderMesh.new()
	p_outer.top_radius = 0.09
	p_outer.bottom_radius = 0.01
	p_outer.height = 0.72
	p_outer.radial_segments = 8
	_plume_outer = MeshInstance3D.new()
	_plume_outer.mesh = p_outer
	_plume_outer.material_override = outer_mat
	_plume_outer.position = Vector3(-0.82, 0.0, 0.0)
	_plume_outer.rotation_degrees.z = -90.0
	_plume_outer.visible = false
	_plume_outer.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_plume_outer)

	var p_inner := CylinderMesh.new()
	p_inner.top_radius = 0.05
	p_inner.bottom_radius = 0.005
	p_inner.height = 0.44
	p_inner.radial_segments = 8
	_plume_inner = MeshInstance3D.new()
	_plume_inner.mesh = p_inner
	_plume_inner.material_override = inner_mat
	_plume_inner.position = Vector3(-0.68, 0.0, 0.0)
	_plume_inner.rotation_degrees.z = -90.0
	_plume_inner.visible = false
	_plume_inner.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_plume_inner)

	_trail_mat = StandardMaterial3D.new()
	_trail_mat.albedo_color = Color(0.95, 0.97, 1.0, 0.75)
	_trail_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_trail_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_trail_mat.emission_enabled = true
	_trail_mat.emission = Color(0.88, 0.94, 1.0)
	_trail_mat.emission_energy_multiplier = 2.0


func _physics_process(delta: float) -> void:
	if _detonated:
		return
	_age += delta
	if _age >= max_lifetime:
		_detonate()
		return

	if not _ignited:
		# Stage 1: detach sideways (along launch_axis) before ignition.
		var detach_dir: Vector3 = launch_axis * launch_side
		var along: float = _velocity.dot(detach_dir)
		var new_along: float = move_toward(along, detach_speed_y * 0.3, 28.0 * delta)
		_velocity += detach_dir * (new_along - along)
		_velocity.x = move_toward(_velocity.x, 3.0, 18.0 * delta)
		global_position += _velocity * delta
		global_position.z = clampf(global_position.z, -26.0, 26.0)
		_update_orientation()
		if _age >= detach_duration:
			_ignite()
		return

	# Stage 2: ignited rocket flight with curved homing steering.
	if _target == null or not is_instance_valid(_target):
		_target = _acquire_target()

	var current_dir := _velocity.normalized() if _velocity.length_squared() > 0.001 else Vector3.RIGHT
	var desired_dir := Vector3.RIGHT
	if _target != null and is_instance_valid(_target):
		var to_target := _target.global_position - global_position
		if to_target.length() <= 1.25:
			_detonate()
			return
		desired_dir = to_target.normalized()

	# Steer in full 3D: rotate velocity toward the target (depth included).
	var speed: float = minf(_velocity.length() + acceleration * delta, max_speed)
	var flight_t: float = _age - detach_duration
	var effective_turn: float = lerpf(turn_rate * 0.72, turn_rate * 1.45, clampf(flight_t / 0.55, 0.0, 1.0))
	var new_dir := current_dir.slerp(desired_dir, clampf(effective_turn * delta, 0.0, 1.0))
	_velocity = new_dir * speed
	global_position += _velocity * delta
	global_position.z = clampf(global_position.z, -30.0, 30.0)
	_update_orientation()

	# Flicker ignited plume
	var flicker: float = 0.85 + 0.30 * sin(_age * 55.0)
	if _plume_outer:
		_plume_outer.scale = Vector3(1.0, flicker, 1.0)
	if _plume_inner:
		_plume_inner.scale = Vector3(1.0, 0.9 + 0.2 * flicker, 1.0)

	# Emit curved smoke/vapor trail puffs
	_trail_timer -= delta
	if _trail_timer <= 0.0:
		_trail_timer = 0.018
		_spawn_trail_puff()

	# Clean up if far off-screen with no targets (covers the top-down arena too)
	if global_position.x > 68.0 or global_position.x < -58.0 or absf(global_position.y) > 42.0 or global_position.z < -42.0 or global_position.z > 34.0:
		queue_free()


func _ignite() -> void:
	_ignited = true
	if _plume_outer:
		_plume_outer.visible = true
	if _plume_inner:
		_plume_inner.visible = true
	# Kick forward smoothly out of the detach drift so the curve swings cleanly toward targets.
	_velocity = Vector3(maxf(_velocity.x, 8.0), _velocity.y * 0.85, _velocity.z)
	if _target != null and is_instance_valid(_target):
		# Steer the ignited kick toward the target in the ground plane when
		# it sits far off the side-view axis (top-down arena).
		var to_t: Vector3 = _target.global_position - global_position
		to_t.z = clampf(to_t.z, -30.0, 12.0)
		if to_t.length_squared() > 1.0:
			_velocity = _velocity.lerp(to_t.normalized() * maxf(_velocity.length(), 10.0), 0.55)
	_target = preferred_target if (preferred_target != null and is_instance_valid(preferred_target)) else _acquire_target()
	Sfx.play_missile_ignite(self)


func _update_orientation() -> void:
	if _velocity.length_squared() > 0.001:
		var fwd := _velocity.normalized()
		var up_hint := Vector3.UP
		if absf(fwd.dot(up_hint)) > 0.99:
			up_hint = Vector3.RIGHT
		var y_axis := (up_hint - fwd * up_hint.dot(fwd)).normalized()
		var z_axis := fwd.cross(y_axis).normalized()
		global_transform.basis = Basis(fwd, y_axis, z_axis)


func _acquire_target() -> Node3D:
	var root := get_tree().current_scene
	if root == null:
		return null
	var enemies := root.get_node_or_null("Enemies")
	if enemies == null:
		return null
	var best: Node3D = null
	var best_dist: float = INF
	for child in enemies.get_children():
		if not (child is Node3D) or not is_instance_valid(child):
			continue
		var enemy := child as Node3D
		if enemy.has_method("is_targetable") and not enemy.is_targetable():
			continue
		# Side view: keep targets inside the X window. Top-down: the arena is
		# the XZ plane, so filter by Z (and a generous X) instead.
		var boss_like: bool = enemy.has_method("is_defeated") or enemy.has_method("hull_hp")
		var ep: Vector3 = enemy.global_position
		if boss_like:
			# Bosses can roam past the old side-view X window during surges.
			if absf(ep.x) > 70.0 or ep.z < -40.0:
				continue
		elif ep.x > 46.0 or ep.x < -42.0 or ep.z < -34.0 or ep.z > 26.0:
			continue
		var d: float = global_position.distance_squared_to(enemy.global_position)
		if d < best_dist:
			best_dist = d
			best = enemy
	return best


func _spawn_trail_puff() -> void:
	var parent := get_parent()
	if parent == null:
		return
	var puff := MeshInstance3D.new()
	var sphere := SphereMesh.new()
	sphere.radius = 0.14
	sphere.height = 0.28
	sphere.radial_segments = 6
	sphere.rings = 4
	puff.mesh = sphere
	var mat := _trail_mat.duplicate() as StandardMaterial3D
	puff.material_override = mat
	puff.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(puff)
	var dir := _velocity.normalized() if _velocity.length_squared() > 0.001 else Vector3.RIGHT
	puff.global_position = global_position - dir * 0.65

	var tw := puff.create_tween()
	tw.set_parallel(true)
	tw.tween_property(puff, "scale", Vector3.ONE * 2.4, 0.32).set_ease(Tween.EASE_OUT)
	tw.tween_property(mat, "albedo_color:a", 0.0, 0.32)
	tw.tween_property(mat, "emission_energy_multiplier", 0.0, 0.28)
	tw.chain().tween_callback(puff.queue_free)


func _on_area_entered(area: Area3D) -> void:
	if _detonated or not _ignited:
		return
	if area.has_method("take_damage"):
		_detonate()


func _on_body_entered(body: Node3D) -> void:
	if _detonated or not _ignited:
		return
	if body.name == "Player":
		return
	if body.has_method("take_damage"):
		_detonate()


func _detonate() -> void:
	if _detonated:
		return
	_detonated = true

	var root := get_tree().current_scene if get_tree().current_scene else get_parent()
	if root != null:
		ExplosionVFX.spawn_white(root, global_position, 1.55)
		# Destroy all nearby enemies within blast_radius
		var enemies := root.get_node_or_null("Enemies")
		if enemies != null:
			var targets := enemies.get_children()
			for child in targets:
				if not is_instance_valid(child) or not (child is Node3D):
					continue
				var enemy := child as Node3D
				if enemy.global_position.distance_to(global_position) <= blast_radius:
					if enemy.has_method("take_damage"):
						enemy.take_damage(999)
		# Also vaporize nearby enemy projectiles within blast_radius
		for child in root.get_children():
			if not is_instance_valid(child) or not (child is Area3D):
				continue
			if child.name.begins_with("EnemyBullet") or child.get_script() == preload("res://scripts/enemy_bullet.gd"):
				if (child as Node3D).global_position.distance_to(global_position) <= blast_radius:
					child.queue_free()

	Sfx.play_explosion(self, true)
	queue_free()
