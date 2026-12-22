class_name DebugOverlay
extends PanelContainer


# ---------------------------------------------------------------------------
# Display settings
# ---------------------------------------------------------------------------

@export_category("Debug Display")

## Whether the overlay begins visible when gameplay starts.
@export var visible_on_start: bool = true

## Reduces unnecessary text updates while keeping the display responsive.
@export_range(0.05, 1.0, 0.05)
var refresh_interval: float = 0.25


# ---------------------------------------------------------------------------
# Debug references
# ---------------------------------------------------------------------------

@export_category("Debug References")

@export var player: PlayerController


# ---------------------------------------------------------------------------
# Node references
# ---------------------------------------------------------------------------

@onready var fps_label: Label = (
	$MarginContainer/VBoxContainer/FPSLabel
)

@onready var draw_calls_label: Label = (
	$MarginContainer/VBoxContainer/DrawCallsLabel
)

@onready var map_label: Label = (
	$MarginContainer/VBoxContainer/MapLabel
)

@onready var entry_label: Label = (
	$MarginContainer/VBoxContainer/EntryLabel
)

@onready var position_label: Label = (
	$MarginContainer/VBoxContainer/PositionLabel
)

@onready var interaction_label: Label = (
	$MarginContainer/VBoxContainer/InteractionLabel
)

@onready var controller_status_label: Label = (
	$MarginContainer/VBoxContainer/ControllerStatusLabel
)

@onready var controller_name_label: Label = (
	$MarginContainer/VBoxContainer/ControllerNameLabel
)


# ---------------------------------------------------------------------------
# Runtime state
# ---------------------------------------------------------------------------

var _refresh_timer: float = 0.0


# ---------------------------------------------------------------------------
# Startup
# ---------------------------------------------------------------------------

func _ready() -> void:
	visible = visible_on_start
	mouse_filter = Control.MOUSE_FILTER_IGNORE

	if not Input.joy_connection_changed.is_connected(
		_on_joy_connection_changed
	):
		Input.joy_connection_changed.connect(
			_on_joy_connection_changed
		)

	_refresh_display()


func _exit_tree() -> void:
	if Input.joy_connection_changed.is_connected(
		_on_joy_connection_changed
	):
		Input.joy_connection_changed.disconnect(
			_on_joy_connection_changed
		)


# ---------------------------------------------------------------------------
# Updating
# ---------------------------------------------------------------------------

func _process(delta: float) -> void:
	_refresh_timer -= delta

	if _refresh_timer > 0.0:
		return

	_refresh_timer = refresh_interval
	_refresh_display()


func _refresh_display() -> void:
	_refresh_fps()
	_refresh_performance()
	_refresh_game_state()
	_refresh_player_state()
	_refresh_controller_status()


# ---------------------------------------------------------------------------
# Performance
# ---------------------------------------------------------------------------

func _refresh_fps() -> void:
	var current_fps := roundi(
		Engine.get_frames_per_second()
	)

	fps_label.text = (
		"FPS: %d"
		% current_fps
	)


func _refresh_performance() -> void:
	var draw_calls := int(
		Performance.get_monitor(
			Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME
		)
	)

	draw_calls_label.text = (
		"Draw Calls: %d"
		% draw_calls
	)


# ---------------------------------------------------------------------------
# Game state
# ---------------------------------------------------------------------------

func _refresh_game_state() -> void:
	map_label.text = (
		"Map: %s"
		% String(GameState.current_map_id)
	)

	entry_label.text = (
		"Entry: %s"
		% String(GameState.current_entry_id)
	)


# ---------------------------------------------------------------------------
# Player state
# ---------------------------------------------------------------------------

func _refresh_player_state() -> void:
	if not is_instance_valid(player):
		position_label.text = (
			"Position: —"
		)

		interaction_label.text = (
			"Interaction: —"
		)

		return

	var position := player.global_position

	position_label.text = (
		"Position: (%.1f, %.1f, %.1f)"
		% [
			position.x,
			position.y,
			position.z,
		]
	)

	var interactable := (
		player.get_current_interactable()
	)

	if is_instance_valid(interactable):
		interaction_label.text = (
			"Interaction: %s"
			% interactable.name
		)
	else:
		interaction_label.text = (
			"Interaction: —"
		)


# ---------------------------------------------------------------------------
# Controller state
# ---------------------------------------------------------------------------

func _refresh_controller_status() -> void:
	var connected_devices := (
		Input.get_connected_joypads()
	)

	if connected_devices.is_empty():
		controller_status_label.text = (
			"Controller: Not connected"
		)

		controller_name_label.text = (
			"Device: —"
		)

		return

	var primary_device_id: int = (
		connected_devices[0]
	)

	var controller_name := (
		Input.get_joy_name(
			primary_device_id
		)
	)

	controller_status_label.text = (
		"Controller: Connected"
	)

	if controller_name.is_empty():
		controller_name = (
			"Unknown controller"
		)

	controller_name_label.text = (
		"Device: %s"
		% controller_name
	)


# ---------------------------------------------------------------------------
# Controller connection changes
# ---------------------------------------------------------------------------

func _on_joy_connection_changed(
	device_id: int,
	connected: bool
) -> void:
	if connected:
		print(
			"Controller connected: ",
			Input.get_joy_name(device_id),
			" | Device ID: ",
			device_id
		)
	else:
		print(
			"Controller disconnected. Device ID: ",
			device_id
		)

	_refresh_display()


# ---------------------------------------------------------------------------
# Visibility
# ---------------------------------------------------------------------------

func _unhandled_input(
	event: InputEvent
) -> void:
	if not event.is_action_pressed(
		"toggle_debug_overlay"
	):
		return

	visible = not visible

	get_viewport().set_input_as_handled()
