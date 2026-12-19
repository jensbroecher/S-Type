extends Node3D

signal score_changed(new_score: int)

const BOSS_SCENE := preload("res://scenes/boss_dreadnought.tscn")

@export var enemy_scene: PackedScene = preload("res://scenes/enemy_basic.tscn")
@export var spawn_interval: float = 1.85
@export var max_active_enemies: int = 12
@export var boss_spawn_wave: int = 8
@export var escort_interval: float = 2.5
@export var escort_max_active: int = 3
@export var escort_min_player_distance: float = 4.5
@export var post_boss_lull: float = 4.5

@onready var enemies_root: Node3D = $Enemies
@onready var player_node: Node = get_node_or_null("Player")
@onready var title_menu: CanvasLayer = get_node_or_null("TitleMenu")

var score: int = 0
var _spawn_timer: float = 0.6
var _wave_index: int = 0
var _player_lost: bool = false
var _game_started: bool = false

var _boss: Node = null
var _boss_spawned: bool = false
var _boss_defeated: bool = false
var _escort_timer: float = 1.4
var _lull_timer: float = 0.0


func _ready() -> void:
	if player_node != null and player_node.has_signal("destroyed") and not player_node.destroyed.is_connected(_on_player_destroyed):
		player_node.destroyed.connect(_on_player_destroyed)

	# Hold the simulation until the title screen hands over control.
	_set_gameplay_active(false)
	if title_menu != null and title_menu.has_signal("game_started"):
		if not title_menu.game_started.is_connected(_on_game_started):
			title_menu.game_started.connect(_on_game_started)
	else:
		_begin_gameplay()


func _on_game_started() -> void:
	_begin_gameplay()


func _set_gameplay_active(active: bool) -> void:
	if enemies_root != null:
		enemies_root.process_mode = Node.PROCESS_MODE_INHERIT if active else Node.PROCESS_MODE_DISABLED
	if player_node != null and player_node.has_method("set_controls_enabled"):
		player_node.set_controls_enabled(active)


func _begin_gameplay() -> void:
	if _game_started:
		return
	_game_started = true
	_set_gameplay_active(true)


func _on_player_destroyed() -> void:
	_player_lost = true


func add_score(points: int) -> void:
	if points <= 0:
		return
	score += points
	score_changed.emit(score)


func _process(delta: float) -> void:
	if _player_lost or not _game_started:
		return

	if not _boss_spawned and _wave_index >= boss_spawn_wave:
		_spawn_boss()

	# Boss fight: normal waves hold while the dreadnought enters and hovers,
	# and small escorts sweep through the lower lane around it.
	if _boss != null and is_instance_valid(_boss) and not _boss.is_defeated():
		if _boss.is_entered():
			_escort_timer -= delta
			if _escort_timer <= 0.0:
				if _count_escorts() < escort_max_active:
					_spawn_escort()
				_escort_timer = maxf(1.4, escort_interval + randf_range(-0.45, 0.45))
		return

	if _boss_defeated and _lull_timer > 0.0:
		_lull_timer -= delta
		return

	_spawn_timer -= delta
	if _spawn_timer <= 0.0:
		if enemies_root.get_child_count() < max_active_enemies:
			_spawn_wave()
		_spawn_timer = maxf(0.85, spawn_interval + randf_range(-0.35, 0.35))


func _spawn_boss() -> void:
	_boss_spawned = true
	var boss := BOSS_SCENE.instantiate()
	boss.name = "BossDreadnought"
	enemies_root.add_child(boss)
	_boss = boss
	if boss.has_signal("defeated") and not boss.defeated.is_connected(_on_boss_defeated):
		boss.defeated.connect(_on_boss_defeated)
	_escort_timer = 1.4


func _on_boss_defeated() -> void:
	_boss_defeated = true
	_lull_timer = post_boss_lull


func _count_escorts() -> int:
	var count := 0
	for child in enemies_root.get_children():
		if child.has_meta("boss_escort") and not child.is_queued_for_deletion():
			count += 1
	return count


func _spawn_escort() -> void:
	if _boss == null or not is_instance_valid(_boss) or not _boss.has_method("get_escort_spawn_position"):
		return
	# Never drop an escort straight onto the player: pick another lane point,
	# or skip this beat if the player is covering every option.
	var pos: Vector3 = _boss.get_escort_spawn_position()
	for attempt in range(6):
		if not _escort_position_too_close(pos):
			break
		pos = _boss.get_escort_spawn_position()
	if _escort_position_too_close(pos):
		return
	var hp: int = 1 if randf() < 0.6 else 2
	var spd: float = randf_range(9.5, 12.0)
	# Straight flight keeps the escorts in the lane below the hull.
	var enemy := _spawn_one(pos, spd, 0, 0.0, hp)
	if enemy != null:
		enemy.set_meta("boss_escort", true)


func _escort_position_too_close(pos: Vector3) -> bool:
	if player_node == null or not is_instance_valid(player_node):
		return false
	if not (player_node is Node3D):
		return false
	var to_spawn: Vector3 = (player_node as Node3D).global_position - pos
	to_spawn.z = 0.0
	return to_spawn.length() < escort_min_player_distance


## Returns (spawn_x, y_center, y_half_extent) for the current camera view.
func _get_spawn_bounds() -> Vector3:
	var cam := get_viewport().get_camera_3d()
	if cam == null:
		return Vector3(40.0, 0.0, 15.0)
	var vp: Vector2 = get_viewport().get_visible_rect().size
	if cam.projection == Camera3D.PROJECTION_ORTHOGONAL:
		var half_h: float = cam.size * 0.5
		return Vector3(half_h * vp.x / maxf(vp.y, 1.0) + 6.0, cam.global_position.y, half_h - 3.5)
	# Unproject the viewport corners onto the gameplay plane at Z = 0.
	var min_y: float = 100000.0
	var max_y: float = -100000.0
	var max_x: float = 1.0
	var corners: Array[Vector2] = [
		Vector2(0.0, 0.0), Vector2(vp.x, 0.0),
		Vector2(0.0, vp.y), Vector2(vp.x, vp.y),
	]
	for c in corners:
		var origin: Vector3 = cam.project_ray_origin(c)
		var dir: Vector3 = cam.project_ray_normal(c)
		if absf(dir.z) < 0.0001:
			continue
		var hit: Vector3 = origin + dir * (-origin.z / dir.z)
		min_y = minf(min_y, hit.y)
		max_y = maxf(max_y, hit.y)
		max_x = maxf(max_x, absf(hit.x))
	var y_center: float = (min_y + max_y) * 0.5
	var y_half: float = maxf((max_y - min_y) * 0.5 - 3.5, 4.0)
	return Vector3(max_x + 7.0, y_center, y_half)


func _spawn_wave() -> void:
	_wave_index += 1
	var bounds := _get_spawn_bounds()
	var spawn_x: float = bounds.x
	var y_center: float = bounds.y
	var max_y: float = bounds.z

	var pattern_roll: int = _wave_index % 3
	match pattern_roll:
		0:
			# 3-ship diagonal formation sweeping in from the right
			var base_y: float = randf_range(-max_y * 0.55, max_y * 0.55)
			var dir_y: float = -1.0 if base_y > 0.0 else 1.0
			for i in range(3):
				_spawn_one(
					Vector3(spawn_x + float(i) * 5.2, y_center + clampf(base_y + float(i) * 2.8 * dir_y, -max_y, max_y), 0.0),
					12.5,
					0, # STRAIGHT
					0.0,
					1
				)
		1:
			# Pair of sine-wave raiders
			var base_y: float = randf_range(-max_y * 0.5, max_y * 0.5)
			for i in range(2):
				_spawn_one(
					Vector3(spawn_x + float(i) * 6.0, y_center + base_y, 0.0),
					10.5,
					1, # SINE_WAVE
					randf_range(3.0, 5.2),
					2
				)
		_:
			# Fast swooping interceptor
			var base_y: float = randf_range(-max_y * 0.45, max_y * 0.45)
			_spawn_one(
				Vector3(spawn_x, y_center + base_y, 0.0),
				14.0,
				2, # SWOOP
				randf_range(4.0, 6.2),
				2
			)


func _spawn_one(pos: Vector3, spd: float, pattern: int, amp: float, hp: int) -> Node3D:
	var enemy := enemy_scene.instantiate()
	enemy.speed = spd
	enemy.flight_pattern = pattern
	enemy.wave_amplitude = amp
	enemy.health = hp
	enemy.score_value = 100 * hp
	# Position before entering the tree so the enemy's _ready() captures the
	# spawn height as its wave baseline.
	enemy.position = pos
	enemies_root.add_child(enemy)
	return enemy as Node3D
