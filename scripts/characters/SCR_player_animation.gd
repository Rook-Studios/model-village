
extends Node3D


# ---------------------------------------------------------------------------
# References
# ---------------------------------------------------------------------------

@export var player: CharacterBody3D
@export var animation_tree: AnimationTree


# ---------------------------------------------------------------------------
# Settings
# ---------------------------------------------------------------------------

@export_category("Movement")
@export var move_threshold: float = 0.1

@export_category("Idle")
@export var idle_delay: float = 5.0


# ---------------------------------------------------------------------------
# Constants
# ---------------------------------------------------------------------------

const AIRBORNE_GRACE_TIME: float = 0.1
const ANIMATION_END_MARGIN: float = 0.02


# ---------------------------------------------------------------------------
# Runtime state
# ---------------------------------------------------------------------------

var playback: AnimationNodeStateMachinePlayback

var idle_time: float = 0.0
var jump_active: bool = false
var airborne_time: float = 0.0

var _whack_active: bool = false


# ---------------------------------------------------------------------------
# Startup
# ---------------------------------------------------------------------------

func _ready() -> void:
	if player == null:
		push_error("PlayerAnimation has no Player assigned.")
		return

	if animation_tree == null:
		push_error("PlayerAnimation has no AnimationTree assigned.")
		return

	playback = animation_tree.get(
		"parameters/playback"
	) as AnimationNodeStateMachinePlayback

	if playback == null:
		push_error("AnimationTree has no StateMachine playback.")
		return

	animation_tree.active = true
	playback.start(&"ANIM_stand")

	player.jumped.connect(_on_player_jumped)
	player.double_jumped.connect(_on_player_jumped)
	player.landed.connect(_on_player_landed)


# ---------------------------------------------------------------------------
# Player movement signals
# ---------------------------------------------------------------------------

func _on_player_jumped() -> void:
	# Jumping interrupts the whack animation.
	_whack_active = false

	jump_active = true
	airborne_time = 0.0
	idle_time = 0.0

	_travel(&"ANIM_jump")


func _on_player_landed() -> void:
	jump_active = false
	airborne_time = 0.0


# ---------------------------------------------------------------------------
# Main animation update
# ---------------------------------------------------------------------------

func _physics_process(delta: float) -> void:
	if playback == null:
		return

	# --------------------------------------------------
	# Whack
	# --------------------------------------------------

	if _whack_active:
		if _has_state_reached_end(&"ANIM_whack"):
			_whack_active = false
			idle_time = 0.0
		else:
			return

	# --------------------------------------------------
	# Movement information
	# --------------------------------------------------

	var horizontal_speed := Vector2(
		player.velocity.x,
		player.velocity.z
	).length()

	var wants_to_move: bool = (
		player.has_movement_input()
	)

	# --------------------------------------------------
	# Airborne
	# --------------------------------------------------

	if not player.is_on_floor():
		airborne_time += delta

		if jump_active:
			idle_time = 0.0

			if player.velocity.y > 0.0:
				_travel(&"ANIM_jump")
			else:
				_travel(&"ANIM_fall")

			return

		if airborne_time >= AIRBORNE_GRACE_TIME:
			idle_time = 0.0
			_travel(&"ANIM_fall")

		# Preserve the current animation during
		# the airborne grace period.
		return

	airborne_time = 0.0

	# --------------------------------------------------
	# Ground movement
	# --------------------------------------------------

	if (
		wants_to_move
		or horizontal_speed > move_threshold
	):
		idle_time = 0.0
		_travel(&"ANIM_walk")
		return

	# --------------------------------------------------
	# Idle / standing
	# --------------------------------------------------

	# Allow the idle animation to play once,
	# then return to the standing animation.
	if playback.get_current_node() == &"ANIM_idle":
		if _has_state_reached_end(&"ANIM_idle"):
			idle_time = 0.0
			_travel(&"ANIM_stand")

		return

	# Count how long Kit has remained stationary.
	idle_time += delta

	if idle_time >= idle_delay:
		idle_time = 0.0
		_travel(&"ANIM_idle")
	else:
		_travel(&"ANIM_stand")


# ---------------------------------------------------------------------------
# Animation state helpers
# ---------------------------------------------------------------------------

func _travel(state: StringName) -> void:
	if playback == null:
		return

	if playback.get_current_node() == state:
		return

	playback.travel(state)


func _has_state_reached_end(
	state: StringName
) -> bool:
	if playback.get_current_node() != state:
		return false

	var animation_length: float = (
		playback.get_current_length()
	)

	if animation_length <= 0.0:
		return false

	var animation_position: float = (
		playback.get_current_play_position()
	)

	return (
		animation_position
		>= animation_length - ANIMATION_END_MARGIN
	)


# ---------------------------------------------------------------------------
# Whack animation
# ---------------------------------------------------------------------------

func play_whack() -> void:
	if playback == null:
		return

	if _whack_active:
		return

	_whack_active = true
	idle_time = 0.0

	_travel(&"ANIM_whack")
