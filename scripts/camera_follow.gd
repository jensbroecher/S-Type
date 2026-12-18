extends Camera3D

## Smoothly tracks the player's ship so the camera rises and dips with it.
## Because the megacity is real 3D geometry at many depths, moving the camera
## automatically shifts every background layer in perspective at its own rate.

@export var target_path: NodePath = NodePath("../Player")
@export var follow_y: float = 0.32
@export var velocity_lookahead: float = 0.045
@export var max_offset_y: float = 5.5
@export var follow_x: float = 0.04
@export var max_offset_x: float = 1.4
@export var smoothing: float = 3.2

var _target: Node3D
var _base_pos: Vector3 = Vector3.ZERO
var _offset_x: float = 0.0
var _offset_y: float = 0.0


func _ready() -> void:
	_base_pos = position
	_target = get_node_or_null(target_path) as Node3D


func _process(delta: float) -> void:
	if _target == null or not is_instance_valid(_target):
		_target = get_node_or_null(target_path) as Node3D
		if _target == null:
			return

	var target_y: float = _target.global_position.y
	var target_x: float = _target.global_position.x
	var vy: float = 0.0
	if _target is CharacterBody3D:
		vy = (_target as CharacterBody3D).velocity.y

	var want_y: float = clampf(target_y * follow_y + vy * velocity_lookahead, -max_offset_y, max_offset_y)
	var want_x: float = clampf(target_x * follow_x, -max_offset_x, max_offset_x)

	var k: float = 1.0 - exp(-smoothing * delta)
	_offset_y = lerpf(_offset_y, want_y, k)
	_offset_x = lerpf(_offset_x, want_x, k)

	# Keep the authored look direction; only the position drifts with the ship.
	position = _base_pos + Vector3(_offset_x, _offset_y, 0.0)
