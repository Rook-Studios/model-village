class_name UIScaler
extends Control


# ---------------------------------------------------------------------------
# Scaling
# ---------------------------------------------------------------------------

@export_category("UI Scaling")

## Resolution that the UI was originally designed for.
@export var reference_resolution: Vector2 = Vector2(
	1920.0,
	1080.0
)


# ---------------------------------------------------------------------------
# Startup
# ---------------------------------------------------------------------------

func _ready() -> void:
	get_viewport().size_changed.connect(
		_refresh_scale
	)

	_refresh_scale()


func _exit_tree() -> void:
	if get_viewport().size_changed.is_connected(
		_refresh_scale
	):
		get_viewport().size_changed.disconnect(
			_refresh_scale
		)


# ---------------------------------------------------------------------------
# Scaling
# ---------------------------------------------------------------------------

func _refresh_scale() -> void:
	var viewport_size := Vector2(
		get_viewport_rect().size
	)

	if (
		viewport_size.x <= 0.0
		or viewport_size.y <= 0.0
	):
		return

	if (
		reference_resolution.x <= 0.0
		or reference_resolution.y <= 0.0
	):
		return

	var horizontal_scale := (
		viewport_size.x
		/ reference_resolution.x
	)

	var vertical_scale := (
		viewport_size.y
		/ reference_resolution.y
	)

	# Preserve the UI's aspect ratio.
	var ui_scale := minf(
		horizontal_scale,
		vertical_scale
	)

	scale = Vector2.ONE * ui_scale

	# Keep the reference-sized UI centred if the aspect ratio differs.
	var scaled_size := (
		reference_resolution
		* ui_scale
	)

	position = (
		viewport_size - scaled_size
	) * 0.5

	size = reference_resolution
