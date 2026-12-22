class_name MovingCar
extends PathFollow3D


# ---------------------------------------------------------------------------
# Movement
# ---------------------------------------------------------------------------

@export_category("Movement")

@export var drive_speed: float = 5.0
@export var acceleration: float = 2.5
@export var braking: float = 6.0
@export var start_progress: float = 0.0


# ---------------------------------------------------------------------------
# Setup
# ---------------------------------------------------------------------------

@export_category("Setup")

@export var stop_sensor: Area3D
@export var horn_player: AudioStreamPlayer3D


# ---------------------------------------------------------------------------
# Runtime state
# ---------------------------------------------------------------------------

var _current_speed: float = 0.0
var _player_blocking: bool = false


# ---------------------------------------------------------------------------
# Startup
# ---------------------------------------------------------------------------

func _ready() -> void:
	progress = start_progress
	_current_speed = drive_speed

	if stop_sensor == null:
		push_warning(
			"MovingCar has no StopSensor assigned."
		)
		return

	stop_sensor.body_entered.connect(
		_on_stop_sensor_body_entered
	)

	stop_sensor.body_exited.connect(
		_on_stop_sensor_body_exited
	)


# ---------------------------------------------------------------------------
# Movement
# ---------------------------------------------------------------------------

func _physics_process(delta: float) -> void:
	var target_speed := drive_speed
	var speed_change := acceleration

	if _player_blocking:
		target_speed = 0.0
		speed_change = braking

	_current_speed = move_toward(
		_current_speed,
		target_speed,
		speed_change * delta
	)

	progress += _current_speed * delta


# ---------------------------------------------------------------------------
# Pedestrian detection
# ---------------------------------------------------------------------------

func _on_stop_sensor_body_entered(
	body: Node3D
) -> void:
	if body is not PlayerController:
		return

	_player_blocking = true

	if horn_player != null:
		horn_player.play()


func _on_stop_sensor_body_exited(
	body: Node3D
) -> void:
	if body is not PlayerController:
		return

	_player_blocking = false
