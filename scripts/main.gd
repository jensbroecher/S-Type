extends Node3D

signal score_changed(new_score: int)
## Fired when the game switches into its top-down second phase.
signal phase_changed(phase: int)
## Fired once the final boss is defeated (stage clear).
signal stage_cleared

const BOSS_SCENE := preload("res://scenes/boss_dreadnought.tscn")
const FinalBossScript := preload("res://scripts/final_boss.gd")
const HunterScript := preload("res://scripts/hunter.gd")
const DebugMenuScript := preload("res://scripts/debug_menu.gd")
const OverlayScript := preload("res://scripts/cinematic_overlay.gd")
const EnemyBulletScript := preload("res://scripts/enemy_bullet.gd")

enum Intro { NONE, DREADNOUGHT, SERAPHIM }

@export var enemy_scene: PackedScene = preload("res://scenes/enemy_basic.tscn")
@export var spawn_interval: float = 1.85
@export var max_active_enemies: int = 12
@export var boss_spawn_wave: int = 8
@export var escort_interval: float = 2.5
@export var escort_max_active: int = 3
@export var escort_min_player_distance: float = 4.5
@export var post_boss_lull: float = 4.5
## Phase 2 (top-down): hunters patrol for this many seconds before the
## final boss arrives; the camera/terrain crossfade runs over this window.
@export var top_down_lull: float = 7.0
@export var transition_duration: float = 3.2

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

## Phase 2 state: 0 = side view, 1 = transitioning, 2 = top-down.
var _phase: int = 0
var _transition_timer: float = 0.0
var _phase2_timer: float = 0.0
var _hunter_timer: float = 2.2
var _final_spawned: bool = false
var _final_defeated: bool = false

@onready var _camera: Node3D = get_node_or_null("Camera3D") as Node3D
@onready var _terrain: Node3D = get_node_or_null("TopDownTerrain") as Node3D
@onready var _city: Node3D = get_node_or_null("CloudScenery") as Node3D
@onready var _hud: CanvasLayer = get_node_or_null("HUD") as CanvasLayer

## Boss intro cinematic state.
var _overlay: CanvasLayer = null
var _intro: int = Intro.NONE
var _intro_t: float = 0.0
var _intro_shot: int = -1
var _intro_released: bool = false
var _intro_titled: bool = false


func _ready() -> void:
	# Debug overlay (F9): created at runtime so it works from the title too.
	var debug_menu = DebugMenuScript.new()
	debug_menu.name = "DebugMenu"
	add_child(debug_menu)
	_overlay = OverlayScript.new()
	_overlay.name = "CinematicOverlay"
	add_child(_overlay)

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
	if _intro != Intro.NONE:
		_update_intro(delta)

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
		_update_transition(delta)
		return

	if _phase >= 1:
		_update_top_down(delta)
		return

	_spawn_timer -= delta
	if _spawn_timer <= 0.0:
		if enemies_root.get_child_count() < max_active_enemies:
			_spawn_wave()
		_spawn_timer = maxf(0.85, spawn_interval + randf_range(-0.35, 0.35))


## Crossfade the side-view city out and the top-down terrain in while the
## camera swings overhead. Gameplay state (player top_down, hunters) flips
## at the midpoint so the player never fights blind mid-tilt.
func _update_transition(delta: float) -> void:
	if _phase != 1:
		return
	var t: float = clampf(1.0 - _transition_timer / maxf(transition_duration, 0.1), 0.0, 1.0)
	_transition_timer -= delta
	if _terrain != null:
		_terrain.set("fade", t)
	if _city != null:
		_city.visible = t < 0.85
	if t >= 0.5 and not bool(player_node.get("top_down")):
		if _camera != null:
			_camera.set("top_down", true)
		if player_node != null:
			player_node.set("top_down", true)
			(player_node as Node3D).global_position.z = 0.0
		phase_changed.emit(2)
	if _transition_timer <= 0.0:
		_phase = 2
		if _terrain != null:
			_terrain.set("fade", 1.0)
		if _city != null:
			_city.visible = false


## Phase 2 loop: hunter patrols, then the final boss arrives.
func _update_top_down(delta: float) -> void:
	_update_transition(delta)
	if _final_defeated:
		return
	_phase2_timer -= delta
	if not _final_spawned and _phase2_timer <= 0.0:
		_spawn_final_boss()
		return
	if _phase >= 2 and not _final_spawned:
		_hunter_timer -= delta
		if _hunter_timer <= 0.0:
			if _count_hunters() < 3:
				_spawn_hunter()
			_hunter_timer = randf_range(2.6, 4.2)


func _count_hunters() -> int:
	var n: int = 0
	for child in enemies_root.get_children():
		if child.has_meta("hunter") and not child.is_queued_for_deletion():
			n += 1
	return n


func _spawn_hunter() -> void:
	var hunter = HunterScript.new()
	hunter.name = "Hunter"
	enemies_root.add_child(hunter)
	# Spawn just off the right edge so it glides into the arena as it wakes.
	hunter.global_position = Vector3(HunterScript.SPAWN_X, 0.0, randf_range(-14.0, 14.0))
	hunter.set_meta("hunter", true)


func _spawn_final_boss() -> void:
	_final_spawned = true
	var fb = FinalBossScript.new()
	fb.name = "FinalBoss"
	enemies_root.add_child(fb)
	fb.global_position = Vector3(FinalBossScript.SPAWN_X, 0.0, 0.0)
	if fb.has_signal("defeated") and not fb.defeated.is_connected(_on_final_boss_defeated):
		fb.defeated.connect(_on_final_boss_defeated)
	_boss = fb
	_start_intro(Intro.SERAPHIM)


func _on_final_boss_defeated() -> void:
	if _final_defeated:
		return
	_final_defeated = true
	stage_cleared.emit()


func _spawn_boss() -> void:
	_boss_spawned = true
	var boss := BOSS_SCENE.instantiate()
	boss.name = "BossDreadnought"
	boss.set("cinematic_intro", true)
	boss.set("flyover_duration", 3.4)
	boss.set("enter_duration", 3.6)
	enemies_root.add_child(boss)
	_boss = boss
	_start_intro(Intro.DREADNOUGHT)
	if boss.has_signal("defeated") and not boss.defeated.is_connected(_on_boss_defeated):
		boss.defeated.connect(_on_boss_defeated)
	_escort_timer = 1.4


func _on_boss_defeated() -> void:
	_boss_defeated = true
	_lull_timer = post_boss_lull
	# The dreadnought is breaking up; once the lull runs out the stage flips
	# to its top-down second half (handled in _process).
	if _phase == 0:
		_phase = 1
		_transition_timer = transition_duration
		_phase2_timer = top_down_lull
		_hunter_timer = 2.4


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
	# Depth lanes: waves favor the player's current plane but drift near/far so
	# flying in Z matters. Lanes stay within the player's ±10 flight band.
	var lane_z: float = randf_range(-5.5, 4.5)
	if randf() < 0.55 and player_node != null and is_instance_valid(player_node) and player_node is Node3D:
		lane_z = clampf((player_node as Node3D).global_position.z + randf_range(-2.5, 2.5), -6.0, 5.0)

	var pattern_roll: int = _wave_index % 3
	match pattern_roll:
		0:
			# 3-ship diagonal formation sweeping in from the right
			var base_y: float = randf_range(-max_y * 0.55, max_y * 0.55)
			var dir_y: float = -1.0 if base_y > 0.0 else 1.0
			for i in range(3):
				_spawn_one(
					Vector3(spawn_x + float(i) * 5.2, y_center + clampf(base_y + float(i) * 2.8 * dir_y, -max_y, max_y), lane_z + float(i) * 1.4),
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
					Vector3(spawn_x + float(i) * 6.0, y_center + base_y, lane_z),
					10.5,
					1, # SINE_WAVE
					randf_range(3.0, 5.2),
					2
				)
		_:
			# Fast swooping interceptor
			var base_y: float = randf_range(-max_y * 0.45, max_y * 0.45)
			_spawn_one(
				Vector3(spawn_x, y_center + base_y, lane_z),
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


# ---------------------------------------------------------------------------
# Debug jumps (driven by debug_menu.gd, F9)
# ---------------------------------------------------------------------------

## Make sure gameplay is running (dismiss the title screen if needed).
func _debug_ensure_started() -> void:
	if title_menu != null and title_menu.has_method("is_showing_title") and bool(title_menu.call("is_showing_title")):
		if title_menu.has_method("_on_start_pressed"):
			title_menu.call("_on_start_pressed")
	if not _game_started:
		_begin_gameplay()


## Remove all regular wave enemies (bosses/hunters are handled separately).
func _debug_clear_wave_enemies() -> void:
	if enemies_root == null:
		return
	for child in enemies_root.get_children():
		if child.has_meta("hunter") or child.has_meta("boss_escort"):
			continue
		if child == _boss:
			continue
		child.queue_free()


## Re-enable processing on the enemy root (it is disabled while the title
## screen is up) so freshly spawned hunters/bosses actually run.
func _debug_enable_enemies() -> Node:
	if enemies_root == null:
		return null
	enemies_root.process_mode = Node.PROCESS_MODE_INHERIT
	return enemies_root


## Jump straight to the Dreadnought boss fight (side view).
func debug_jump_to_boss() -> void:
	_debug_ensure_started()
	_debug_enable_enemies()
	if _boss_spawned and _boss != null and is_instance_valid(_boss):
		return
	# Reset any phase-2 state so the flow runs cleanly from the boss.
	_phase = 0
	_boss_defeated = false
	_final_spawned = false
	_final_defeated = false
	_lull_timer = 0.0
	if _camera != null:
		_camera.set("top_down", false)
	if player_node != null:
		player_node.set("top_down", false)
	_debug_clear_wave_enemies()
	_wave_index = boss_spawn_wave
	_spawn_timer = 0.0
	_spawn_boss()


## Jump straight into the top-down phase (hunter patrol, no final boss yet).
func debug_jump_to_top_down() -> void:
	_debug_ensure_started()
	_debug_enable_enemies()
	_debug_clear_wave_enemies()
	if _boss != null and is_instance_valid(_boss):
		_boss.queue_free()
		_boss = null
	_boss_spawned = true
	_boss_defeated = true
	_final_spawned = false
	_final_defeated = false
	_lull_timer = 0.0
	_phase = 2
	_transition_timer = 0.0
	_phase2_timer = 999999.0  # hold the patrol; the menu can jump to the boss
	_hunter_timer = 0.4
	if _terrain != null:
		_terrain.set("fade", 1.0)
	if _city != null:
		_city.visible = false
	if _camera != null:
		_camera.set("top_down", true)
	if player_node != null:
		player_node.set("top_down", true)
		(player_node as Node3D).global_position.z = 0.0
	phase_changed.emit(2)
	# Spawn deferred: adding a mesh-building hunter mid-input callback while
	# the scene is mid-frame can stall; let the patrol loop spawn it instead.
	_hunter_timer = 0.05


## Jump straight to the final boss in the top-down arena.
func debug_jump_to_final_boss() -> void:
	_debug_ensure_started()
	_debug_enable_enemies()
	if _final_spawned and _boss != null and is_instance_valid(_boss):
		return
	_debug_clear_wave_enemies()
	for child in enemies_root.get_children():
		if child.has_meta("hunter"):
			child.queue_free()
	if _boss != null and is_instance_valid(_boss) and not _final_spawned:
		_boss.queue_free()
		_boss = null
	_boss_spawned = true
	_boss_defeated = true
	_final_defeated = false
	_lull_timer = 0.0
	_phase = 2
	_transition_timer = 0.0
	_phase2_timer = 0.05  # let _update_top_down spawn it next frame (unpaused)
	if _terrain != null:
		_terrain.set("fade", 1.0)
	if _city != null:
		_city.visible = false
	if _camera != null:
		_camera.set("top_down", true)
	if player_node != null:
		player_node.set("top_down", true)
		(player_node as Node3D).global_position.z = 0.0
	phase_changed.emit(2)


## Restore the player to full shield and clear any crash state.
func debug_heal_player() -> void:
	if player_node == null or not is_instance_valid(player_node):
		return
	player_node.set("shield", float(player_node.get("max_shield")))
	player_node.set("state", 0)  # FlightState.ALIVE
	if player_node.has_signal("shield_changed"):
		player_node.emit_signal("shield_changed", float(player_node.get("shield")), float(player_node.get("max_shield")))


## Instantly defeat whichever boss is currently alive (Dreadnought or final).
func debug_defeat_current_boss() -> void:
	if _boss == null or not is_instance_valid(_boss):
		return
	if _boss.has_method("debug_kill"):
		_boss.call("debug_kill")
		return
	if _boss.has_method("take_damage"):
		_boss.call("take_damage", 999999)


# ---------------------------------------------------------------------------
# Boss intro cinematics
# ---------------------------------------------------------------------------

func _start_intro(kind: int) -> void:
	_intro = kind
	_intro_t = 0.0
	_intro_shot = -1
	_intro_released = false
	_intro_titled = false
	if _overlay != null:
		_overlay.call("set_bars", true)
	if _hud != null:
		_hud.visible = false
	if player_node != null and is_instance_valid(player_node):
		if player_node.has_method("set_controls_enabled"):
			player_node.set_controls_enabled(false)
		player_node.set("_hit_invuln_timer", 999.0)
	_clear_enemy_fire()


func _end_intro() -> void:
	_intro = Intro.NONE
	if _overlay != null:
		_overlay.call("set_bars", false)
	if _hud != null:
		_hud.visible = true
	if _camera != null and _camera.has_method("end_cinematic") and not _intro_released:
		_camera.call("end_cinematic", 0.8)
	if player_node != null and is_instance_valid(player_node):
		player_node.set("_hit_invuln_timer", 0.6)
		if player_node.has_method("set_controls_enabled"):
			player_node.set_controls_enabled(true)


func _clear_enemy_fire() -> void:
	for n in get_tree().get_nodes_in_group("boss_shot"):
		n.queue_free()
	for child in get_children():
		if child.get_script() == EnemyBulletScript:
			child.queue_free()


func _update_intro(delta: float) -> void:
	_intro_t += delta
	var boss := _boss as Node3D
	if boss == null or not is_instance_valid(boss) or (boss.has_method("is_defeated") and bool(boss.call("is_defeated"))):
		_end_intro()
		return
	if _intro == Intro.DREADNOUGHT:
		_intro_dreadnought(boss)
	else:
		_intro_seraphim(boss)
	if boss.has_method("is_entered") and bool(boss.call("is_entered")):
		_end_intro()


func _cam_shot(shot: int, pos: Vector3, look: Vector3, fov_deg: float) -> void:
	if _camera == null or not _camera.has_method("set_cinematic_shot"):
		return
	var cut: bool = shot != _intro_shot
	_intro_shot = shot
	_camera.call("set_cinematic_shot", pos, look, fov_deg, cut)


func _release_camera(blend_time: float) -> void:
	if _intro_released:
		return
	_intro_released = true
	if _camera != null and _camera.has_method("end_cinematic"):
		_camera.call("end_cinematic", blend_time)


## Dreadnought: wide low pan as it sweeps past behind the skyline, then a
## low three-quarter tracking shot along the hull as it arrives on station.
func _intro_dreadnought(boss: Node3D) -> void:
	var s: float = float(boss.get("_scale")) if boss.get("_scale") != null else 1.0
	var L: float = 46.0 * s
	var p: Vector3 = boss.global_position
	var anchor: Vector3 = boss.get("_anchor") if boss.get("_anchor") != null else p
	var fly: float = float(boss.get("flyover_duration"))
	# The side city is only built as wide as the gameplay view, so every
	# shot keeps its framing inside that span (no looking past the edge).
	if _intro_t < fly:
		# Shot 1: near-eye-level wide shot; the hull sweeps through frame
		# (the look target is clamped so the camera pans only a little).
		var look := Vector3(clampf(p.x, -18.0, 18.0), anchor.y + 2.0 * s, -20.0)
		var cam_pos := Vector3(look.x * 0.3, anchor.y - 0.10 * L, 46.0)
		_cam_shot(0, cam_pos, look, 46.0)
	elif _intro_t < fly + 2.6:
		# Shot 2: low front three-quarter near its station, panning as it
		# slides in from the right and slowly dollying forward.
		var k: float = _intro_t - fly
		var cam_pos2 := anchor + Vector3(-0.55 * L + k * 0.05 * L, -0.12 * L, 0.80 * L - k * 0.04 * L)
		var look2 := Vector3(minf(p.x, anchor.x + 0.35 * L), p.y + 0.02 * L, p.z)
		_cam_shot(1, cam_pos2, look2, 42.0)
		if not _intro_titled and k > 0.5:
			_intro_titled = true
			_overlay.call("show_title", "DREADNOUGHT", "HEAVY ASSAULT CARRIER", 3.0)
			Sfx.play_explosion(self, true)
	else:
		_release_camera(1.4)


## Seraphim: rises out of the canyon mist (looking down from just above the
## towers), then an orbit around it as the wings unfurl and the halo flares.
func _intro_seraphim(boss: Node3D) -> void:
	var p: Vector3 = boss.global_position
	if _intro_t < 2.6:
		var cam_pos := Vector3(p.x - 30.0, 7.0, p.z + 27.0)
		_cam_shot(0, cam_pos, p + Vector3(-2.0, 2.0, 0.0), 44.0)
	elif _intro_t < 5.0:
		var k: float = clampf((_intro_t - 2.6) / 2.4, 0.0, 1.0)
		var a: float = lerpf(0.15, 1.25, k * k * (3.0 - 2.0 * k))
		var r: float = 31.0
		var cam_pos2 := p + Vector3(-sin(a) * r, 9.0 - k * 3.0, cos(a) * r)
		_cam_shot(1, cam_pos2, p + Vector3(0.0, 1.0, 0.0), 42.0)
		if not _intro_titled and k > 0.15:
			_intro_titled = true
			_overlay.call("show_title", "SERAPHIM", "SIX-WINGED ARBITER", 3.0)
	else:
		_release_camera(1.4)
