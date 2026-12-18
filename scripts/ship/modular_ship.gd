@tool
class_name ModularShip
extends Node3D

@export_group("Modular Parts")
@export var hull_type: ShipHullPart.Variant = ShipHullPart.Variant.INTERCEPTOR:
	set(value):
		hull_type = value
		_request_rebuild()

@export var cockpit_type: ShipCockpitPart.Variant = ShipCockpitPart.Variant.BUBBLE:
	set(value):
		cockpit_type = value
		_request_rebuild()

@export var wing_type: ShipWingPart.Variant = ShipWingPart.Variant.SWEPT:
	set(value):
		wing_type = value
		_request_rebuild()

@export var engine_type: ShipEnginePart.Variant = ShipEnginePart.Variant.TWIN_THRUSTER:
	set(value):
		engine_type = value
		_request_rebuild()

@export var weapon_type: ShipWeaponPart.Variant = ShipWeaponPart.Variant.TRI_BLASTER:
	set(value):
		weapon_type = value
		_request_rebuild()

@export_group("Appearance")
@export var primary_color: Color = Color(0.47, 0.52, 0.63):
	set(value):
		primary_color = value
		_request_rebuild()

@export var secondary_color: Color = Color(0.12, 0.14, 0.20):
	set(value):
		secondary_color = value
		_request_rebuild()

@export var accent_color: Color = Color(0.92, 0.32, 0.18):
	set(value):
		accent_color = value
		_request_rebuild()

@export var glow_color: Color = Color(0.18, 0.78, 1.0):
	set(value):
		glow_color = value
		_request_rebuild()

@export_range(0.15, 4.0, 0.02) var ship_scale: float = 0.42:
	set(value):
		ship_scale = value
		if _assembly_root:
			_assembly_root.scale = Vector3.ONE * ship_scale

var _assembly_root: Node3D
var _palette: ShipPalette
var _hull_part: ShipHullPart
var _cockpit_part: ShipCockpitPart
var _wing_part: ShipWingPart
var _engine_part: ShipEnginePart
var _weapon_part: ShipWeaponPart

var _thrust_level: float = 0.8
var _charge_ratio: float = 0.0
var _pulse_time: float = 0.0
var _is_ready: bool = false

var _engine_light: OmniLight3D
var _strobe_mat: StandardMaterial3D


func _ready() -> void:
	_is_ready = true
	rebuild_ship()


func _process(delta: float) -> void:
	if Engine.is_editor_hint():
		return
	_pulse_time += delta
	if _engine_part:
		_engine_part.set_thrust(_thrust_level, _pulse_time)
	if _strobe_mat:
		# Short white anti-collision strobe blink every ~1.8 s.
		var blink: float = pow(maxf(sin(_pulse_time * 3.5), 0.0), 18.0)
		_strobe_mat.emission_energy_multiplier = lerpf(0.35, 10.0, blink)


func _request_rebuild() -> void:
	if _is_ready:
		rebuild_ship()


func rebuild_ship() -> void:
	if _assembly_root and is_instance_valid(_assembly_root):
		remove_child(_assembly_root)
		_assembly_root.queue_free()

	_assembly_root = Node3D.new()
	_assembly_root.name = "ShipAssembly"
	# Parts are authored in a +X forward / +Y dorsal / +-Z wing convention.
	# Present a clean side profile facing +X (classic side-scrolling shmup view).
	_assembly_root.rotation_degrees = Vector3.ZERO
	_assembly_root.scale = Vector3.ONE * ship_scale
	add_child(_assembly_root)

	_palette = ShipPalette.new(primary_color, secondary_color, accent_color, glow_color)

	# 1. Core Hull (provides hardpoints for all other modules)
	_hull_part = ShipHullPart.new()
	_hull_part.name = "Hull"
	_assembly_root.add_child(_hull_part)
	_hull_part.build(_palette, {"variant": hull_type})
	var hp: Dictionary = _hull_part.hardpoints

	# 2. Cockpit mounted on dorsal hull hardpoint
	_cockpit_part = ShipCockpitPart.new()
	_cockpit_part.name = "Cockpit"
	_cockpit_part.position = hp.get("cockpit", Vector3(0.75, 0.68, 0.0))
	_assembly_root.add_child(_cockpit_part)
	_cockpit_part.build(_palette, {"variant": cockpit_type})

	# 3. Wings mounted symmetrically on hull sides
	var wing_hp: Vector3 = hp.get("wings", Vector3(-0.65, -0.05, 1.1))
	_wing_part = ShipWingPart.new()
	_wing_part.name = "Wings"
	_wing_part.position = Vector3(wing_hp.x, wing_hp.y, 0.0)
	_assembly_root.add_child(_wing_part)
	_wing_part.build(_palette, {
		"variant": wing_type,
		"root_z": wing_hp.z,
	})

	# 4. Engine module mounted at rear hull hardpoint
	_engine_part = ShipEnginePart.new()
	_engine_part.name = "Engine"
	_engine_part.position = hp.get("engine", Vector3(-3.75, 0.0, 0.0))
	_assembly_root.add_child(_engine_part)
	_engine_part.build(_palette, {"variant": engine_type})
	_engine_part.set_thrust(_thrust_level, _pulse_time)

	# 5. Weapon module mounted on nose and/or wing hardpoints
	var world_wing_mounts: Array[Vector3] = []
	for local_mount in _wing_part.weapon_mounts:
		world_wing_mounts.append(_wing_part.position + local_mount)

	_weapon_part = ShipWeaponPart.new()
	_weapon_part.name = "Weapons"
	_assembly_root.add_child(_weapon_part)
	_weapon_part.build(_palette, {
		"variant": weapon_type,
		"nose_mount": hp.get("nose_weapon", Vector3(3.1, -0.58, 0.0)),
		"wing_mounts": world_wing_mounts,
	})
	_weapon_part.set_charge_ratio(_charge_ratio)

	# 6. Engine glow light + wingtip navigation lights
	var engine_mount: Vector3 = hp.get("engine", Vector3(-3.7, 0.0, 0.0))
	_engine_light = OmniLight3D.new()
	_engine_light.name = "EngineGlow"
	_engine_light.light_color = glow_color
	_engine_light.light_energy = 2.2
	_engine_light.omni_range = 4.5
	_engine_light.omni_attenuation = 1.4
	_engine_light.shadow_enabled = false
	# Model space: slightly aft and camera-side to illuminate the rear hull in side view.
	_engine_light.position = engine_mount + Vector3(-1.5, 0.45, 0.6)
	_assembly_root.add_child(_engine_light)
	_build_nav_lights(engine_mount)


func _build_nav_lights(engine_mount: Vector3) -> void:
	# Attached to the engine module so they sit on the rear housing for any hull.
	var port_mat := _make_light_mat(Color(1.0, 0.16, 0.22), 4.2)
	var starboard_mat := _make_light_mat(Color(0.20, 1.0, 0.62), 4.0)
	_strobe_mat = _make_light_mat(Color(0.85, 0.95, 1.0), 0.35)

	var port := _make_nav_sphere("NavPort", 0.085, port_mat)
	port.position = Vector3(-0.15, 0.42, -0.86)
	_engine_part.add_child(port)
	var starboard := _make_nav_sphere("NavStarboard", 0.085, starboard_mat)
	starboard.position = Vector3(-0.15, 0.42, 0.86)
	_engine_part.add_child(starboard)
	var strobe := _make_nav_sphere("Strobe", 0.07, _strobe_mat)
	strobe.position = Vector3(-0.05, 0.74, 0.0)
	_engine_part.add_child(strobe)


func _make_light_mat(color: Color, energy: float) -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.albedo_color = color
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.emission_enabled = true
	mat.emission = color
	mat.emission_energy_multiplier = energy
	return mat


func _make_nav_sphere(sphere_name: String, radius: float, mat: Material) -> MeshInstance3D:
	var inst := MeshInstance3D.new()
	inst.name = sphere_name
	var sphere := SphereMesh.new()
	sphere.radius = radius
	sphere.height = radius * 2.0
	sphere.radial_segments = 10
	sphere.rings = 6
	inst.mesh = sphere
	inst.material_override = mat
	inst.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return inst


func get_muzzle_global_positions() -> Array[Vector3]:
	var positions: Array[Vector3] = []
	if _weapon_part:
		for marker in _weapon_part.muzzles:
			if is_instance_valid(marker):
				positions.append(marker.global_position)
	return positions


func set_thrust(amount: float) -> void:
	_thrust_level = clampf(amount, 0.25, 2.0)
	if _palette:
		var t: float = (_thrust_level - 0.25) / 1.75
		_palette.engine_glow_mat.emission_energy_multiplier = lerpf(2.0, 5.5, t)
		_palette.engine_core_mat.emission_energy_multiplier = lerpf(3.5, 8.5, t)
		_palette.plume_outer_mat.set_shader_parameter("intensity", lerpf(1.05, 1.95, t))
		_palette.plume_inner_mat.set_shader_parameter("intensity", lerpf(1.15, 2.10, t))
		if _engine_light and is_instance_valid(_engine_light):
			_engine_light.light_energy = lerpf(1.3, 3.1, t)


func set_charge_ratio(ratio: float) -> void:
	_charge_ratio = clampf(ratio, 0.0, 1.0)
	if _weapon_part:
		_weapon_part.set_charge_ratio(_charge_ratio)
	if _palette:
		_palette.weapon_glow_mat.emission_energy_multiplier = lerpf(0.6, 8.5, _charge_ratio)


func randomize_ship() -> void:
	hull_type = randi() % ShipHullPart.Variant.size() as ShipHullPart.Variant
	cockpit_type = randi() % ShipCockpitPart.Variant.size() as ShipCockpitPart.Variant
	wing_type = randi() % ShipWingPart.Variant.size() as ShipWingPart.Variant
	engine_type = randi() % ShipEnginePart.Variant.size() as ShipEnginePart.Variant
	weapon_type = randi() % ShipWeaponPart.Variant.size() as ShipWeaponPart.Variant
	rebuild_ship()
