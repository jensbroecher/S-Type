@tool
class_name ShipEnginePart
extends ShipPart

enum Variant { SINGLE_TURBINE, TWIN_THRUSTER, TRIPLE_ION }

var thruster_flames: Array[MeshInstance3D] = []
var _flame_base_scale: Array[Vector3] = []


func build(palette: ShipPalette, config: Dictionary = {}) -> void:
	clear_children()
	thruster_flames.clear()
	_flame_base_scale.clear()

	var variant: int = config.get("variant", Variant.TWIN_THRUSTER)
	match variant:
		Variant.SINGLE_TURBINE:
			_build_single_turbine(palette)
		Variant.TRIPLE_ION:
			_build_triple_ion(palette)
		_:
			_build_twin_thruster(palette)


func set_thrust(amount: float, pulse_time: float = 0.0) -> void:
	var clamped: float = clampf(amount, 0.25, 2.0)
	var flicker: float = 1.0 + sin(pulse_time * 38.0) * 0.08 + sin(pulse_time * 23.0) * 0.04
	var stretch: float = clamped * flicker
	for i in range(thruster_flames.size()):
		var flame := thruster_flames[i]
		if not is_instance_valid(flame):
			continue
		# Plume root stays anchored at the nozzle; only the tail length and width breathe.
		var base: Vector3 = _flame_base_scale[i]
		var widen: float = 0.93 + 0.09 * stretch
		flame.scale = Vector3(base.x * stretch, base.y * widen, base.z * widen)


func _add_nozzle(
	tag: String,
	offset: Vector3,
	outer_r: float,
	length: float,
	flame_len: float,
	p: ShipPalette
) -> void:
	# Lathe-turned curved jet nozzle bell extending along -X
	add_lathe_body("Bell_" + tag, [
		Vector2( 0.10, outer_r * 0.96),
		Vector2(-length * 0.18, outer_r * 1.06),
		Vector2(-length * 0.45, outer_r * 0.98),
		Vector2(-length * 0.85, outer_r * 0.82),
		Vector2(-length * 1.00, outer_r * 0.88),
	], offset, p.dark_frame_mat, 20)

	# Secondary metallic cooling collar
	add_lathe_body("Collar_" + tag, [
		Vector2( 0.04, outer_r * 1.08),
		Vector2(-length * 0.26, outer_r * 1.12),
		Vector2(-length * 0.34, outer_r * 1.02),
	], offset, p.secondary_mat, 20)

	# Glowing inner plasma emitter disc
	add_cylinder("Core_" + tag, outer_r * 0.68, outer_r * 0.68, 0.16, offset + Vector3(-length * 0.92, 0.0, 0.0), p.engine_core_mat, Vector3(0.0, 0.0, 90.0), 18)
	# Emissive hot ring just inside the nozzle lip
	add_lathe_body("LipGlow_" + tag, [
		Vector2(-length * 0.88, outer_r * 0.80),
		Vector2(-length * 0.95, outer_r * 0.86),
		Vector2(-length * 1.00, outer_r * 0.80),
	], offset, p.engine_glow_mat, 20)

	# Unit-length plasma plume profile (lathe runs from x = 0 at the nozzle to
	# x = -1 at the tail tip; the mesh is scaled per-thruster to flame length).
	var plume_profile := [
		Vector2( 0.00, 0.84),
		Vector2(-0.10, 1.00),
		Vector2(-0.28, 0.84),
		Vector2(-0.55, 0.54),
		Vector2(-0.82, 0.24),
		Vector2(-1.00, 0.02),
	]

	# Outer additive plasma sheath
	var flame_root := offset + Vector3(-length * 0.90, 0.0, 0.0)
	var outer_scale := Vector3(flame_len * 1.15, outer_r * 1.12, outer_r * 1.12)
	var outer_flame := add_lathe_body("Flame_" + tag, plume_profile, flame_root, p.plume_outer_mat, 22)
	outer_flame.scale = outer_scale
	outer_flame.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	thruster_flames.append(outer_flame)
	_flame_base_scale.append(outer_scale)

	# Inner white-hot plasma core
	var inner_len: float = flame_len * 0.60
	var inner_scale := Vector3(inner_len, outer_r * 0.54, outer_r * 0.54)
	var inner_flame := add_lathe_body("FlameCore_" + tag, plume_profile, flame_root + Vector3(0.02, 0.0, 0.0), p.plume_inner_mat, 18)
	inner_flame.scale = inner_scale
	inner_flame.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	thruster_flames.append(inner_flame)
	_flame_base_scale.append(inner_scale)


func _build_single_turbine(p: ShipPalette) -> void:
	add_lofted_body("TurbineHousing", [
		{"x": -0.78, "y": 0.0, "h": 1.24, "w": 1.42, "top_bevel": 0.48, "bot_bevel": 0.48, "chine_h": 0.35},
		{"x":  0.12, "y": 0.0, "h": 1.38, "w": 1.68, "top_bevel": 0.50, "bot_bevel": 0.50, "chine_h": 0.35},
	], Vector3.ZERO, p.secondary_mat, Vector3.ZERO, true)

	_add_nozzle("Main", Vector3(-0.62, 0.0, 0.0), 0.66, 1.08, 2.0, p)

	# Four sculpted airfoil vectoring petals
	for angle in [0.0, 90.0, 180.0, 270.0]:
		var rad := deg_to_rad(angle)
		var vane_pos := Vector3(-1.12, sin(rad) * 0.68, cos(rad) * 0.68)
		add_lofted_body("Vane_" + str(int(angle)), [
			{"x": -0.42, "y": 0.0, "h": 0.08, "w": 0.18, "top_bevel": 0.5, "bot_bevel": 0.5, "chine_h": 0.4},
			{"x":  0.35, "y": 0.0, "h": 0.12, "w": 0.30, "top_bevel": 0.5, "bot_bevel": 0.5, "chine_h": 0.4},
		], vane_pos, p.accent_mat, Vector3(angle, 0.0, 0.0), true)


func _build_twin_thruster(p: ShipPalette) -> void:
	# Wide armored quad-thruster housing: two large outboard bells flanking two
	# compact inboard bells, giving the four bright blue plumes of the concept.
	add_lofted_body("TwinManifold", [
		{"x": -0.66, "y": 0.0, "h": 1.08, "w": 2.42, "top_bevel": 0.62, "bot_bevel": 0.58, "chine_h": 0.36},
		{"x": -0.10, "y": 0.0, "h": 1.20, "w": 2.56, "top_bevel": 0.64, "bot_bevel": 0.58, "chine_h": 0.36},
		{"x":  0.18, "y": 0.0, "h": 1.12, "w": 2.30, "top_bevel": 0.60, "bot_bevel": 0.58, "chine_h": 0.36},
	], Vector3.ZERO, p.secondary_mat, Vector3.ZERO, true)

	# Armored outboard nacelle pods wrapping the primary bells.
	for side in [-1.0, 1.0]:
		var s := "R" if side > 0.0 else "L"
		add_lofted_body("NacelleShroud_" + s, [
			{"x": -0.95, "y": 0.0, "h": 0.86, "w": 0.62, "top_bevel": 0.52, "bot_bevel": 0.52, "chine_h": 0.38},
			{"x": -0.35, "y": 0.0, "h": 1.02, "w": 0.72, "top_bevel": 0.50, "bot_bevel": 0.50, "chine_h": 0.38},
			{"x":  0.30, "y": 0.0, "h": 0.82, "w": 0.58, "top_bevel": 0.52, "bot_bevel": 0.52, "chine_h": 0.38},
			{"x":  0.78, "y": 0.0, "h": 0.46, "w": 0.34, "top_bevel": 0.55, "bot_bevel": 0.55, "chine_h": 0.40},
		], Vector3(0.0, 0.0, side * 0.88), p.primary_mat, Vector3.ZERO, true)
		add_lofted_body("NacelleFlash_" + s, [
			{"x": -0.62, "y": 0.48, "h": 0.10, "w": 0.22, "top_bevel": 0.6, "bot_bevel": 0.9, "chine_h": 0.42},
			{"x":  0.48, "y": 0.46, "h": 0.09, "w": 0.16, "top_bevel": 0.6, "bot_bevel": 0.9, "chine_h": 0.42},
		], Vector3(0.0, 0.0, side * 0.88), p.accent_mat, Vector3.ZERO, true)

	_add_nozzle("OuterL", Vector3(-0.62, 0.0, -0.88), 0.44, 1.08, 2.75, p)
	_add_nozzle("OuterR", Vector3(-0.62, 0.0,  0.88), 0.44, 1.08, 2.75, p)
	_add_nozzle("InnerL", Vector3(-0.56, 0.0, -0.30), 0.33, 0.90, 2.25, p)
	_add_nozzle("InnerR", Vector3(-0.56, 0.0,  0.30), 0.33, 0.90, 2.25, p)

	# Sleek center radiator spine between the inboard bells
	add_airfoil_fin("CenterRadiator", 1.05, 0.46, 0.80, -0.28, 0.13, 0.05, Vector3(-0.72, 0.42, 0.0), p.accent_mat)


func _build_triple_ion(p: ShipPalette) -> void:
	add_lofted_body("IonBlock", [
		{"x": -0.58, "y": 0.0, "h": 1.14, "w": 1.66, "top_bevel": 0.45, "bot_bevel": 0.58, "chine_h": 0.35},
		{"x":  0.12, "y": 0.0, "h": 1.24, "w": 1.80, "top_bevel": 0.45, "bot_bevel": 0.58, "chine_h": 0.35},
	], Vector3.ZERO, p.secondary_mat, Vector3.ZERO, true)

	_add_nozzle("Top", Vector3(-0.42, 0.36, 0.0), 0.37, 0.90, 1.55, p)
	_add_nozzle("BotL", Vector3(-0.42, -0.26, -0.52), 0.37, 0.90, 1.55, p)
	_add_nozzle("BotR", Vector3(-0.42, -0.26, 0.52), 0.37, 0.90, 1.55, p)
