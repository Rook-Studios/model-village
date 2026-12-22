class_name BounceArea3D
extends Area3D


# ---------------------------------------------------------------------------
# Signals
# ---------------------------------------------------------------------------

signal body_bounced(body: Node3D)


# ---------------------------------------------------------------------------
# Bounce
# ---------------------------------------------------------------------------

@export_category("Bounce")

## Target speed applied in the bounce direction.
@export var bounce_velocity: float = 10.0

## Local-space direction of the bounce.
## Vector3.UP gives a normal vertical bounce.
@export var bounce_direction: Vector3 = Vector3.UP

@export var affect_character_bodies: bool = true
@export var affect_rigid_bodies: bool = false

## Restore the player's double jump whenever they bounce.
@export var restore_player_double_jump: bool = true


# ---------------------------------------------------------------------------
# Sound
# ---------------------------------------------------------------------------

@export_category("Sound")

@export var bounce_sound: AudioStream
@export var sound_bus: StringName = &"SFX"
@export var sound_volume_db: float = 0.0

## Random pitch range used each time the bounce sound plays.
@export_range(0.1, 2.0, 0.01)
var min_pitch: float = 0.9

@export_range(0.1, 2.0, 0.01)
var max_pitch: float = 1.1


# ---------------------------------------------------------------------------
# Runtime
# ---------------------------------------------------------------------------

var _audio_player: AudioStreamPlayer3D


# ---------------------------------------------------------------------------
# Startup
# ---------------------------------------------------------------------------

func _ready() -> void:
	body_entered.connect(
		_on_body_entered
	)

	if bounce_sound == null:
		return

	_audio_player = AudioStreamPlayer3D.new()
	_audio_player.stream = bounce_sound
	_audio_player.bus = sound_bus
	_audio_player.volume_db = sound_volume_db

	add_child(_audio_player)


# ---------------------------------------------------------------------------
# Bounce
# ---------------------------------------------------------------------------

func _on_body_entered(
	body: Node3D
) -> void:
	var bounce_vector := _get_bounce_direction()

	if (
		affect_character_bodies
		and body is CharacterBody3D
	):
		_bounce_character(
			body as CharacterBody3D,
			bounce_vector
		)

	elif (
		affect_rigid_bodies
		and body is RigidBody3D
	):
		_bounce_rigid_body(
			body as RigidBody3D,
			bounce_vector
		)

	else:
		return
	

	_restore_player_jump(body)
	_play_bounce_sound()

	body_bounced.emit(body)


func _bounce_character(
	body: CharacterBody3D,
	direction: Vector3
) -> void:
	var current_speed := (
		body.velocity.dot(direction)
	)

	var speed_change := (
		bounce_velocity - current_speed
	)

	if speed_change <= 0.0:
		return

	body.velocity += (
		direction * speed_change
	)


func _bounce_rigid_body(
	body: RigidBody3D,
	direction: Vector3
) -> void:
	var current_speed := (
		body.linear_velocity.dot(direction)
	)

	var speed_change := (
		bounce_velocity - current_speed
	)

	if speed_change <= 0.0:
		return

	var impulse := (
		direction
		* speed_change
		* body.mass
	)

	body.sleeping = false
	body.apply_central_impulse(impulse)


func _restore_player_jump(
	body: Node3D
) -> void:
	if not restore_player_double_jump:
		return

	if body is not PlayerController:
		return

	var player := body as PlayerController

	player.restore_double_jump()


func _get_bounce_direction() -> Vector3:
	if bounce_direction.is_zero_approx():
		return Vector3.UP

	return (
		global_basis.orthonormalized()
		* bounce_direction.normalized()
	)


# ---------------------------------------------------------------------------
# Sound
# ---------------------------------------------------------------------------

func _play_bounce_sound() -> void:
	if _audio_player == null:
		return

	var pitch_low := minf(
		min_pitch,
		max_pitch
	)

	var pitch_high := maxf(
		min_pitch,
		max_pitch
	)

	_audio_player.pitch_scale = randf_range(
		pitch_low,
		pitch_high
	)

	_audio_player.play()
