class_name BossShot
extends Area3D

## Round glowing projectile used by the top-down final boss. Supports
## acceleration, curving (turn rate around +Y) and a timed split into a
## ring of smaller shots, which the boss uses to build its bullet patterns.

const SHADER := preload("res://shaders/orb_bullet.gdshader")

static var _shared_mat: ShaderMaterial
static var _shared_mesh: QuadMesh

var direction: Vector3 = Vector3.LEFT
var speed: float = 14.0
var accel: float = 0.0
var min_speed: float = 2.0
var max_speed: float = 34.0
var turn_rate: float = 0.0
var radius: float = 0.55
var color: Color = Color(1.0, 0.22, 0.62)
var life: float = 10.0
## Split into `split_count` shots after `split_time` seconds (< 0 = never).
var split_time: float = -1.0
var split_count: int = 0
var split_speed: float = 9.0
var split_color: Color = Color(0.55, 0.85, 1.0)

var _t: float = 0.0
var _vis: MeshInstance3D


static func spawn(parent: Node, pos: Vector3, dir: Vector3, spd: float, col: Color, rad: float = 0.55) -> BossShot:
	var s := BossShot.new()
	s.direction = Vector3(dir.x, 0.0, dir.z).normalized()
	s.speed = spd
	s.color = col
	s.radius = rad
	parent.add_child(s)
	s.global_position = Vector3(pos.x, 0.0, pos.z)
	return s


func _ready() -> void:
	add_to_group("boss_shot")
	if _shared_mat == null:
		_shared_mat = ShaderMaterial.new()
		_shared_mat.shader = SHADER
		_shared_mesh = QuadMesh.new()
		_shared_mesh.size = Vector2(1.0, 1.0)
	var shape := SphereShape3D.new()
	shape.radius = radius * 0.72
	var col := CollisionShape3D.new()
	col.shape = shape
	add_child(col)
	_vis = MeshInstance3D.new()
	_vis.mesh = _shared_mesh
	_vis.material_override = _shared_mat
	_vis.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_vis.scale = Vector3.ONE * radius * 2.9
	_vis.set_instance_shader_parameter("glow_color", Vector3(color.r, color.g, color.b))
	add_child(_vis)
	body_entered.connect(_on_body_entered)


func _physics_process(delta: float) -> void:
	_t += delta
	if turn_rate != 0.0:
		direction = direction.rotated(Vector3.UP, turn_rate * delta)
	speed = clampf(speed + accel * delta, min_speed, max_speed)
	global_position += direction * speed * delta
	if split_time > 0.0:
		# Pulse faster as the split approaches (readable warning).
		var k: float = clampf(_t / split_time, 0.0, 1.0)
		var pulse: float = 1.0 + 0.18 * sin(_t * lerpf(8.0, 30.0, k))
		_vis.scale = Vector3.ONE * radius * 2.9 * pulse
		if _t >= split_time:
			_split()
			return
	var p := global_position
	if _t > life or p.x < -62.0 or p.x > 72.0 or p.z < -52.0 or p.z > 40.0:
		queue_free()


func _split() -> void:
	var parent := get_parent()
	if parent != null:
		var offset: float = randf() * TAU
		for i in range(split_count):
			var a: float = offset + TAU * float(i) / float(split_count)
			var d := Vector3(cos(a), 0.0, sin(a))
			BossShot.spawn(parent, global_position, d, split_speed, split_color, 0.42)
		ExplosionVFX.spawn(parent, global_position, 0.45)
	queue_free()


func _on_body_entered(body: Node3D) -> void:
	if body.name == "Player" and body.has_method("take_hit"):
		body.take_hit(1)
		queue_free()
