
class_name IntroCutscene
extends Node3D


# ---------------------------------------------------------------------------
# Signals
# ---------------------------------------------------------------------------

signal intro_dialogue_finished
signal train_departure_finished


# ---------------------------------------------------------------------------
# Animation names
# ---------------------------------------------------------------------------

const CAMERA_INTRO_ANIMATION: StringName = &"ANIM_intro_camera"
const TRAIN_ARRIVAL_ANIMATION: StringName = &"ANIM_train_arrive"
const TRAIN_DEPARTURE_ANIMATION: StringName = &"ANIM_train_depart"


# ---------------------------------------------------------------------------
# Dialogue settings
# ---------------------------------------------------------------------------

@export_category("Intro Dialogue")

@export var intro_dialogue: DialogueResource
@export var intro_dialogue_start_title: String = "start"
@export var dialogue_balloon_scene: PackedScene


# ---------------------------------------------------------------------------
# UI settings
# ---------------------------------------------------------------------------

@export_category("Cutscene UI")

## Hide the player's money display until the intro finishes.
@export var hide_money_display_during_intro: bool = true

# ---------------------------------------------------------------------------
# Music settings
# ---------------------------------------------------------------------------

@export_category("Music")

## Delay this map's music until the introduction has finished.
@export var delay_map_music_until_intro_end: bool = true

# ---------------------------------------------------------------------------
# References
# ---------------------------------------------------------------------------

var player: PlayerController
var gameplay_camera: Camera3D

var _intro_prepared: bool = false
var _train_departure_started: bool = false
var _train_departure_finished: bool = false

var _skip_requested: bool = false
var _active_intro_balloon: Node = null

@onready var cutscene_camera: Camera3D = $CutsceneCamera
@onready var animation_player: AnimationPlayer = $AnimationPlayer

@onready var train_animation_player: AnimationPlayer = (
	$TrainAnimationPlayer
)


# ---------------------------------------------------------------------------
# Setup
# ---------------------------------------------------------------------------

func setup(player_reference: PlayerController) -> void:
	player = player_reference



func _ready() -> void:
	train_animation_player.animation_finished.connect(
		_on_train_animation_finished
	)


# ---------------------------------------------------------------------------
# Prepare intro
# ---------------------------------------------------------------------------

func prepare_intro_test() -> bool:
	_intro_prepared = false
	_skip_requested = false
	_active_intro_balloon = null

	_train_departure_started = false
	_train_departure_finished = false

	if not is_instance_valid(player):
		push_error("IntroCutscene has no Player assigned.")
		return false

	gameplay_camera = (
		player.get_node_or_null(
			"CameraYaw/CameraPitch/SpringArm3D/Camera3D"
		) as Camera3D
	)

	if gameplay_camera == null:
		push_error("IntroCutscene could not find gameplay camera.")
		return false

	if not animation_player.has_animation(
		CAMERA_INTRO_ANIMATION
	):
		push_error("Intro camera animation was not found.")
		return false

	if not train_animation_player.has_animation(
		TRAIN_ARRIVAL_ANIMATION
	):
		push_error("Train arrival animation was not found.")
		return false

	# Hide Kit while the cinematic is playing.
	# Main has already placed Kit at the map entry point.
	player.hide()

	# Prepare camera at its first keyframe.
	animation_player.play(CAMERA_INTRO_ANIMATION)
	animation_player.seek(0.0, true)
	animation_player.pause()

	# Prepare train at its first keyframe.
	train_animation_player.play(TRAIN_ARRIVAL_ANIMATION)
	train_animation_player.seek(0.0, true)
	train_animation_player.pause()

	# Activate the cutscene camera before fading in.
	cutscene_camera.make_current()

	_intro_prepared = true

	return true


# ---------------------------------------------------------------------------
# Play intro
# ---------------------------------------------------------------------------


# ---------------------------------------------------------------------------
# Play intro
# ---------------------------------------------------------------------------

func play_intro_test() -> void:
	if not _intro_prepared:
		return

	# Start the prepared camera and train animations.
	animation_player.play(CAMERA_INTRO_ANIMATION)
	train_animation_player.play(TRAIN_ARRIVAL_ANIMATION)

	# Wait for the train to arrive, allowing a developer skip.
	while (
		train_animation_player.is_playing()
		and not _skip_requested
	):
		await get_tree().process_frame

	if _skip_requested:
		return

	# Stop the cinematic camera if it is still playing.
	if animation_player.is_playing():
		animation_player.stop(true)

	# Reveal Kit and restore his gameplay camera.
	if is_instance_valid(player):
		player.show()

	if is_instance_valid(gameplay_camera):
		gameplay_camera.make_current()

	# Play Kit's introductory dialogue.
	# This also handles train departure through mutations.
	await _play_intro_dialogue()

	if _skip_requested:
		return

	_intro_prepared = false


# ---------------------------------------------------------------------------
# Developer skip
# ---------------------------------------------------------------------------

func skip_intro_for_debug() -> void:
	if not _intro_prepared:
		return

	if _skip_requested:
		return

	_skip_requested = true

	# Stop the cinematic animations.
	animation_player.stop(true)
	train_animation_player.stop(true)

	# Move the train to the end of its departure animation.
	# Applying only property tracks prevents audio and
	# method tracks from being triggered during the skip.
	if train_animation_player.has_animation(
		TRAIN_DEPARTURE_ANIMATION
	):
		var departure_animation: Animation = (
			train_animation_player.get_animation(
				TRAIN_DEPARTURE_ANIMATION
			)
		)

		train_animation_player.play(
			TRAIN_DEPARTURE_ANIMATION
		)

		train_animation_player.seek(
			departure_animation.length,
			true,
			true
		)

		train_animation_player.stop(true)

	# Mark departure as complete and release any dialogue
	# mutation currently awaiting its completion.
	_train_departure_started = true
	_train_departure_finished = true

	train_departure_finished.emit()

	# Close the introductory dialogue if it is open.
	if is_instance_valid(_active_intro_balloon):
		_active_intro_balloon.queue_free()
		_active_intro_balloon = null

	# Remove the dialogue completion listener if present.
	if DialogueManager.dialogue_ended.is_connected(
		_on_intro_dialogue_ended
	):
		DialogueManager.dialogue_ended.disconnect(
			_on_intro_dialogue_ended
		)

	# Release any intro routine waiting for dialogue.
	intro_dialogue_finished.emit()

	# Ensure Kit is visible and the correct camera is active.
	if is_instance_valid(player):
		player.show()

	if is_instance_valid(gameplay_camera):
		gameplay_camera.make_current()

	_intro_prepared = false

	print("DEBUG: Intro cutscene skipped.")

# ---------------------------------------------------------------------------
# Intro dialogue
# ---------------------------------------------------------------------------

func _play_intro_dialogue() -> void:
	if intro_dialogue == null:
		push_warning("No intro dialogue resource assigned.")
		return

	if dialogue_balloon_scene == null:
		push_warning("No dialogue balloon scene assigned.")
		return

	var balloon: Node = dialogue_balloon_scene.instantiate()
	_active_intro_balloon = balloon

	if not balloon.has_method(&"start"):
		push_error("Dialogue balloon has no start() method.")
		balloon.free()
		return

	# The balloon must be inside GameViewport so that it
	# receives the game's pixelation and screen effects.
	var game_viewport: Viewport = player.get_viewport()
	game_viewport.add_child(balloon)

	# Listen for this dialogue resource to finish.
	DialogueManager.dialogue_ended.connect(
		_on_intro_dialogue_ended
	)

	# Start deferred so our completion listener is ready
	# before dialogue processing begins.
	balloon.call_deferred(
		&"start",
		intro_dialogue,
		intro_dialogue_start_title,
		[self]
	)


	await intro_dialogue_finished


	if DialogueManager.dialogue_ended.is_connected(
		_on_intro_dialogue_ended
	):
		DialogueManager.dialogue_ended.disconnect(
			_on_intro_dialogue_ended
		)

	_active_intro_balloon = null



func _on_intro_dialogue_ended(
	resource: DialogueResource
) -> void:
	if resource == intro_dialogue:
		intro_dialogue_finished.emit()


# ---------------------------------------------------------------------------
# Train departure
# ---------------------------------------------------------------------------

func start_train_departure() -> void:
	# Prevent the departure from being started multiple times.
	if _train_departure_started:
		return

	if not _intro_prepared:
		push_warning(
			"Cannot start train departure before intro is prepared."
		)
		return

	if not train_animation_player.has_animation(
		TRAIN_DEPARTURE_ANIMATION
	):
		push_error("Train departure animation was not found.")
		return

	_train_departure_started = true
	_train_departure_finished = false

	# Begin the train's departure.
	train_animation_player.play(TRAIN_DEPARTURE_ANIMATION)


func wait_for_train_departure() -> void:
	# Safeguard: start departure if it has not begun.
	if not _train_departure_started:
		start_train_departure()

	if not _train_departure_started:
		push_error("Cannot wait for train departure.")
		return

	# If the train has already departed, continue immediately.
	if _train_departure_finished:
		return

	# Otherwise, prevent dialogue progression until completion.
	await train_departure_finished


func _on_train_animation_finished(
	animation_name: StringName
) -> void:
	if animation_name != TRAIN_DEPARTURE_ANIMATION:
		return

	_train_departure_finished = true

	train_departure_finished.emit()


# ---------------------------------------------------------------------------
# Cutscene sound effects
# ---------------------------------------------------------------------------

func play_train_sfx(
	sfx_id: StringName,
	volume_scale: float = 1.0
) -> void:
	AudioManager.play_sfx(
		sfx_id,
		volume_scale
	)
