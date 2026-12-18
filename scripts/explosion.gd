class_name ExplosionVFX
extends Node3D

## Layered particle explosion:
##   1. white-hot core flash billboards (procedural shader)
##   2. expanding turbulent fireball billboards
##   3. expanding shockwave ring
##   4. additive fireball puff particles + velocity-aligned ember streaks
##   5. slow dark smoke / vapour puffs with lit volume
##   6. a warm flash light that lights the nearby hull and city for a beat

const FIREBALL_SHADER := preload("res://shaders/fx_fireball.gdshader")
const RING_SHADER := preload("res://shaders/fx_ring.gdshader")
const GLOW_SHADER := preload("res://shaders/fx_glow.gdshader")
const SMOKE_SHADER := preload("res://shaders/fx_smoke.gdshader")
const SPARK_SHADER := preload("res://shaders/fx_spark.gdshader")

const DURATION := 1.75

var _age: float = 0.0
var _scale_mult: float = 1.0
var _white_mode: bool = false

var _fireballs: Array[Dictionary] = []
var _rings: Array[Dictionary] = []
var _flash_light: OmniLight3D
var _flash_energy: float = 15.0
var _flash_duration: float = 0.34
var _flash_color_hot: Color = Color(1.0, 0.90, 0.68)
var _flash_color_cool: Color = Color(1.0, 0.42, 0.14)


static func spawn(parent: Node, world_pos: Vector3, scale_mult: float = 1.0) -> ExplosionVFX:
	var fx := ExplosionVFX.new()
	fx._scale_mult = scale_mult
	parent.add_child(fx)
	fx.global_position = world_pos
	return fx


static func spawn_white(parent: Node, world_pos: Vector3, scale_mult: float = 1.5) -> ExplosionVFX:
	var fx := ExplosionVFX.new()
	fx._scale_mult = scale_mult
	fx._white_mode = true
	fx._flash_energy = 26.0
	fx._flash_duration = 0.45
	fx._flash_color_hot = Color(1.0, 1.0, 1.0)
	fx._flash_color_cool = Color(0.82, 0.90, 1.0)
	parent.add_child(fx)
	fx.global_position = world_pos
	return fx


func _ready() -> void:
	scale = Vector3.ONE * _scale_mult
	_build_core()
	_build_ring()
	_build_fire_puffs()
	_build_sparks()
	_build_smoke()
	_build_flash_light()


# ---------------------------------------------------------------------------
# Shader-driven billboards
# ---------------------------------------------------------------------------

func _build_core() -> void:
	# Main outer fireball.
	_add_fireball(8.2, 0.54, 0.0, 2.5, 0.0)
	# Second, smaller hotter billboard on a different seed/rotation so the ball
	# never reads as a symmetric sphere.
	_add_fireball(5.2, 0.30, 0.02, 3.2, randf() * 360.0, true)


func _add_fireball(size: float, life: float, delay: float, intensity: float, roll_deg: float, hot_flash: bool = false) -> void:
	var mat := ShaderMaterial.new()
	mat.shader = FIREBALL_SHADER
	mat.set_shader_parameter("seed", randf() * 20.0)
	mat.set_shader_parameter("intensity", intensity)
	if _white_mode:
		mat.set_shader_parameter("core_color", Color(1.0, 1.0, 1.0))
		mat.set_shader_parameter("mid_color", Color(0.95, 0.98, 1.0))
		mat.set_shader_parameter("edge_color", Color(0.76, 0.86, 1.0))
		mat.set_shader_parameter("intensity", intensity * 1.35)
	elif hot_flash:
		mat.set_shader_parameter("core_color", Color(1.0, 0.98, 0.92))
		mat.set_shader_parameter("mid_color", Color(1.0, 0.80, 0.48))
		mat.set_shader_parameter("edge_color", Color(1.0, 0.42, 0.14))
	mat.render_priority = 3

	var quad := QuadMesh.new()
	quad.size = Vector2(size, size)
	var inst := MeshInstance3D.new()
	inst.name = "FireballCore"
	inst.mesh = quad
	inst.material_override = mat
	inst.rotation_degrees.z = roll_deg
	inst.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	inst.visible = false
	add_child(inst)
	_fireballs.append({"node": inst, "mat": mat, "life": life, "delay": delay})


func _build_ring() -> void:
	# A single thin, fast-fading shockwave ring.
	_add_ring(14.5, 0.40, 0.0, 1.25, randf_range(-14.0, 14.0))


func _add_ring(size: float, life: float, delay: float, intensity: float, roll_deg: float) -> void:
	var mat := ShaderMaterial.new()
	mat.shader = RING_SHADER
	mat.set_shader_parameter("seed", randf() * 30.0)
	if _white_mode:
		mat.set_shader_parameter("ring_color", Color(0.92, 0.96, 1.0))
		mat.set_shader_parameter("hot_color", Color(1.0, 1.0, 1.0))
		mat.set_shader_parameter("intensity", intensity * 2.1)
	else:
		mat.set_shader_parameter("intensity", intensity)
	mat.render_priority = 2

	var quad := QuadMesh.new()
	quad.size = Vector2(size, size)
	var inst := MeshInstance3D.new()
	inst.name = "Shockwave"
	inst.mesh = quad
	inst.material_override = mat
	inst.rotation_degrees.z = roll_deg
	inst.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	inst.visible = false
	add_child(inst)
	_rings.append({"node": inst, "mat": mat, "life": life, "delay": delay})


# ---------------------------------------------------------------------------
# Particle layers
# ---------------------------------------------------------------------------

func _particle_material(
	amount: int, lifetime: float, explosiveness: float, randomness: float,
	emission_radius: float, vel_min: float, vel_max: float,
	gravity: Vector3, damping_min: float, damping_max: float,
	scale_min: float, scale_max: float, scale_points: Array,
	ramp_offsets: Array, ramp_colors: Array,
	angle_max: float = 360.0, angular_vel: float = 0.0, align_y: bool = false
) -> ParticleProcessMaterial:
	var pm := ParticleProcessMaterial.new()
	pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_SPHERE
	pm.emission_sphere_radius = emission_radius
	pm.direction = Vector3(0.0, 1.0, 0.0)
	pm.spread = 180.0
	pm.initial_velocity_min = vel_min
	pm.initial_velocity_max = vel_max
	pm.gravity = gravity
	pm.damping_min = damping_min
	pm.damping_max = damping_max
	pm.scale_min = scale_min
	pm.scale_max = scale_max
	pm.scale_curve = _curve_tex(scale_points)
	pm.color_ramp = _gradient_tex(ramp_offsets, ramp_colors)
	pm.angle_min = 0.0
	pm.angle_max = angle_max
	pm.angular_velocity_min = -angular_vel
	pm.angular_velocity_max = angular_vel
	pm.particle_flag_align_y = align_y
	return pm


func _make_particles(p_name: String, amount: int, lifetime: float, explosiveness: float, randomness: float, pm: ParticleProcessMaterial, mesh: Mesh) -> GPUParticles3D:
	var p := GPUParticles3D.new()
	p.name = p_name
	p.amount = amount
	p.lifetime = lifetime
	p.one_shot = true
	p.explosiveness = explosiveness
	p.randomness = randomness
	p.local_coords = true
	p.fixed_fps = 30
	p.visibility_aabb = AABB(Vector3(-18.0, -18.0, -10.0), Vector3(36.0, 36.0, 20.0))
	p.process_material = pm
	p.draw_pass_1 = mesh
	p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(p)
	p.emitting = true
	return p


func _build_fire_puffs() -> void:
	# Rolling additive fireball lobes that expand, drift up and cool to embers.
	var pm := _particle_material(
		18, 0.78, 0.94, 0.42,
		0.45, 1.8, 8.2,
		Vector3(0.0, 3.2, 0.0), 5.5, 10.0,
		0.85, 2.05,
		[Vector2(0.0, 0.35), Vector2(0.32, 1.0), Vector2(1.0, 0.55)],
		[0.0, 0.16, 0.42, 0.72, 1.0],
		[
			Color(1.0, 1.0, 1.0, 1.0),
			Color(0.96, 0.98, 1.0, 1.0),
			Color(0.84, 0.92, 1.0, 0.85),
			Color(0.62, 0.74, 0.92, 0.36),
			Color(0.42, 0.52, 0.72, 0.0),
		] if _white_mode else [
			Color(1.0, 0.97, 0.86, 1.0),
			Color(1.0, 0.82, 0.42, 1.0),
			Color(1.0, 0.48, 0.14, 0.88),
			Color(0.66, 0.15, 0.05, 0.38),
			Color(0.22, 0.04, 0.02, 0.0),
		],
		360.0, 85.0
	)
	var mat := ShaderMaterial.new()
	mat.shader = GLOW_SHADER
	mat.set_shader_parameter("intensity", 2.15)
	mat.set_shader_parameter("softness", 3.4)
	mat.set_shader_parameter("noise_amount", 0.72)
	mat.render_priority = 4

	var quad := QuadMesh.new()
	quad.size = Vector2(1.0, 1.0)
	quad.material = mat
	_make_particles("FirePuffs", 18, 0.78, 0.94, 0.42, pm, quad)


func _build_sparks() -> void:
	# Fast ember streaks that arc out under gravity.
	var pm := _particle_material(
		46, 0.95, 0.96, 0.62,
		0.28, 9.0, 27.0,
		Vector3(0.0, -21.0, 0.0), 2.2, 5.0,
		0.75, 1.55,
		[Vector2(0.0, 1.0), Vector2(0.55, 0.78), Vector2(1.0, 0.12)],
		[0.0, 0.18, 0.48, 0.78, 1.0],
		[
			Color(1.0, 1.0, 1.0, 1.0),
			Color(0.94, 0.97, 1.0, 1.0),
			Color(0.80, 0.90, 1.0, 0.90),
			Color(0.55, 0.68, 0.88, 0.45),
			Color(0.35, 0.45, 0.65, 0.0),
		] if _white_mode else [
			Color(1.0, 0.98, 0.88, 1.0),
			Color(1.0, 0.84, 0.42, 1.0),
			Color(1.0, 0.46, 0.14, 0.92),
			Color(0.62, 0.13, 0.05, 0.48),
			Color(0.22, 0.03, 0.02, 0.0),
		],
		0.0, 0.0, true
	)
	var mat := ShaderMaterial.new()
	mat.shader = SPARK_SHADER
	mat.set_shader_parameter("intensity", 2.8)
	mat.render_priority = 5

	var quad := QuadMesh.new()
	quad.size = Vector2(0.16, 1.15)
	quad.material = mat
	_make_particles("EmberSparks", 46, 0.95, 0.96, 0.62, pm, quad)


func _build_smoke() -> void:
	# Dark, slowly rising vapour puffs with warm lit undersides that cool as they
	# drift; they hide the hard centre of the fireball and leave lingering haze.
	var pm := _particle_material(
		11, 1.6, 0.88, 0.5,
		0.55, 1.1, 4.8,
		Vector3(0.0, 2.4, 0.0), 1.8, 3.2,
		1.15, 2.25,
		[Vector2(0.0, 0.32), Vector2(0.30, 0.82), Vector2(1.0, 1.38)],
		[0.0, 0.10, 0.38, 0.72, 1.0],
		[
			Color(0.92, 0.95, 1.0, 0.82),
			Color(0.75, 0.80, 0.88, 0.68),
			Color(0.52, 0.58, 0.68, 0.48),
			Color(0.34, 0.38, 0.48, 0.24),
			Color(0.22, 0.25, 0.34, 0.0),
		] if _white_mode else [
			Color(0.74, 0.44, 0.26, 0.90),
			Color(0.36, 0.27, 0.28, 0.82),
			Color(0.20, 0.19, 0.28, 0.66),
			Color(0.13, 0.13, 0.21, 0.36),
			Color(0.09, 0.09, 0.16, 0.0),
		],
		360.0, 38.0
	)
	var mat := ShaderMaterial.new()
	mat.shader = SMOKE_SHADER
	mat.set_shader_parameter("density", 1.0)
	mat.render_priority = 1

	var quad := QuadMesh.new()
	quad.size = Vector2(1.0, 1.0)
	quad.material = mat
	_make_particles("SmokePuffs", 11, 1.6, 0.88, 0.5, pm, quad)


func _build_flash_light() -> void:
	_flash_light = OmniLight3D.new()
	_flash_light.name = "ExplosionFlash"
	_flash_light.light_color = _flash_color_hot
	_flash_light.light_energy = _flash_energy
	_flash_light.omni_range = 26.0
	_flash_light.omni_attenuation = 1.5
	_flash_light.shadow_enabled = false
	_flash_light.position = Vector3(0.0, 0.0, 2.0)
	add_child(_flash_light)


func _curve_tex(points: Array) -> CurveTexture:
	var curve := Curve.new()
	for pt in points:
		curve.add_point(pt)
	var tex := CurveTexture.new()
	tex.curve = curve
	return tex


func _gradient_tex(offsets: Array, colors: Array) -> GradientTexture1D:
	var grad := Gradient.new()
	grad.offsets = PackedFloat32Array(offsets)
	grad.colors = PackedColorArray(colors)
	var tex := GradientTexture1D.new()
	tex.gradient = grad
	tex.width = 128
	return tex


# ---------------------------------------------------------------------------
# Animation
# ---------------------------------------------------------------------------

func _process(delta: float) -> void:
	_age += delta

	for fb in _fireballs:
		var node: MeshInstance3D = fb["node"]
		var mat: ShaderMaterial = fb["mat"]
		var life: float = fb["life"]
		var delay: float = fb["delay"]
		var p: float = clampf((_age - delay) / life, 0.0, 1.0)
		var active: bool = _age >= delay and p < 1.0
		node.visible = active
		if active:
			mat.set_shader_parameter("progress", p)

	for rg in _rings:
		var node: MeshInstance3D = rg["node"]
		var mat: ShaderMaterial = rg["mat"]
		var life: float = rg["life"]
		var delay: float = rg["delay"]
		var p: float = clampf((_age - delay) / life, 0.0, 1.0)
		var active: bool = _age >= delay and p < 1.0
		node.visible = active
		if active:
			mat.set_shader_parameter("progress", p)

	if is_instance_valid(_flash_light):
		var fu: float = clampf(_age / _flash_duration, 0.0, 1.0)
		if fu >= 1.0:
			_flash_light.light_energy = 0.0
			_flash_light.visible = false
		else:
			var e: float = pow(1.0 - fu, 2.2)
			_flash_light.light_energy = _flash_energy * e
			_flash_light.light_color = _flash_color_hot.lerp(_flash_color_cool, fu)

	if _age >= DURATION:
		queue_free()
