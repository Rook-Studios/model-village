class_name ScreenEffects
extends Control


# ---------------------------------------------------------------------------
# Setup
# ---------------------------------------------------------------------------

@export_category("Setup")
@export var game_viewport: SubViewport

@export_category("Pixelation")
@export_range(180, 1080, 1) var light_pixel_height: int = 360
@export_range(180, 1080, 1) var heavy_pixel_height: int = 270

@onready var raw_output: TextureRect = $RawOutput
@onready var crt_overlay: ColorRect = $CRTOverlay


# ---------------------------------------------------------------------------
# Startup
# ---------------------------------------------------------------------------

func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE

	if game_viewport == null:
		push_error("ScreenEffects has no GameViewport assigned.")
		set_process_input(false)
		return

	# PopupMenus inside the GameViewport must stay embedded in it.
	game_viewport.gui_embed_subwindows = true

	var viewport_texture := game_viewport.get_texture()
	raw_output.texture = viewport_texture
	raw_output.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST

	var crt_material := crt_overlay.material as ShaderMaterial
	if crt_material:
		crt_material.set_shader_parameter(&"tex", viewport_texture)

	get_viewport().size_changed.connect(_on_window_size_changed)
	SettingsManager.pixelation_changed.connect(_apply_pixelation)
	SettingsManager.crt_changed.connect(_apply_crt)

	_apply_pixelation(SettingsManager.pixelation_mode)
	_apply_crt(SettingsManager.crt_enabled)


# ---------------------------------------------------------------------------
# Pixelation
# ---------------------------------------------------------------------------

func _apply_pixelation(mode: int) -> void:
	var window_size := get_viewport().get_visible_rect().size
	if window_size.y <= 0.0:
		return

	var target_height := roundi(window_size.y)

	match mode:
		SettingsManager.PixelationMode.LIGHT:
			target_height = light_pixel_height
		SettingsManager.PixelationMode.HEAVY:
			target_height = heavy_pixel_height

	var aspect := window_size.x / window_size.y
	game_viewport.size = Vector2i(
		maxi(roundi(target_height * aspect), 2),
		maxi(target_height, 2)
	)

	_refresh_crt_aspect()


func _on_window_size_changed() -> void:
	_apply_pixelation(SettingsManager.pixelation_mode)


# ---------------------------------------------------------------------------
# CRT
# ---------------------------------------------------------------------------

func _apply_crt(enabled: bool) -> void:
	raw_output.visible = not enabled
	crt_overlay.visible = enabled
	_refresh_crt_aspect()


func _refresh_crt_aspect() -> void:
	if game_viewport.size.x <= 0:
		return

	var crt_material := crt_overlay.material as ShaderMaterial
	if crt_material:
		crt_material.set_shader_parameter(
			&"aspect",
			float(game_viewport.size.y) / float(game_viewport.size.x)
		)


# ---------------------------------------------------------------------------
# Input forwarding
# ---------------------------------------------------------------------------

func _input(event: InputEvent) -> void:
	if game_viewport == null:
		return

	var forwarded := event.duplicate()

	if forwarded is InputEventMouse:
		if size.x <= 0.0 or size.y <= 0.0:
			return

		var mouse := forwarded as InputEventMouse
		mouse.position = Vector2(
			mouse.position.x / size.x * game_viewport.size.x,
			mouse.position.y / size.y * game_viewport.size.y
		)
		mouse.global_position = mouse.position
		game_viewport.notify_mouse_entered()

	game_viewport.push_input(forwarded, true)
