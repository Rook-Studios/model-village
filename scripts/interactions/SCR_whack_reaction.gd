class_name WhackReaction
extends Node

# ---------------------------------------------------------------------------
# Animation
# ---------------------------------------------------------------------------
@export_category("Animation")
@export var animation_player: AnimationPlayer
@export var animation_name: StringName = &"whack"
@export var restart_animation_on_whack: bool = true

# ---------------------------------------------------------------------------
# Sound
# ---------------------------------------------------------------------------
@export_category("Sound")
@export var sound: AudioStream
@export var sound_bus: StringName = &"SFX"
@export var sound_volume_db: float = 0.0
@export var sound_max_distance: float = 12.0

# ---------------------------------------------------------------------------
# Runtime
# ---------------------------------------------------------------------------
var _audio_player: AudioStreamPlayer3D

# ---------------------------------------------------------------------------
# Startup
# ---------------------------------------------------------------------------
func _ready() -> void:
	if sound == null:
		return

	_audio_player = AudioStreamPlayer3D.new()
	_audio_player.stream = sound
	_audio_player.bus = sound_bus
	_audio_player.volume_db = sound_volume_db
	_audio_player.max_distance = sound_max_distance

	add_child(_audio_player)

# ---------------------------------------------------------------------------
# Reaction
# ---------------------------------------------------------------------------
func react() -> void:
	_play_sound()
	_play_animation()

func _play_animation() -> void:
	if animation_player == null:
		return

	if animation_name == &"":
		return

	if not animation_player.has_animation(animation_name):
		push_warning(
			"WhackReaction could not find animation '%s'."
			% animation_name
		)
		return

	if restart_animation_on_whack:
		animation_player.stop()

	animation_player.play(animation_name)

func _play_sound() -> void:
	if _audio_player == null:
		return

	_audio_player.play()
