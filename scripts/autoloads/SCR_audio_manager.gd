extends Node


signal music_changed(music_id: StringName)
signal music_stopped


# ---------------------------------------------------------------------------
# Audio registry
# ---------------------------------------------------------------------------

## Replace these example paths with real files in your project.
##
## Important:
## preload() paths must point to files that actually exist.
const MUSIC: Dictionary = {
	&"title_theme": preload("res://assets/audio/music/MUS_test_music.ogg"),
	&"game_theme": preload("res://assets/audio/music/MUS_test_music.ogg"),
}



const SFX: Dictionary = {
	&"favour_complete": preload(
		"res://assets/audio/sfx/SFX_ding.mp3"
	),

	# Train cinematic
	&"train_brakes": preload(
		"res://assets/audio/sfx/SFX_train_brakes.ogg"
	),
	&"train_departure": preload(
		"res://assets/audio/sfx/SFX_train_departure.ogg"
	),
}



const UI_SOUNDS: Dictionary = {
	&"journal_open": preload("res://assets/audio/ui/UI_journal_open.ogg"),
	&"journal_close": preload("res://assets/audio/ui/UI_journal_close.ogg"),
}


# ---------------------------------------------------------------------------
# Player settings
# ---------------------------------------------------------------------------

## Number of global sound effects that may overlap.
const SFX_POOL_SIZE: int = 8

## Number of UI sounds that may overlap.
const UI_POOL_SIZE: int = 4


# ---------------------------------------------------------------------------
# Runtime nodes
# ---------------------------------------------------------------------------

var _music_player: AudioStreamPlayer

var _sfx_players: Array[AudioStreamPlayer] = []
var _ui_players: Array[AudioStreamPlayer] = []

var _current_music_id: StringName = &""


# ---------------------------------------------------------------------------
# Startup
# ---------------------------------------------------------------------------

func _ready() -> void:
	_create_music_player()

	_sfx_players = _create_player_pool(
		SFX_POOL_SIZE,
		&"SFX",
		"SFXPlayer"
	)

	_ui_players = _create_player_pool(
		UI_POOL_SIZE,
		&"SFX",
		"UIPlayer"
	)


func _create_music_player() -> void:
	_music_player = AudioStreamPlayer.new()
	_music_player.name = "MusicPlayer"
	_music_player.bus = &"Music"
	_music_player.volume_db = -10.0

	add_child(_music_player)


func _create_player_pool(
	pool_size: int,
	bus_name: StringName,
	node_name_prefix: String
) -> Array[AudioStreamPlayer]:
	var players: Array[AudioStreamPlayer] = []

	for index in pool_size:
		var audio_player := AudioStreamPlayer.new()

		audio_player.name = (
			"%s%d" % [
				node_name_prefix,
				index + 1,
			]
		)

		audio_player.bus = bus_name

		add_child(audio_player)
		players.append(audio_player)

	return players


# ---------------------------------------------------------------------------
# Music
# ---------------------------------------------------------------------------

func play_music(
	music_id: StringName,
	restart: bool = false
) -> void:
	var music_stream := _get_audio_stream(
		MUSIC,
		music_id,
		"music"
	)

	if music_stream == null:
		return

	if (
		not restart
		and _current_music_id == music_id
		and _music_player.playing
	):
		return

	_current_music_id = music_id
	_music_player.stream = music_stream
	_music_player.play()

	music_changed.emit(music_id)


func stop_music() -> void:
	if not _music_player.playing:
		_current_music_id = &""
		return

	_music_player.stop()
	_music_player.stream = null

	_current_music_id = &""

	music_stopped.emit()


func restart_music() -> void:
	if _music_player.stream == null:
		return

	_music_player.play()


func is_music_playing(
	music_id: StringName = &""
) -> bool:
	if not _music_player.playing:
		return false

	if music_id.is_empty():
		return true

	return _current_music_id == music_id


func get_current_music_id() -> StringName:
	return _current_music_id


# ---------------------------------------------------------------------------
# Sound effects
# ---------------------------------------------------------------------------

func play_sfx(
	sfx_id: StringName,
	volume_scale: float = 1.0
) -> void:
	var sound_stream := _get_audio_stream(
		SFX,
		sfx_id,
		"sound effect"
	)

	if sound_stream == null:
		return

	_play_from_pool(
		_sfx_players,
		sound_stream,
		volume_scale
	)


# ---------------------------------------------------------------------------
# UI sounds
# ---------------------------------------------------------------------------

func play_ui_sound(
	sound_id: StringName,
	volume_scale: float = 1.0
) -> void:
	var sound_stream := _get_audio_stream(
		UI_SOUNDS,
		sound_id,
		"UI sound"
	)

	if sound_stream == null:
		return

	_play_from_pool(
		_ui_players,
		sound_stream,
		volume_scale
	)


# ---------------------------------------------------------------------------
# Player-pool handling
# ---------------------------------------------------------------------------

func _play_from_pool(
	players: Array[AudioStreamPlayer],
	audio_stream: AudioStream,
	volume_scale: float
) -> void:
	if players.is_empty():
		push_warning("Audio player pool is empty.")
		return

	var audio_player := _find_available_player(players)

	audio_player.stream = audio_stream
	audio_player.volume_db = _linear_volume_to_db(
		volume_scale
	)

	audio_player.play()


func _find_available_player(
	players: Array[AudioStreamPlayer]
) -> AudioStreamPlayer:
	for audio_player in players:
		if not audio_player.playing:
			return audio_player

	# If every player is occupied, reuse the first one.
	# This prevents the pool from growing indefinitely.
	return players[0]


# ---------------------------------------------------------------------------
# Registry helpers
# ---------------------------------------------------------------------------

func _get_audio_stream(
	registry: Dictionary,
	audio_id: StringName,
	audio_type: String
) -> AudioStream:
	var resource: Variant = registry.get(audio_id)

	if resource is AudioStream:
		return resource as AudioStream

	push_warning(
		"Unknown %s ID: '%s'."
		% [
			audio_type,
			audio_id,
		]
	)

	return null


# ---------------------------------------------------------------------------
# Bus volume
# ---------------------------------------------------------------------------

## Volume is expressed from 0.0 to 1.0.
func set_bus_volume(
	bus_name: StringName,
	volume: float
) -> void:
	var bus_index := AudioServer.get_bus_index(
		bus_name
	)

	if bus_index < 0:
		push_warning(
			"Unknown audio bus: '%s'."
			% bus_name
		)
		return

	var clamped_volume := clampf(
		volume,
		0.0,
		1.0
	)

	if clamped_volume <= 0.0:
		AudioServer.set_bus_mute(
			bus_index,
			true
		)
		return

	AudioServer.set_bus_mute(
		bus_index,
		false
	)

	AudioServer.set_bus_volume_db(
		bus_index,
		linear_to_db(clamped_volume)
	)


func get_bus_volume(
	bus_name: StringName
) -> float:
	var bus_index := AudioServer.get_bus_index(
		bus_name
	)

	if bus_index < 0:
		return 0.0

	if AudioServer.is_bus_mute(bus_index):
		return 0.0

	return db_to_linear(
		AudioServer.get_bus_volume_db(bus_index)
	)


func set_bus_muted(
	bus_name: StringName,
	muted: bool
) -> void:
	var bus_index := AudioServer.get_bus_index(
		bus_name
	)

	if bus_index < 0:
		push_warning(
			"Unknown audio bus: '%s'."
			% bus_name
		)
		return

	AudioServer.set_bus_mute(
		bus_index,
		muted
	)


# ---------------------------------------------------------------------------
# Volume helpers
# ---------------------------------------------------------------------------

func _linear_volume_to_db(
	volume_scale: float
) -> float:
	var clamped_volume := clampf(
		volume_scale,
		0.0,
		1.0
	)

	if clamped_volume <= 0.0:
		return -80.0

	return linear_to_db(clamped_volume)
