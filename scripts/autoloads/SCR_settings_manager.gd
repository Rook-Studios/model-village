extends Node


# ---------------------------------------------------------------------------
# Signals
# ---------------------------------------------------------------------------

signal volume_changed(
	bus_name: StringName,
	value: float
)

signal max_fps_changed(value: int)
signal vsync_changed(enabled: bool)
signal pixelation_changed(mode: PixelationMode)
signal crt_changed(enabled: bool)


# ---------------------------------------------------------------------------
# Audio buses
# ---------------------------------------------------------------------------

const MASTER_BUS: StringName = &"Master"
const MUSIC_BUS: StringName = &"Music"
const SFX_BUS: StringName = &"SFX"


# ---------------------------------------------------------------------------
# Volume settings
# ---------------------------------------------------------------------------

var master_volume: float = 50.0
var music_volume: float = 50.0
var sfx_volume: float = 50.0

# ---------------------------------------------------------------------------
# Display
# ---------------------------------------------------------------------------

enum PixelationMode {
	OFF,
	LIGHT,
	HEAVY,
}

var max_fps: int = 50
var vsync_enabled: bool = true

var pixelation_mode: PixelationMode = PixelationMode.HEAVY
var crt_enabled: bool = true

# ---------------------------------------------------------------------------
# Camera
# ---------------------------------------------------------------------------

signal invert_x_changed(enabled: bool)
signal invert_y_changed(enabled: bool)
signal camera_sensitivity_changed(value: float)

const CAMERA_SENSITIVITY_MIN: float = 0.25
const CAMERA_SENSITIVITY_MAX: float = 2.0
const CAMERA_SENSITIVITY_STEP: float = 0.05
const CAMERA_SENSITIVITY_DEFAULT: float = 1.0

var invert_x: bool = false
var invert_y: bool = false
var camera_sensitivity: float = CAMERA_SENSITIVITY_DEFAULT


func set_invert_x(enabled: bool) -> void:
	invert_x = enabled
	invert_x_changed.emit(invert_x)


func set_invert_y(enabled: bool) -> void:
	invert_y = enabled
	invert_y_changed.emit(invert_y)


func set_camera_sensitivity(value: float) -> void:
	camera_sensitivity = clampf(
		value,
		CAMERA_SENSITIVITY_MIN,
		CAMERA_SENSITIVITY_MAX
	)
	camera_sensitivity_changed.emit(camera_sensitivity)

# ---------------------------------------------------------------------------
# Other / Accessibility
# ---------------------------------------------------------------------------

signal text_speed_changed(value: float)
signal dialogue_sounds_changed(enabled: bool)

const TEXT_SPEED_MIN: float = 0.5
const TEXT_SPEED_MAX: float = 1.5
const TEXT_SPEED_STEP: float = 0.25
const TEXT_SPEED_DEFAULT: float = 1.0

# Dialogue Manager's built-in default is 0.02.
# 0.025 makes our midpoint/default just slightly slower.
const DIALOGUE_SECONDS_PER_STEP: float = 0.025

var text_speed: float = TEXT_SPEED_DEFAULT
var dialogue_sounds_enabled: bool = true


func set_text_speed(value: float) -> void:
	text_speed = clampf(value, TEXT_SPEED_MIN, TEXT_SPEED_MAX)
	text_speed_changed.emit(text_speed)


func set_dialogue_sounds_enabled(enabled: bool) -> void:
	dialogue_sounds_enabled = enabled
	dialogue_sounds_changed.emit(dialogue_sounds_enabled)


func get_dialogue_seconds_per_step() -> float:
	return DIALOGUE_SECONDS_PER_STEP / text_speed


# ---------------------------------------------------------------------------
# Setup
# ---------------------------------------------------------------------------

func _ready() -> void:
	_apply_all_volumes()
	_apply_display_settings()

# ---------------------------------------------------------------------------
# Volume
# ---------------------------------------------------------------------------

func set_master_volume(value: float) -> void:
	master_volume = clampf(
		value,
		0.0,
		100.0
	)

	_set_bus_volume(
		MASTER_BUS,
		master_volume
	)


func set_music_volume(value: float) -> void:
	music_volume = clampf(
		value,
		0.0,
		100.0
	)

	_set_bus_volume(
		MUSIC_BUS,
		music_volume
	)


func set_sfx_volume(value: float) -> void:
	sfx_volume = clampf(
		value,
		0.0,
		100.0
	)

	_set_bus_volume(
		SFX_BUS,
		sfx_volume
	)


func _apply_all_volumes() -> void:
	_set_bus_volume(
		MASTER_BUS,
		master_volume
	)

	_set_bus_volume(
		MUSIC_BUS,
		music_volume
	)

	_set_bus_volume(
		SFX_BUS,
		sfx_volume
	)


func _set_bus_volume(
	bus_name: StringName,
	value: float
) -> void:
	var bus_index := AudioServer.get_bus_index(
		bus_name
	)

	if bus_index == -1:
		push_warning(
			"Audio bus not found: %s"
			% bus_name
		)
		return

	AudioServer.set_bus_volume_linear(
		bus_index,
		value / 100.0
	)

	volume_changed.emit(
		bus_name,
		value
	)

# ---------------------------------------------------------------------------
# Display settings
# ---------------------------------------------------------------------------

func set_max_fps(value: int) -> void:
	max_fps = value

	Engine.max_fps = max_fps

	max_fps_changed.emit(
		max_fps
	)


func set_vsync_enabled(enabled: bool) -> void:
	vsync_enabled = enabled

	if vsync_enabled:
		DisplayServer.window_set_vsync_mode(
			DisplayServer.VSYNC_ENABLED
		)
	else:
		DisplayServer.window_set_vsync_mode(
			DisplayServer.VSYNC_DISABLED
		)

	vsync_changed.emit(
		vsync_enabled
	)


func set_pixelation_mode(
	mode: PixelationMode
) -> void:
	if pixelation_mode == mode:
		return

	pixelation_mode = mode

	pixelation_changed.emit(
		pixelation_mode
	)


func set_crt_enabled(enabled: bool) -> void:
	if crt_enabled == enabled:
		return

	crt_enabled = enabled

	crt_changed.emit(
		crt_enabled
	)


func _apply_display_settings() -> void:
	Engine.max_fps = max_fps

	if vsync_enabled:
		DisplayServer.window_set_vsync_mode(
			DisplayServer.VSYNC_ENABLED
		)
	else:
		DisplayServer.window_set_vsync_mode(
			DisplayServer.VSYNC_DISABLED
		)


# ---------------------------------------------------------------------------
# Save data
# ---------------------------------------------------------------------------

func get_save_data() -> Dictionary:
	return {
		"master_volume": master_volume,
		"music_volume": music_volume,
		"sfx_volume": sfx_volume,

		"max_fps": max_fps,
		"vsync_enabled": vsync_enabled,
		"pixelation_mode": pixelation_mode,
		"crt_enabled": crt_enabled,

		"invert_x": invert_x,
		"invert_y": invert_y,
		"camera_sensitivity": camera_sensitivity,

		"text_speed": text_speed,
		"dialogue_sounds_enabled": dialogue_sounds_enabled,
	}


func load_save_data(data: Dictionary) -> void:
	if data.is_empty():
		return

	set_master_volume(
		float(data.get("master_volume", master_volume))
	)
	set_music_volume(
		float(data.get("music_volume", music_volume))
	)
	set_sfx_volume(
		float(data.get("sfx_volume", sfx_volume))
	)

	set_max_fps(
		int(data.get("max_fps", max_fps))
	)
	set_vsync_enabled(
		bool(data.get("vsync_enabled", vsync_enabled))
	)
	set_pixelation_mode(
		int(data.get("pixelation_mode", pixelation_mode))
	)
	set_crt_enabled(
		bool(data.get("crt_enabled", crt_enabled))
	)

	set_invert_x(
		bool(data.get("invert_x", invert_x))
	)
	set_invert_y(
		bool(data.get("invert_y", invert_y))
	)
	set_camera_sensitivity(
		float(data.get("camera_sensitivity", camera_sensitivity))
	)

	set_text_speed(
		float(data.get("text_speed", text_speed))
	)
	set_dialogue_sounds_enabled(
		bool(
			data.get(
				"dialogue_sounds_enabled",
				dialogue_sounds_enabled
			)
		)
	)

func reset_to_defaults() -> void:
	set_master_volume(50.0)
	set_music_volume(50.0)
	set_sfx_volume(50.0)

	set_max_fps(60)
	set_vsync_enabled(true)
	set_pixelation_mode(PixelationMode.LIGHT)
	set_crt_enabled(true)

	set_invert_x(false)
	set_invert_y(false)
	set_camera_sensitivity(CAMERA_SENSITIVITY_DEFAULT)

	set_text_speed(TEXT_SPEED_DEFAULT)
	set_dialogue_sounds_enabled(true)
