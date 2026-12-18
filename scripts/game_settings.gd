class_name GameSettings
extends RefCounted

## Persistent video/audio settings shared across scenes and saved to user://.

const SETTINGS_PATH := "user://settings.cfg"

const RESOLUTIONS: Array[Vector2i] = [
	Vector2i(1280, 720),
	Vector2i(1600, 900),
	Vector2i(1920, 1080),
	Vector2i(2560, 1440),
	Vector2i(3840, 2160),
]

const AA_MODES: Array[int] = [
	Viewport.MSAA_DISABLED,
	Viewport.MSAA_2X,
	Viewport.MSAA_4X,
	Viewport.MSAA_8X,
]

const AA_LABELS: Array[String] = [
	"OFF",
	"MSAA 2x",
	"MSAA 4x",
	"MSAA 8x",
]

const DEFAULT_RESOLUTION_INDEX := 0
const DEFAULT_AA_INDEX := 2

static var resolution_index: int = DEFAULT_RESOLUTION_INDEX
static var fullscreen: bool = false
static var aa_index: int = DEFAULT_AA_INDEX
static var master_volume: float = 1.0

static var _loaded: bool = false


static func load_if_needed() -> void:
	if _loaded:
		return
	_loaded = true
	var cfg := ConfigFile.new()
	if cfg.load(SETTINGS_PATH) != OK:
		return
	resolution_index = clampi(
		int(cfg.get_value("video", "resolution_index", resolution_index)),
		0,
		RESOLUTIONS.size() - 1
	)
	fullscreen = bool(cfg.get_value("video", "fullscreen", fullscreen))
	aa_index = clampi(
		int(cfg.get_value("video", "aa_index", aa_index)),
		0,
		AA_MODES.size() - 1
	)
	master_volume = clampf(
		float(cfg.get_value("audio", "master_volume", master_volume)),
		0.0,
		1.0
	)


static func save() -> void:
	var cfg := ConfigFile.new()
	cfg.set_value("video", "resolution_index", resolution_index)
	cfg.set_value("video", "fullscreen", fullscreen)
	cfg.set_value("video", "aa_index", aa_index)
	cfg.set_value("audio", "master_volume", master_volume)
	cfg.save(SETTINGS_PATH)


static func resolution_label(index: int) -> String:
	var res: Vector2i = RESOLUTIONS[clampi(index, 0, RESOLUTIONS.size() - 1)]
	return "%d × %d" % [res.x, res.y]


static func apply_all(viewport: Viewport) -> void:
	load_if_needed()
	apply_audio()
	apply_video(viewport)


static func apply_audio() -> void:
	var bus: int = AudioServer.get_bus_index("Master")
	if bus < 0:
		return
	var v: float = clampf(master_volume, 0.0, 1.0)
	AudioServer.set_bus_mute(bus, v <= 0.001)
	AudioServer.set_bus_volume_db(bus, linear_to_db(maxf(v, 0.001)))


static func apply_video(viewport: Viewport) -> void:
	if viewport == null:
		return
	viewport.msaa_3d = AA_MODES[clampi(aa_index, 0, AA_MODES.size() - 1)]

	if DisplayServer.get_name() == "headless":
		return

	var win: Window = viewport.get_window()
	if win == null:
		return

	if fullscreen:
		if win.mode != Window.MODE_FULLSCREEN:
			win.mode = Window.MODE_FULLSCREEN
		return

	if win.mode != Window.MODE_WINDOWED:
		win.mode = Window.MODE_WINDOWED

	var target: Vector2i = RESOLUTIONS[clampi(resolution_index, 0, RESOLUTIONS.size() - 1)]
	win.size = target
	var screen_idx: int = win.current_screen
	if screen_idx < 0:
		screen_idx = DisplayServer.window_get_current_screen()
	var usable: Rect2i = DisplayServer.screen_get_usable_rect(screen_idx)
	win.position = usable.position + (usable.size - target) / 2
