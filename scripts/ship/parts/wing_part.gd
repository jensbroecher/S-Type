@tool
class_name ShipWingPart
extends ShipPart

enum Variant { SWEPT, FORWARD, X_WING, HEAVY }

## Weapon attachment points in ShipWingPart local space (port & starboard).
var weapon_mounts: Array[Vector3] = []


func build(palette: ShipPalette, config: Dictionary = {}) -> void:
	clear_children()
	weapon_mounts.clear()

	var variant: int = config.get("variant", Variant.SWEPT)
	var root_z: float = config.get("root_z", 1.05)

	match variant:
		Variant.FORWARD:
			_build_forward(palette, root_z)
		Variant.X_WING:
			_build_x_wing(palette, root_z)
		Variant.HEAVY:
			_build_heavy(palette, root_z)
		_:
			_build_swept(palette, root_z)


func _build_swept(p: ShipPalette, root_z: float) -> void:
	for side in [-1.0, 1.0]:
		var s := "R" if side > 0.0 else "L"
		var root := Vector3(0.0, 0.0, side * root_z)
		var span: float = 3.45
		var sweep: float = -1.72
		# Sculpted cambered swept delta airfoil
		add_airfoil_wing("MainWing_" + s, side, 3.45, 1.18, span, sweep, -0.20, 0.36, 0.12, root, p.primary_mat, 0.2)
		# Leading-edge accent cuff
		add_airfoil_wing("WingStripe_" + s, side, 0.56, 0.34, 2.90, -1.46, -0.17, 0.39, 0.14, root + Vector3(1.28, 0.02, 0.0), p.accent_mat, 0.22)
		# Swept airfoil winglet
		add_airfoil_fin("Winglet_" + s, 1.30, 0.46, 0.92, -0.48, 0.14, 0.06, Vector3(sweep + 0.05, -0.20, side * (root_z + span - 0.04)), p.secondary_mat, Vector3(side * -22.0, 0.0, 0.0))
		# Trailing-edge flap plate (armor detail near the wing root)
		add_airfoil_wing("WingFlap_" + s, side, 0.95, 0.52, 1.65, -0.78, -0.14, 0.20, 0.09, root + Vector3(-1.42, 0.03, 0.0), p.secondary_mat, 0.16)
		# Armored mid-wing hardpoint pod near the tip, carrying the pulse cannons.
		var pod_pos := Vector3(-1.22, 0.04, side * (root_z + 3.02))
		add_lofted_body("TipPod_" + s, [
			{"x": -1.08, "y": 0.0, "h": 0.30, "w": 0.34, "top_bevel": 0.55, "bot_bevel": 0.55, "chine_h": 0.38},
			{"x": -0.30, "y": 0.0, "h": 0.48, "w": 0.46, "top_bevel": 0.54, "bot_bevel": 0.54, "chine_h": 0.38},
			{"x":  0.50, "y": 0.0, "h": 0.38, "w": 0.36, "top_bevel": 0.54, "bot_bevel": 0.54, "chine_h": 0.38},
			{"x":  0.98, "y": 0.0, "h": 0.18, "w": 0.20, "top_bevel": 0.56, "bot_bevel": 0.56, "chine_h": 0.40},
		], pod_pos, p.secondary_mat, Vector3.ZERO, true)
		add_lofted_body("PodStripe_" + s, [
			{"x": -0.72, "y": 0.24, "h": 0.09, "w": 0.20, "top_bevel": 0.6, "bot_bevel": 0.9, "chine_h": 0.4},
			{"x":  0.52, "y": 0.20, "h": 0.08, "w": 0.15, "top_bevel": 0.6, "bot_bevel": 0.9, "chine_h": 0.4},
		], pod_pos, p.accent_mat, Vector3.ZERO, true)
		var mount := pod_pos + Vector3(0.72, 0.25, 0.0)
		weapon_mounts.append(mount)


func _build_forward(p: ShipPalette, root_z: float) -> void:
	for side in [-1.0, 1.0]:
		var s := "R" if side > 0.0 else "L"
		var root := Vector3(-0.35, 0.0, side * root_z)
		# Aggressive forward-swept airfoil
		add_airfoil_wing("FwdWing_" + s, side, 2.55, 0.92, 3.2, 1.48, 0.22, 0.32, 0.12, root, p.primary_mat, 0.22)
		# Rear canard stabilizer foil
		add_airfoil_wing("RearFoil_" + s, side, 1.35, 0.52, 1.5, -0.48, -0.14, 0.22, 0.09, Vector3(-1.72, 0.05, side * root_z), p.secondary_mat, 0.14)
		# Lathe-turned streamlined wingtip pod
		var tip_pos := Vector3(1.18, 0.22, side * (root_z + 3.18))
		add_lathe_body("TipPod_" + s, [
			Vector2(-0.85, 0.05),
			Vector2(-0.45, 0.16),
			Vector2( 0.35, 0.17),
			Vector2( 0.85, 0.09),
			Vector2( 1.08, 0.02),
		], tip_pos, p.accent_mat, 14)
		weapon_mounts.append(Vector3(1.32, 0.22, side * (root_z + 3.18)))


func _build_x_wing(p: ShipPalette, root_z: float) -> void:
	for side in [-1.0, 1.0]:
		var s := "R" if side > 0.0 else "L"
		# Upper & lower split cambered airfoils
		add_airfoil_wing("UpperFoil_" + s, side, 2.4, 0.92, 3.0, -0.72, 1.15, 0.26, 0.1, Vector3(-0.2, 0.26, side * root_z), p.primary_mat, 0.18)
		add_airfoil_wing("LowerFoil_" + s, side, 2.4, 0.92, 3.0, -0.72, -1.15, 0.26, 0.1, Vector3(-0.2, -0.26, side * root_z), p.secondary_mat, -0.18)
		# Streamlined tip nacelles
		for v_sign in [-1.0, 1.0]:
			var v_tag := "Top" if v_sign > 0.0 else "Bot"
			var tip_pos := Vector3(-0.92, v_sign * 1.41, side * (root_z + 2.98))
			add_lathe_body("TipNacelle_" + v_tag + "_" + s, [
				Vector2(-0.62, 0.05),
				Vector2(-0.20, 0.13),
				Vector2( 0.42, 0.13),
				Vector2( 0.72, 0.04),
			], tip_pos, p.accent_mat, 12)
		weapon_mounts.append(Vector3(-0.35, 1.41, side * (root_z + 2.98)))
		weapon_mounts.append(Vector3(-0.35, -1.41, side * (root_z + 2.98)))


func _build_heavy(p: ShipPalette, root_z: float) -> void:
	for side in [-1.0, 1.0]:
		var s := "R" if side > 0.0 else "L"
		var root := Vector3(-0.15, 0.0, side * root_z)
		# Broad sculpted inner armored airfoil
		add_airfoil_wing("InnerArmorWing_" + s, side, 3.65, 2.35, 2.12, -0.45, -0.04, 0.46, 0.30, root, p.primary_mat, 0.16)
		# Outer angled drop-wing airfoil
		add_airfoil_wing("OuterWing_" + s, side, 2.25, 1.02, 1.6, -0.68, -0.48, 0.28, 0.12, root + Vector3(-0.45, -0.04, side * 2.08), p.secondary_mat, 0.18)
		# Sculpted mid-wing armored thruster/weapon nacelle
		var pod_pos := Vector3(0.05, 0.0, side * (root_z + 2.08))
		add_lofted_body("ArmorPod_" + s, [
			{"x": -1.35, "y": 0.0, "h": 0.48, "w": 0.46, "top_bevel": 0.48, "bot_bevel": 0.48, "chine_h": 0.34},
			{"x": -0.25, "y": 0.0, "h": 0.64, "w": 0.60, "top_bevel": 0.46, "bot_bevel": 0.46, "chine_h": 0.34},
			{"x":  1.05, "y": 0.0, "h": 0.46, "w": 0.44, "top_bevel": 0.48, "bot_bevel": 0.48, "chine_h": 0.34},
			{"x":  1.45, "y": 0.0, "h": 0.24, "w": 0.24, "top_bevel": 0.50, "bot_bevel": 0.50, "chine_h": 0.36},
		], pod_pos, p.dark_frame_mat, Vector3.ZERO, true)
		add_lofted_body("PodStripe_" + s, [
			{"x": -0.85, "y": 0.28, "h": 0.10, "w": 0.28, "top_bevel": 0.6, "bot_bevel": 0.85, "chine_h": 0.4},
			{"x":  0.85, "y": 0.26, "h": 0.09, "w": 0.22, "top_bevel": 0.6, "bot_bevel": 0.85, "chine_h": 0.4},
		], pod_pos, p.accent_mat, Vector3.ZERO, true)
		weapon_mounts.append(pod_pos + Vector3(0.75, -0.28, 0.0))
