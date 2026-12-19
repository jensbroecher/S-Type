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
@export var follow_z: float = 0.35
@export var max_offset_z: float = 4.5
## Top-down mode: when the target reports top_down, the camera swings up and
## over to look straight down the -Y axis within a couple of seconds.
@export var top_down: bool = false
@export var top_down_height: float = 38.0
@export var top_down_transition: float = 0.55
@export var smoothing: float = 3.2

var _target: Node3D
var _base_pos: Vector3 = Vector3.ZERO
var _offset_x: float = 0.0
var _offset_y: float = 0.0
var _offset_z: float = 0.0
var _td_blend: float = 0.0
var _side_pos: Vector3 = Vector3.ZERO
var _side_basis: Basis = Basis.IDENTITY


func _ready() -> void:
	_base_pos = position
	_side_pos = position
	_side_basis = global_transform.basis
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
	# Drift toward the player's depth lane so near/far parallax stays readable.
	var want_z: float = clampf(_target.global_position.z * follow_z, -max_offset_z, max_offset_z)

	var k: float = 1.0 - exp(-smoothing * delta)
	_offset_y = lerpf(_offset_y, want_y, k)
	_offset_x = lerpf(_offset_x, want_x, k)
	_offset_z = lerpf(_offset_z, want_z, k)

	# Side-view pose: keep the authored look direction, only the position drifts.
	var side_want_pos: Vector3 = _base_pos + Vector3(_offset_x, _offset_y, _offset_z)

	# Top-down pose: overhead at `top_down_height`, following gently in X/Z,
	# looking straight down with -Z as up-screen.
	var td_want_pos := Vector3(
		clampf(target_x * 0.25, -6.0, 6.0),
		top_down_height,
		clampf(_target.global_position.z * 0.30, -5.0, 5.0)
	)
	var td_basis := Basis(Vector3(1, 0, 0), Vector3(0, 0, -1), Vector3(0, 1, 0))

	var want_blend: float = 1.0 if top_down else 0.0
	var was_blending: bool = _td_blend > 0.001 and _td_blend < 0.999
	_td_blend = move_toward(_td_blend, want_blend, top_down_transition * delta)

	if _td_blend <= 0.001:
		_side_pos = side_want_pos
		position = side_want_pos
		global_transform.basis = _side_basis
	elif _td_blend >= 0.999:
		position = td_want_pos
		global_transform.basis = td_basis
	else:
		if not was_blending:
			_side_pos = position
			_side_basis = global_transform.basis
		var eased: float = _td_blend * _td_blend * (3.0 - 2.0 * _td_blend)
		position = _side_pos.lerp(td_want_pos, eased)
		global_transform.basis = _side_basis.slerp(td_basis, eased).orthonormalized()
