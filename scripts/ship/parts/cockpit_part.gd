@tool
class_name ShipCockpitPart
extends ShipPart

enum Variant { BUBBLE, ARMORED, TWIN }


func build(palette: ShipPalette, config: Dictionary = {}) -> void:
	clear_children()

	var variant: int = config.get("variant", Variant.BUBBLE)
	match variant:
		Variant.ARMORED:
			_build_armored(palette)
		Variant.TWIN:
			_build_twin(palette)
		_:
			_build_bubble(palette)


func _build_bubble(p: ShipPalette) -> void:
	# Smooth sculpted cockpit coaming
	add_lofted_body("CanopyCollar", [
		{"x": -1.35, "y": 0.06, "h": 0.26, "w": 0.92, "top_bevel": 0.65, "bot_bevel": 0.92, "chine_h": 0.35},
		{"x":  0.05, "y": 0.06, "h": 0.28, "w": 1.06, "top_bevel": 0.65, "bot_bevel": 0.92, "chine_h": 0.35},
		{"x":  1.35, "y": 0.00, "h": 0.18, "w": 0.76, "top_bevel": 0.60, "bot_bevel": 0.90, "chine_h": 0.35},
	], Vector3.ZERO, p.dark_frame_mat, Vector3.ZERO, true)

	# Teardrop fighter glass canopy
	add_sphere("GlassBubble", 0.54, Vector3(2.25, 0.86, 0.84), Vector3(0.05, 0.24, 0.0), p.canopy_mat)

	# Armored dorsal canopy frame spine and twin side sills over the glass.
	add_lofted_body("CanopySpine", [
		{"x": -0.66, "y": 0.62, "h": 0.15, "w": 0.18, "top_bevel": 0.50, "bot_bevel": 0.80, "chine_h": 0.42},
		{"x":  0.05, "y": 0.72, "h": 0.16, "w": 0.20, "top_bevel": 0.50, "bot_bevel": 0.80, "chine_h": 0.42},
		{"x":  0.78, "y": 0.60, "h": 0.13, "w": 0.15, "top_bevel": 0.50, "bot_bevel": 0.80, "chine_h": 0.42},
	], Vector3.ZERO, p.secondary_mat, Vector3.ZERO, true)
	for side in [-1.0, 1.0]:
		var s := "S" if side > 0.0 else "P"
		add_lofted_body("CanopySill_" + s, [
			{"x": -0.95, "y": 0.42, "h": 0.16, "w": 0.13, "top_bevel": 0.55, "bot_bevel": 0.85, "chine_h": 0.42},
			{"x":  0.05, "y": 0.48, "h": 0.16, "w": 0.14, "top_bevel": 0.55, "bot_bevel": 0.85, "chine_h": 0.42},
			{"x":  0.95, "y": 0.36, "h": 0.12, "w": 0.11, "top_bevel": 0.55, "bot_bevel": 0.85, "chine_h": 0.42},
		], Vector3(0.0, 0.0, side * 0.55), p.secondary_mat, Vector3.ZERO, true)

	# Curved canopy bow arch & rear aerodynamic headrest fairing
	add_lofted_body("CanopyBow", [
		{"x": -0.45, "y": 0.32, "h": 0.56, "w": 0.96, "top_bevel": 0.42, "bot_bevel": 0.82, "chine_h": 0.35},
		{"x": -0.28, "y": 0.34, "h": 0.56, "w": 0.96, "top_bevel": 0.42, "bot_bevel": 0.82, "chine_h": 0.35},
	], Vector3.ZERO, p.secondary_mat, Vector3(0.0, 0.0, 14.0), true)

	add_lofted_body("RearFairing", [
		{"x": -1.85, "y": 0.14, "h": 0.22, "w": 0.54, "top_bevel": 0.40, "bot_bevel": 0.88, "chine_h": 0.35},
		{"x": -0.82, "y": 0.30, "h": 0.46, "w": 0.82, "top_bevel": 0.42, "bot_bevel": 0.88, "chine_h": 0.35},
	], Vector3.ZERO, p.primary_mat, Vector3.ZERO, true)


func _build_armored(p: ShipPalette) -> void:
	# Sleek faceted stealth-fighter armored canopy with wrap-around visor
	add_lofted_body("ArmorHood", [
		{"x": -1.65, "y": 0.18, "h": 0.38, "w": 0.88, "top_bevel": 0.42, "bot_bevel": 0.90, "chine_h": 0.32},
		{"x": -0.25, "y": 0.34, "h": 0.64, "w": 1.12, "top_bevel": 0.38, "bot_bevel": 0.90, "chine_h": 0.32},
		{"x":  0.85, "y": 0.22, "h": 0.42, "w": 0.94, "top_bevel": 0.42, "bot_bevel": 0.88, "chine_h": 0.32},
		{"x":  1.50, "y": 0.06, "h": 0.18, "w": 0.62, "top_bevel": 0.46, "bot_bevel": 0.86, "chine_h": 0.32},
	], Vector3.ZERO, p.secondary_mat, Vector3.ZERO, false)

	add_lofted_body("VisorGlass", [
		{"x": 0.12, "y": 0.28, "h": 0.24, "w": 1.06, "top_bevel": 0.56, "bot_bevel": 0.78, "chine_h": 0.45},
		{"x": 1.28, "y": 0.16, "h": 0.16, "w": 0.78, "top_bevel": 0.56, "bot_bevel": 0.78, "chine_h": 0.45},
	], Vector3.ZERO, p.canopy_mat, Vector3.ZERO, true)

	add_lofted_body("SensorCrest", [
		{"x": -1.15, "y": 0.62, "h": 0.14, "w": 0.30, "top_bevel": 0.45, "bot_bevel": 0.85, "chine_h": 0.35},
		{"x": -0.25, "y": 0.68, "h": 0.16, "w": 0.38, "top_bevel": 0.45, "bot_bevel": 0.85, "chine_h": 0.35},
	], Vector3.ZERO, p.accent_mat, Vector3.ZERO, true)


func _build_twin(p: ShipPalette) -> void:
	# Elongated tandem interceptor canopy
	add_lofted_body("TandemBase", [
		{"x": -2.05, "y": 0.06, "h": 0.24, "w": 0.88, "top_bevel": 0.65, "bot_bevel": 0.92, "chine_h": 0.35},
		{"x": -0.25, "y": 0.08, "h": 0.28, "w": 1.06, "top_bevel": 0.65, "bot_bevel": 0.92, "chine_h": 0.35},
		{"x":  1.50, "y": 0.00, "h": 0.18, "w": 0.74, "top_bevel": 0.60, "bot_bevel": 0.90, "chine_h": 0.35},
	], Vector3.ZERO, p.dark_frame_mat, Vector3.ZERO, true)

	add_sphere("FrontGlass", 0.50, Vector3(1.95, 0.78, 0.80), Vector3(0.45, 0.23, 0.0), p.canopy_mat)
	add_sphere("RearGlass", 0.50, Vector3(1.85, 0.86, 0.84), Vector3(-0.88, 0.27, 0.0), p.canopy_mat)

	add_lofted_body("CenterDivider", [
		{"x": -0.32, "y": 0.34, "h": 0.56, "w": 0.92, "top_bevel": 0.44, "bot_bevel": 0.85, "chine_h": 0.35},
		{"x": -0.10, "y": 0.36, "h": 0.56, "w": 0.92, "top_bevel": 0.44, "bot_bevel": 0.85, "chine_h": 0.35},
	], Vector3.ZERO, p.primary_mat, Vector3(0.0, 0.0, 10.0), true)

	add_lofted_body("AccentArch", [
		{"x": -0.30, "y": 0.62, "h": 0.09, "w": 0.46, "top_bevel": 0.55, "bot_bevel": 0.85, "chine_h": 0.4},
		{"x": -0.08, "y": 0.63, "h": 0.09, "w": 0.46, "top_bevel": 0.55, "bot_bevel": 0.85, "chine_h": 0.4},
	], Vector3.ZERO, p.accent_mat, Vector3.ZERO, true)
