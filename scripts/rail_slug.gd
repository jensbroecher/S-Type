class_name RailSlug
extends Area3D

## Fast hot railgun slug fired by the dreadnought's dorsal turrets.

@export var speed: float = 58.0
@export var damage: int = 1
@export var max_distance: float = 96.0

var direction: Vector3 = Vector3.LEFT
var _travelled: float = 0.0


func _ready() -> void:
	body_entered.connect(_on_body_entered)
	rotation.z = atan2(direction.y, direction.x)
	_build_visuals()


func _build_visuals() -> void:
	var shape := SphereShape3D.new()
	shape.radius = 0.45
	var col := CollisionShape3D.new()
	col.shape = shape
	add_child(col)

	var core_mat := StandardMaterial3D.new()
	core_mat.albedo_color = Color(1.0, 0.94, 0.80)
	core_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	core_mat.emission_enabled = true
	core_mat.emission = Color(1.0, 0.82, 0.50)
	core_mat.emission_energy_multiplier = 7.0

	var core := MeshInstance3D.new()
	core.name = "SlugCore"
	var core_mesh := BoxMesh.new()
	core_mesh.size = Vector3(4.0, 0.18, 0.18)
	core.mesh = core_mesh
	core.material_override = core_mat
	core.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(core)

	var glow_mat := StandardMaterial3D.new()
	glow_mat.albedo_color = Color(1.0, 0.52, 0.34, 0.55)
	glow_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	glow_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	glow_mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	glow_mat.emission_enabled = true
	glow_mat.emission = Color(1.0, 0.34, 0.58)
	glow_mat.emission_energy_multiplier = 3.2

	var glow := MeshInstance3D.new()
	glow.name = "SlugGlow"
	var glow_mesh := BoxMesh.new()
	glow_mesh.size = Vector3(5.4, 0.56, 0.56)
	glow.mesh = glow_mesh
	glow.material_override = glow_mat
	glow.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(glow)


func _physics_process(delta: float) -> void:
	var step := direction * speed * delta
	global_position += step
	_travelled += step.length()
	if (
		_travelled > max_distance
		or global_position.x < -62.0
		or global_position.x > 72.0
		or absf(global_position.y) > 46.0
	):
		queue_free()


func _on_body_entered(body: Node3D) -> void:
	if body.name == "Player":
		if body.has_method("take_hit"):
			body.take_hit(damage)
		queue_free()
