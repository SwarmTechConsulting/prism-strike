extends Node
## Player settings (autoload "Settings"). Saved to user://settings.cfg, which Godot
## maps to the right per-user folder on Linux, Windows and macOS. Also carries the
## small bits of state that must survive a scene reload (the next hero to play).

signal changed

const PATH := "user://settings.cfg"
const QUALITY_NAMES := ["Low", "Medium", "High", "Ultra"]
const WINDOW_MODES := ["Windowed", "Borderless", "Fullscreen"]
const FPS_CAPS := [0, 60, 120, 144, 240]
const DIFFICULTIES := ["easy", "normal", "hard"]
const CROSSHAIR_COLORS := {
	"White": Color(1, 1, 1, 0.92),
	"Lime": Color("bef264"),
	"Cyan": Color("67e8f9"),
	"Pink": Color("ff7ab6"),
	"Yellow": Color("ffd166"),
}

# controls
var sensitivity := 1.0  # multiplier on the base mouse sensitivity
var scoped_sensitivity := 0.45
var invert_y := false
var fov := 90.0
# audio, 0 to 1
var master_volume := 0.85
var music_volume := 0.55
var sfx_volume := 0.9
var ui_volume := 0.8
# video
var window_mode := 0
var vsync := true
var fps_cap := 0  # index into FPS_CAPS, 0 = unlimited
var quality := 2  # index into QUALITY_NAMES
var render_scale := 1.0
var graphics_detected := false  # true once the first-run preset for this GPU was picked
# atmosphere (scripts/maps/atmosphere.gd)
var time_of_day := 0  # index into Atmosphere.TIME_NAMES, 0 = the map's own look
var weather := 1  # 0 clear, 1 ambient life (petals, motes, traffic), 2 rain on outdoor maps
var volumetric_fog := true  # High and Ultra only
var decals := 2  # bullet marks: 0 off, 1 low, 2 high
# gameplay
var bot_difficulty := "normal"
var damage_numbers := true
var crosshair_color := "White"
var screen_shake := 1.0
# match setup (the menus' map and mode pick)
var map_id := "lumen_terrace"
var mode_id := "tdm"
# privacy: crash reports and anonymous match stats (scripts/telemetry/telemetry.gd)
var telemetry := true

# survives get_tree().reload_current_scene()
var next_hero := ""  # start straight into a match with this hero
var next_screen := ""  # or open the menu on this screen ("select")

var _defaults := {}


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	for key in _keys():
		_defaults[key] = get(key)
	load_settings()
	_detect_graphics()
	apply_window()
	_apply_audio()


func _keys() -> Array[String]:
	return ["sensitivity", "scoped_sensitivity", "invert_y", "fov", "master_volume", "music_volume",
		"sfx_volume", "ui_volume", "window_mode", "vsync", "fps_cap", "quality", "render_scale",
		"graphics_detected", "time_of_day", "weather", "volumetric_fog", "decals", "screen_shake",
		"bot_difficulty", "damage_numbers", "crosshair_color", "map_id", "mode_id", "telemetry"]


func load_settings() -> void:
	var cfg := ConfigFile.new()
	if cfg.load(PATH) != OK:
		return
	for key in _keys():
		var v = cfg.get_value("settings", key, get(key))
		if typeof(v) == typeof(get(key)) or (typeof(v) in [TYPE_INT, TYPE_FLOAT] and typeof(get(key)) in [TYPE_INT, TYPE_FLOAT]):
			set(key, v)
	quality = clampi(quality, 0, QUALITY_NAMES.size() - 1)
	window_mode = clampi(window_mode, 0, WINDOW_MODES.size() - 1)
	fps_cap = clampi(fps_cap, 0, FPS_CAPS.size() - 1)
	time_of_day = clampi(time_of_day, 0, 3)
	weather = clampi(weather, 0, 2)
	decals = clampi(decals, 0, 2)
	if not bot_difficulty in DIFFICULTIES:
		bot_difficulty = "normal"
	if not CROSSHAIR_COLORS.has(crosshair_color):
		crosshair_color = "White"


func save_settings() -> void:
	var cfg := ConfigFile.new()
	for key in _keys():
		cfg.set_value("settings", key, get(key))
	cfg.save(PATH)


## Sets one setting, applies it, saves, and tells listeners.
func set_value(key: String, value) -> void:
	set(key, value)
	if key.ends_with("_volume"):
		_apply_audio()
	elif key in ["window_mode", "vsync", "fps_cap"]:
		apply_window()
	save_settings()
	changed.emit()


func reset_to_defaults() -> void:
	for key in _defaults:
		if key != "graphics_detected":
			set(key, _defaults[key])
	apply_window()
	_apply_audio()
	save_settings()
	changed.emit()


## Graphics card name and kind, for the settings page.
func gpu_summary() -> String:
	if DisplayServer.get_name() == "headless":
		return ""
	var kinds := ["", "integrated", "dedicated", "virtual", "software"]
	var kind: String = kinds[clampi(RenderingServer.get_video_adapter_type(), 0, kinds.size() - 1)]
	var gpu_name := RenderingServer.get_video_adapter_name()
	return gpu_name + (" (%s)" % kind if kind != "" else "")


## True when the game is drawing on the CPU (llvmpipe and the like) because no
## Vulkan driver for the real graphics card was found.
func software_rendering() -> bool:
	return DisplayServer.get_name() != "headless" and RenderingServer.get_video_adapter_type() == RenderingDevice.DEVICE_TYPE_CPU


## The recommended preset for this machine's graphics: High on a dedicated card,
## Medium on integrated laptop graphics, Low with a reduced render scale when the
## game runs on a software renderer or had to fall back to OpenGL.
func recommended_graphics() -> Dictionary:
	var kind := RenderingServer.get_video_adapter_type()
	if software_rendering() or RenderingServer.get_current_rendering_method() == "gl_compatibility":
		return {"quality": 0, "render_scale": 0.75, "volumetric_fog": false}
	if kind == RenderingDevice.DEVICE_TYPE_INTEGRATED_GPU:
		return {"quality": 1, "render_scale": 1.0, "volumetric_fog": false}
	return {"quality": 2, "render_scale": 1.0, "volumetric_fog": true}


## First run (and first run after updating from a version without this): pick the
## preset for this GPU, so laptops don't start on a preset made for gaming cards.
## Only ever lowers what the player had; after that the player's choice stands.
func _detect_graphics() -> void:
	if DisplayServer.get_name() == "headless":
		return
	var rec := recommended_graphics()
	for key in rec:
		_defaults[key] = rec[key]
	if graphics_detected:
		return
	graphics_detected = true
	if rec.quality < quality:
		quality = rec.quality
		render_scale = minf(render_scale, rec.render_scale)
		volumetric_fog = volumetric_fog and rec.volumetric_fog
		print("Graphics: %s, using the %s preset" % [gpu_summary(), QUALITY_NAMES[quality]])
	save_settings()


func crosshair() -> Color:
	return CROSSHAIR_COLORS.get(crosshair_color, Color.WHITE)


# ------------------------------------------------------------------ apply
func apply_window() -> void:
	if DisplayServer.get_name() == "headless":
		return
	match window_mode:
		0:
			DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_WINDOWED)
			DisplayServer.window_set_flag(DisplayServer.WINDOW_FLAG_BORDERLESS, false)
		1:
			# borderless window that covers the screen, the usual "borderless fullscreen"
			DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_FULLSCREEN)
		2:
			DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_EXCLUSIVE_FULLSCREEN)
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_ENABLED if vsync else DisplayServer.VSYNC_DISABLED)
	Engine.max_fps = FPS_CAPS[fps_cap]


func _apply_audio() -> void:
	Audio.ensure_buses()
	_bus_volume("Master", master_volume)
	_bus_volume("Music", music_volume)
	_bus_volume("SFX", sfx_volume)
	_bus_volume("UI", ui_volume)


func _bus_volume(bus: String, v: float) -> void:
	var i := AudioServer.get_bus_index(bus)
	if i < 0:
		return
	AudioServer.set_bus_volume_db(i, linear_to_db(maxf(v, 0.0001)))
	AudioServer.set_bus_mute(i, v <= 0.001)


## Graphics preset for the 3D world. Called by the game after the arena is built
## and again whenever settings change.
func apply_graphics(viewport: Viewport, env: Environment, sun: DirectionalLight3D) -> void:
	var q := quality
	viewport.msaa_3d = [Viewport.MSAA_DISABLED, Viewport.MSAA_2X, Viewport.MSAA_2X, Viewport.MSAA_4X][q]
	viewport.screen_space_aa = Viewport.SCREEN_SPACE_AA_FXAA if q <= 1 else Viewport.SCREEN_SPACE_AA_DISABLED
	viewport.use_taa = false
	viewport.scaling_3d_mode = Viewport.SCALING_3D_MODE_BILINEAR if render_scale >= 0.99 else Viewport.SCALING_3D_MODE_FSR
	viewport.scaling_3d_scale = render_scale
	if env:
		env.ssao_enabled = q >= 2
		env.ssr_enabled = q >= 3
		env.ssil_enabled = q >= 3
		env.glow_enabled = q >= 1
		env.sdfgi_enabled = false
		env.volumetric_fog_enabled = false
	if sun:
		sun.shadow_enabled = q >= 1
		sun.directional_shadow_max_distance = [60.0, 100.0, 150.0, 200.0][q]
		sun.directional_shadow_mode = [DirectionalLight3D.SHADOW_ORTHOGONAL, DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS, DirectionalLight3D.SHADOW_PARALLEL_4_SPLITS, DirectionalLight3D.SHADOW_PARALLEL_4_SPLITS][q]
	RenderingServer.directional_shadow_atlas_set_size([1024, 2048, 4096, 8192][q], q >= 2)
	RenderingServer.directional_soft_shadow_filter_set_quality([
		RenderingServer.SHADOW_QUALITY_HARD, RenderingServer.SHADOW_QUALITY_SOFT_LOW,
		RenderingServer.SHADOW_QUALITY_SOFT_MEDIUM, RenderingServer.SHADOW_QUALITY_SOFT_HIGH][q])
