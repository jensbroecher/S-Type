extends Area3D

@export var speed: float = 52.0
@export var damage: int = 1
@export var piercing: bool = false
## Travel direction (default: side-view +X). Top-down bolts set this to -Z.
var direction: Vector3 = Vector3.RIGHT

var _max_x: float = 70.0
var _pulse: float = 0.0
var _hit_ids: Dictionary = {}


func _ready() -> void:
	area_entered.connect(_on_area_entered)
	body_entered.connect(_on_body_entered)
	_max_x = _compute_max_x()


func _compute_max_x() -> float:
	# Find where the right edge of the view intersects the gameplay plane (Z = 0),
	# so bolts live until they actually leave the screen for any camera projection.
	var cam := get_viewport().get_camera_3d()
	if cam == null:
		return 70.0
	var vp: Vector2 = get_viewport().get_visible_rect().size
	if cam.projection == Camera3D.PROJECTION_ORTHOGONAL:
		var half_w: float = cam.size * 0.5 * vp.x / maxf(vp.y, 1.0)
		return cam.global_position.x + half_w + 10.0
	var c := Vector2(vp.x, vp.y * 0.5)
	var origin: Vector3 = cam.project_ray_origin(c)
	var dir: Vector3 = cam.project_ray_normal(c)
	if absf(dir.z) > 0.0001:
		var hit: Vector3 = origin + dir * (-origin.z / dir.z)
		return hit.x + 12.0
	return 70.0


func _physics_process(delta: float) -> void:
	global_position += direction.normalized() * speed * delta
	_pulse += delta

	var halo := get_node_or_null("Halo") as Node3D
	if halo:
		# Gentle wobble/scale pulse on the charged orb halo.
		var s: float = 1.0 + 0.06 * sin(_pulse * 26.0)
		halo.scale = Vector3(s, s, 1.0)
		halo.rotation.z += delta * 1.6

	if direction.z < -0.5:
		# Top-down bolt: despawn once well past the far depth edge.
		if global_position.z < -34.0 or absf(global_position.x) > 80.0:
			queue_free()
	elif global_position.x > _max_x:
		queue_free()


func _apply_hit(target: Node) -> void:
	if not target.has_method("take_damage"):
		return
	var id := target.get_instance_id()
	if _hit_ids.has(id):
		return
	_hit_ids[id] = true
	target.take_damage(damage)
	if not piercing:
		queue_free()


func _on_body_entered(body: Node3D) -> void:
	_apply_hit(body)


func _on_area_entered(area: Area3D) -> void:
	_apply_hit(area)
