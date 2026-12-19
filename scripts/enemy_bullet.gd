extends Area3D

@export var speed: float = 24.0
@export var damage: int = 1

var direction: Vector3 = Vector3.LEFT


func _ready() -> void:
	body_entered.connect(_on_body_entered)
	# Orient the bolt along its full 3D travel direction (the laser head is +X).
	if direction.length_squared() > 0.001:
		var fwd := direction.normalized()
		var up_hint := Vector3.UP
		if absf(fwd.dot(up_hint)) > 0.99:
			up_hint = Vector3.RIGHT
		var y_axis := (up_hint - fwd * up_hint.dot(fwd)).normalized()
		var z_axis := fwd.cross(y_axis).normalized()
		global_transform.basis = Basis(fwd, y_axis, z_axis)


func _physics_process(delta: float) -> void:
	global_position += direction * speed * delta
	if (
		global_position.x < -55.0
		or global_position.x > 65.0
		or absf(global_position.y) > 40.0
		or global_position.z < -45.0
		or global_position.z > 38.0
	):
		queue_free()


func _on_body_entered(body: Node3D) -> void:
	if body.name == "Player":
		if body.has_method("take_hit"):
			body.take_hit(damage)
		else:
			Sfx.play_hit(self)
		queue_free()
