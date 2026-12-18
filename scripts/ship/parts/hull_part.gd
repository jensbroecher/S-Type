@tool
class_name ShipHullPart
extends ShipPart

enum Variant { INTERCEPTOR, VANGUARD, DART }

var hardpoints: Dictionary = {}


func build(palette: ShipPalette, config: Dictionary = {}) -> void:
	clear_children()
	hardpoints.clear()

	var variant: int = config.get("variant", Variant.INTERCEPTOR)
	match variant:
		Variant.VANGUARD:
			_build_vanguard(palette)
		Variant.DART:
			_build_dart(palette)
		_:
			_build_interceptor(palette)


func _build_interceptor(p: ShipPalette) -> void:
	# Continuous multi-station lofted starfighter fuselage (smooth curved nose to tapered rear)
	add_lofted_body("MainFuselage", [
		{"x": -3.75, "y":  0.00, "h": 1.18, "w": 1.65, "top_bevel": 0.52, "bot_bevel": 0.58, "chine_h": 0.36},
		{"x": -2.40, "y":  0.04, "h": 1.52, "w": 2.08, "top_bevel": 0.46, "bot_bevel": 0.54, "chine_h": 0.32},
		{"x": -0.40, "y":  0.04, "h": 1.56, "w": 2.12, "top_bevel": 0.44, "bot_bevel": 0.52, "chine_h": 0.30},
		{"x":  1.50, "y": -0.02, "h": 1.24, "w": 1.66, "top_bevel": 0.42, "bot_bevel": 0.50, "chine_h": 0.28},
		{"x":  3.20, "y": -0.14, "h": 0.72, "w": 1.00, "top_bevel": 0.40, "bot_bevel": 0.48, "chine_h": 0.26},
		{"x":  4.65, "y": -0.26, "h": 0.28, "w": 0.38, "top_bevel": 0.38, "bot_bevel": 0.45, "chine_h": 0.25},
	], Vector3.ZERO, p.primary_mat, Vector3.ZERO, true)

	# Lathe-turned aerodynamic nose radome tip
	add_lathe_body("NoseTip", [
		Vector2(0.00, 0.17),
		Vector2(0.32, 0.13),
		Vector2(0.68, 0.06),
		Vector2(0.90, 0.015),
	], Vector3(4.58, -0.26, 0.0), p.accent_mat, 16)

	# Sculpted dorsal spine fairing blending behind cockpit
	add_lofted_body("DorsalSpine", [
		{"x": -3.55, "y": 0.62, "h": 0.32, "w": 0.52, "top_bevel": 0.35, "bot_bevel": 0.85, "chine_h": 0.35},
		{"x": -1.75, "y": 0.82, "h": 0.48, "w": 0.76, "top_bevel": 0.36, "bot_bevel": 0.88, "chine_h": 0.35},
		{"x": -0.25, "y": 0.78, "h": 0.34, "w": 0.64, "top_bevel": 0.38, "bot_bevel": 0.85, "chine_h": 0.35},
	], Vector3.ZERO, p.secondary_mat, Vector3.ZERO, true)

	# Sleek forward nose racing stripe
	add_lofted_body("NoseStripe", [
		{"x": 1.65, "y":  0.54, "h": 0.09, "w": 0.44, "top_bevel": 0.65, "bot_bevel": 0.9, "chine_h": 0.4},
		{"x": 3.15, "y":  0.22, "h": 0.08, "w": 0.32, "top_bevel": 0.65, "bot_bevel": 0.9, "chine_h": 0.4},
		{"x": 4.45, "y": -0.10, "h": 0.06, "w": 0.16, "top_bevel": 0.65, "bot_bevel": 0.9, "chine_h": 0.4},
	], Vector3.ZERO, p.accent_mat, Vector3.ZERO, true)

	# Sculpted ventral armored keel
	add_lofted_body("VentralKeel", [
		{"x": -2.85, "y": -0.68, "h": 0.34, "w": 0.95, "top_bevel": 0.9, "bot_bevel": 0.38, "chine_h": 0.35},
		{"x":  0.10, "y": -0.78, "h": 0.40, "w": 1.05, "top_bevel": 0.9, "bot_bevel": 0.35, "chine_h": 0.35},
		{"x":  2.45, "y": -0.58, "h": 0.28, "w": 0.64, "top_bevel": 0.9, "bot_bevel": 0.36, "chine_h": 0.35},
	], Vector3.ZERO, p.dark_frame_mat, Vector3.ZERO, true)

	# Curved side air-intake nacelles
	for side in [-1.0, 1.0]:
		var s := "R" if side > 0.0 else "L"
		add_lofted_body("Intake_" + s, [
			{"x": -2.10, "y": -0.06, "h": 0.56, "w": 0.48, "top_bevel": 0.48, "bot_bevel": 0.48, "chine_h": 0.35},
			{"x":  0.30, "y": -0.08, "h": 0.72, "w": 0.64, "top_bevel": 0.46, "bot_bevel": 0.46, "chine_h": 0.35},
			{"x":  1.55, "y": -0.10, "h": 0.54, "w": 0.52, "top_bevel": 0.55, "bot_bevel": 0.55, "chine_h": 0.40},
		], Vector3(0.0, 0.0, side * 1.15), p.secondary_mat, Vector3.ZERO, true)
		# Dark recessed intake mouth
		add_lofted_body("IntakeMouth_" + s, [
			{"x": 1.48, "y": -0.10, "h": 0.42, "w": 0.38, "top_bevel": 0.55, "bot_bevel": 0.55, "chine_h": 0.45},
			{"x": 1.66, "y": -0.10, "h": 0.36, "w": 0.32, "top_bevel": 0.55, "bot_bevel": 0.55, "chine_h": 0.45},
		], Vector3(0.0, 0.0, side * 1.16), p.dark_frame_mat, Vector3.ZERO, false)
		# Sleek intake accent flash
		add_lofted_body("IntakeFlash_" + s, [
			{"x": -1.35, "y": 0.24, "h": 0.11, "w": 0.14, "top_bevel": 0.5, "bot_bevel": 0.8, "chine_h": 0.4},
			{"x":  1.15, "y": 0.20, "h": 0.11, "w": 0.14, "top_bevel": 0.5, "bot_bevel": 0.8, "chine_h": 0.4},
		], Vector3(0.0, 0.0, side * 1.42), p.accent_mat, Vector3.ZERO, true)

	# Dorsal shoulder armor plates flanking the cockpit (layered top-deck detail).
	for side in [-1.0, 1.0]:
		var s := "R" if side > 0.0 else "L"
		add_lofted_body("ShoulderPlate_" + s, [
			{"x": -2.95, "y": 0.40, "h": 0.34, "w": 0.60, "top_bevel": 0.58, "bot_bevel": 0.85, "chine_h": 0.42},
			{"x": -1.05, "y": 0.50, "h": 0.42, "w": 0.76, "top_bevel": 0.56, "bot_bevel": 0.85, "chine_h": 0.42},
			{"x":  0.55, "y": 0.42, "h": 0.32, "w": 0.56, "top_bevel": 0.56, "bot_bevel": 0.85, "chine_h": 0.42},
			{"x":  1.35, "y": 0.26, "h": 0.18, "w": 0.30, "top_bevel": 0.58, "bot_bevel": 0.85, "chine_h": 0.42},
		], Vector3(0.0, 0.0, side * 0.94), p.secondary_mat, Vector3.ZERO, true)
		# Thin accent strip along the shoulder crest.
		add_lofted_body("ShoulderStripe_" + s, [
			{"x": -2.65, "y": 0.66, "h": 0.09, "w": 0.16, "top_bevel": 0.6, "bot_bevel": 0.9, "chine_h": 0.42},
			{"x": -0.85, "y": 0.78, "h": 0.10, "w": 0.20, "top_bevel": 0.6, "bot_bevel": 0.9, "chine_h": 0.42},
			{"x":  0.35, "y": 0.64, "h": 0.09, "w": 0.14, "top_bevel": 0.6, "bot_bevel": 0.9, "chine_h": 0.42},
		], Vector3(0.0, 0.0, side * 1.20), p.accent_mat, Vector3.ZERO, true)
		# Forward nose cheek armor plates hugging the fuselage taper.
		add_lofted_body("NoseCheek_" + s, [
			{"x": 1.55, "y": 0.50, "h": 0.16, "w": 0.26, "top_bevel": 0.55, "bot_bevel": 0.85, "chine_h": 0.42},
			{"x": 2.85, "y": 0.26, "h": 0.15, "w": 0.24, "top_bevel": 0.55, "bot_bevel": 0.85, "chine_h": 0.42},
			{"x": 4.05, "y": 0.00, "h": 0.12, "w": 0.16, "top_bevel": 0.55, "bot_bevel": 0.85, "chine_h": 0.42},
		], Vector3(0.0, 0.0, side * 0.62), p.secondary_mat, Vector3.ZERO, true)

	# Twin canted swept stabilizer fins (read as an aggressive V-tail from above).
	for side in [-1.0, 1.0]:
		var s := "R" if side > 0.0 else "L"
		add_airfoil_fin("TailFin_" + s, 1.70, 0.50, 1.15, -0.72, 0.15, 0.06, Vector3(-2.55, 0.55, side * 0.72), p.primary_mat, Vector3(side * -24.0, 0.0, 0.0))
		add_airfoil_fin("TailFinTip_" + s, 0.58, 0.34, 0.24, -0.15, 0.07, 0.05, Vector3(-3.16, 0.55 + 1.02, side * (0.72 + 0.46)), p.accent_mat, Vector3(side * -24.0, 0.0, 0.0))

	hardpoints = {
		"cockpit": Vector3(0.68, 0.64, 0.0),
		"wings": Vector3(-0.65, -0.04, 1.05),
		"engine": Vector3(-3.7, 0.0, 0.0),
		"nose_weapon": Vector3(2.95, -0.58, 0.0),
	}


func _build_vanguard(p: ShipPalette) -> void:
	# Broad sculpted twin-prong armored starfighter hull
	add_lofted_body("CoreHull", [
		{"x": -3.85, "y":  0.00, "h": 1.48, "w": 2.15, "top_bevel": 0.58, "bot_bevel": 0.62, "chine_h": 0.36},
		{"x": -2.10, "y":  0.04, "h": 1.82, "w": 2.55, "top_bevel": 0.54, "bot_bevel": 0.58, "chine_h": 0.34},
		{"x":  0.60, "y":  0.02, "h": 1.72, "w": 2.42, "top_bevel": 0.52, "bot_bevel": 0.56, "chine_h": 0.32},
		{"x":  2.45, "y": -0.08, "h": 1.26, "w": 1.92, "top_bevel": 0.50, "bot_bevel": 0.54, "chine_h": 0.30},
		{"x":  3.65, "y": -0.16, "h": 0.72, "w": 1.38, "top_bevel": 0.50, "bot_bevel": 0.54, "chine_h": 0.28},
	], Vector3.ZERO, p.primary_mat, Vector3.ZERO, true)

	# Sculpted twin forward armored prongs
	for side in [-1.0, 1.0]:
		var s := "R" if side > 0.0 else "L"
		add_lofted_body("Prong_" + s, [
			{"x": 1.65, "y": -0.10, "h": 0.88, "w": 0.78, "top_bevel": 0.48, "bot_bevel": 0.52, "chine_h": 0.32},
			{"x": 3.45, "y": -0.14, "h": 0.68, "w": 0.64, "top_bevel": 0.45, "bot_bevel": 0.48, "chine_h": 0.30},
			{"x": 5.05, "y": -0.22, "h": 0.26, "w": 0.30, "top_bevel": 0.40, "bot_bevel": 0.45, "chine_h": 0.25},
		], Vector3(0.0, 0.0, side * 0.84), p.secondary_mat, Vector3.ZERO, true)
		add_lofted_body("ProngStripe_" + s, [
			{"x": 2.40, "y":  0.24, "h": 0.12, "w": 0.34, "top_bevel": 0.6, "bot_bevel": 0.85, "chine_h": 0.4},
			{"x": 4.45, "y": -0.02, "h": 0.09, "w": 0.22, "top_bevel": 0.6, "bot_bevel": 0.85, "chine_h": 0.4},
		], Vector3(0.0, 0.0, side * 0.84), p.accent_mat, Vector3.ZERO, true)

		# Sculpted side armor cheek fairings
		add_lofted_body("Cheek_" + s, [
			{"x": -2.6, "y": 0.0, "h": 0.82, "w": 0.42, "top_bevel": 0.45, "bot_bevel": 0.45, "chine_h": 0.35},
			{"x":  0.8, "y": 0.0, "h": 0.94, "w": 0.48, "top_bevel": 0.45, "bot_bevel": 0.45, "chine_h": 0.35},
			{"x":  2.1, "y": 0.0, "h": 0.54, "w": 0.30, "top_bevel": 0.45, "bot_bevel": 0.45, "chine_h": 0.35},
		], Vector3(0.0, 0.0, side * 1.3), p.dark_frame_mat, Vector3.ZERO, true)

		# Twin canted airfoil tail stabilizers
		add_airfoil_fin("TwinFin_" + s, 1.9, 0.68, 1.22, -0.68, 0.2, 0.07, Vector3(-2.55, 0.72, side * 0.82), p.primary_mat, Vector3(side * 16.0, 0.0, 0.0))

	# Dorsal spine bridge
	add_lofted_body("DorsalDeck", [
		{"x": -3.55, "y": 0.85, "h": 0.38, "w": 1.15, "top_bevel": 0.55, "bot_bevel": 0.9, "chine_h": 0.35},
		{"x": -0.60, "y": 0.96, "h": 0.44, "w": 1.32, "top_bevel": 0.55, "bot_bevel": 0.9, "chine_h": 0.35},
	], Vector3.ZERO, p.secondary_mat, Vector3.ZERO, true)

	hardpoints = {
		"cockpit": Vector3(0.55, 0.84, 0.0),
		"wings": Vector3(-0.65, -0.04, 1.36),
		"engine": Vector3(-3.82, 0.0, 0.0),
		"nose_weapon": Vector3(3.2, -0.26, 0.0),
	}


func _build_dart(p: ShipPalette) -> void:
	# Razor-sleek needle speedster fuselage
	add_lofted_body("DartBody", [
		{"x": -3.95, "y":  0.00, "h": 0.92, "w": 1.24, "top_bevel": 0.42, "bot_bevel": 0.48, "chine_h": 0.30},
		{"x": -1.80, "y":  0.03, "h": 1.18, "w": 1.56, "top_bevel": 0.38, "bot_bevel": 0.46, "chine_h": 0.28},
		{"x":  0.70, "y":  0.02, "h": 1.08, "w": 1.38, "top_bevel": 0.36, "bot_bevel": 0.44, "chine_h": 0.26},
		{"x":  2.95, "y": -0.08, "h": 0.62, "w": 0.78, "top_bevel": 0.34, "bot_bevel": 0.42, "chine_h": 0.25},
		{"x":  4.95, "y": -0.20, "h": 0.22, "w": 0.26, "top_bevel": 0.34, "bot_bevel": 0.40, "chine_h": 0.24},
	], Vector3.ZERO, p.primary_mat, Vector3.ZERO, true)

	# Sharp needle tip
	add_lathe_body("NeedleSpike", [
		Vector2(0.00, 0.12),
		Vector2(0.55, 0.07),
		Vector2(1.20, 0.012),
	], Vector3(4.9, -0.20, 0.0), p.accent_mat, 14)

	# Swept side strakes (blended aerodynamic chines)
	for side in [-1.0, 1.0]:
		var s := "R" if side > 0.0 else "L"
		add_airfoil_wing("ChineStrake_" + s, side, 4.4, 1.2, 0.48, -0.9, -0.06, 0.24, 0.08, Vector3(0.15, -0.1, side * 0.66), p.accent_mat, 0.08)

	# High-speed swept blade tail fin
	add_airfoil_fin("BladeFin", 2.35, 0.52, 1.35, -1.05, 0.16, 0.05, Vector3(-2.45, 0.52, 0.0), p.secondary_mat)

	hardpoints = {
		"cockpit": Vector3(0.55, 0.48, 0.0),
		"wings": Vector3(-0.85, -0.04, 0.78),
		"engine": Vector3(-3.9, 0.0, 0.0),
		"nose_weapon": Vector3(3.4, -0.42, 0.0),
	}
