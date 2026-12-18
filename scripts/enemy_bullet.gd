extends Area3D

@export var speed: float = 24.0
@export var damage: int = 1

var direction: Vector3 = Vector3.LEFT


func _ready() -> void:
	body_entered.connect(_on_body_entered)
	# Orient the bolt along its travel direction on the XY gameplay plane.
	# The laser shader's bright head is on the +X (UV.x = 1) side.
	rotation.z = atan2(direction.y, direction.x)


func _physics_process(delta: float) -> void:
	global_position += direction * speed * delta
	if (
		global_position.x < -55.0
		or global_position.x > 65.0
		or absf(global_position.y) > 40.0
	):
		queue_free()


func _on_body_entered(body: Node3D) -> void:
	if body.name == "Player":
		if body.has_method("take_hit"):
			body.take_hit(damage)
		else:
			Sfx.play_hit(self)
		queue_free()
