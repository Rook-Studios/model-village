class_name Main
extends Node


signal map_load_started(map_id: StringName)
signal map_loaded(map_id: StringName)
signal map_load_failed(map_id: StringName)
signal ending_started


# ---------------------------------------------------------------------------
# Scene paths and map registry
# ---------------------------------------------------------------------------

const TITLE_SCREEN_PATH: String = (
	"res://scenes/core/SCN_title_screen.tscn"
)

## Central source for resolving stable map IDs into scene resources.
## Map scenes should never directly reference one another.
const MAP_SCENES: Dictionary = {
	&"test_movement": preload(
		"res://scenes/maps/SCN_test_movement.tscn"
	),
	&"test_interior": preload(
		"res://scenes/maps/SCN_test_interior.tscn"
	),
	&"main": preload(
		"res://scenes/maps/MAP_main.tscn"
	),
}


# ---------------------------------------------------------------------------
# Transition settings
# ---------------------------------------------------------------------------

@export_category("Map Transition")

@export_range(0.0, 2.0, 0.05)
var fade_out_duration: float = 0.25

@export_range(0.0, 2.0, 0.05)
var fade_in_duration: float = 0.25

# ---------------------------------------------------------------------------
# Journal
# ---------------------------------------------------------------------------

@export_category("Journal")
@export var journal_action: StringName = &"open_journal"


# ---------------------------------------------------------------------------
# Node references
# ---------------------------------------------------------------------------

@onready var map_container: Node3D = $GameViewport/MapContainer
@onready var player: PlayerController = $GameViewport/Player

@onready var interaction_prompt: InteractionPrompt = (
	$GameViewport/GameplayUI/UIRoot/UI_InteractionPrompt
)

@onready var journal: Journal = (
	$GameViewport/JournalUI/UI_Journal
)

@onready var ending_screen: EndingScreen = (
	$GameViewport/GameplayUI/UIRoot/EndingScreen
)

@onready var fade_rect: ColorRect = (
	$TransitionOverlay/FadeRect
)

@onready var ui_money_display: MoneyDisplay = (
	$GameViewport/GameplayUI/UIRoot/UI_Money_Display
)
# ---------------------------------------------------------------------------
# Runtime state
# ---------------------------------------------------------------------------

var _current_map: Node3D = null
var _is_loading_map: bool = false
var _fade_tween: Tween = null
var _active_intro: IntroCutscene = null


# ---------------------------------------------------------------------------
# Startup
# ---------------------------------------------------------------------------

func _ready() -> void:
	_prepare_transition_overlay()

	_connect_player_ui()
	_connect_journal_signals()
	_connect_ending_screen_signals()

	await _load_startup_map()
	


func _prepare_transition_overlay() -> void:
	fade_rect.visible = true
	fade_rect.modulate = Color.WHITE
	fade_rect.mouse_filter = Control.MOUSE_FILTER_STOP


func _load_startup_map() -> void:
	var initial_map_id := GameState.current_map_id
	var initial_entry_id := GameState.current_entry_id

	var initial_map_scene := _get_map_scene(
		initial_map_id
	)

	if initial_map_scene == null:
		push_error(
			"No map is registered for startup map ID '%s'."
			% initial_map_id
		)
		return

	await load_map(
		initial_map_scene,
		initial_map_id,
		initial_entry_id
	)



func _setup_map_intro() -> IntroCutscene:
	if not is_instance_valid(_current_map):
		return null

	var intro_node := get_tree().get_first_node_in_group(
		&"intro_cutscene"
	)

	if intro_node is not IntroCutscene:
		return null

	var intro := intro_node as IntroCutscene

	if not _current_map.is_ancestor_of(intro):
		return null

	intro.setup(player)

	if not intro.prepare_intro_test():
		return null

	return intro


# ---------------------------------------------------------------------------
# Developer input
# ---------------------------------------------------------------------------

func _input(event: InputEvent) -> void:
	# Only allow this shortcut in debug builds.
	if not OS.is_debug_build():
		return

	if not is_instance_valid(_active_intro):
		return

	if event is not InputEventKey:
		return

	var key_event := event as InputEventKey

	if not key_event.pressed or key_event.echo:
		return

	# Ctrl + Shift + K skips the introduction.
	if (
		key_event.keycode == KEY_K
		and key_event.ctrl_pressed
		and key_event.shift_pressed
	):
		_active_intro.skip_intro_for_debug()
		get_viewport().set_input_as_handled()


# ---------------------------------------------------------------------------
# Global input
# ---------------------------------------------------------------------------

func _unhandled_input(event: InputEvent) -> void:


	if event.is_action_pressed(journal_action):
		# Always allow an already-open journal to close.
		if journal.is_open:
			journal.close_journal()
			get_viewport().set_input_as_handled()
			return

		# Don't open the journal while gameplay interaction
		# is already locked by dialogue, transitions, etc.
		if not player.interaction_enabled:
			get_viewport().set_input_as_handled()
			return

		journal.open_journal()
		get_viewport().set_input_as_handled()
		return

	if event.is_action_pressed("save_game"):
		_save_current_game()
		get_viewport().set_input_as_handled()
		return

	if event.is_action_pressed("load_game"):
		await _load_saved_game()
		get_viewport().set_input_as_handled()
		return

	if event.is_action_pressed("debug_1"):
		GameState.start_favour(&"out_for_lunch")

	if event.is_action_pressed("debug_2"):
		GameState.add_item(&"lunchbox")


# ---------------------------------------------------------------------------
# Map registry
# ---------------------------------------------------------------------------

func _get_map_scene(map_id: StringName) -> PackedScene:
	var scene_resource: Variant = MAP_SCENES.get(map_id)

	if scene_resource is PackedScene:
		return scene_resource as PackedScene

	return null


# ---------------------------------------------------------------------------
# Map loading
# ---------------------------------------------------------------------------

func load_map(
	map_scene: PackedScene,
	map_id: StringName,
	entry_id: StringName = &"default"
) -> bool:
	if _is_loading_map:
		push_warning("A map load is already in progress.")
		return false

	if map_scene == null:
		push_error("Cannot load a null map scene.")
		map_load_failed.emit(map_id)
		return false

	_is_loading_map = true
	map_load_started.emit(map_id)

	_lock_player_for_map_change()
	await _fade_to_black()

	_remove_current_map()

	var map_instance := map_scene.instantiate()

	if map_instance is not Node3D:
		push_error("Map '%s' must have a Node3D root." % map_id)

		map_instance.queue_free()
		_is_loading_map = false
		_unlock_player_after_map_change()

		await _fade_from_black()

		map_load_failed.emit(map_id)
		return false

	_current_map = map_instance as Node3D
	map_container.add_child(_current_map)

	# Allow the map and its children to enter the scene tree.
	await get_tree().process_frame

	var actual_entry_id := entry_id
	var entry_point := _find_entry_point(actual_entry_id)

	if entry_point == null:
		push_warning(
			"Entry point '%s' was not found in map '%s'. "
			+ "Trying 'default' instead."
			% [entry_id, map_id]
		)

		actual_entry_id = &"default"
		entry_point = _find_entry_point(actual_entry_id)

	if entry_point == null:
		push_error("Map '%s' contains no usable entry point." % map_id)

		_is_loading_map = false
		_unlock_player_after_map_change()

		await _fade_from_black()

		map_load_failed.emit(map_id)
		return false

	await _place_player_at_entry(entry_point)

	GameState.current_map_id = map_id
	GameState.current_entry_id = actual_entry_id

	_connect_current_map_nodes()

	# Prepare the cutscene before revealing the map.
	_active_intro = _setup_map_intro()

	# Determine whether the introduction delays map music.
	var delay_music: bool = (
		is_instance_valid(_active_intro)
		and _active_intro.delay_map_music_until_intro_end
	)

	# Determine whether the money display should be hidden.
	var hide_money_during_intro: bool = (
		is_instance_valid(_active_intro)
		and _active_intro.hide_money_display_during_intro
	)

	# Set the money display before the screen fades in.
	ui_money_display.visible = not hide_money_during_intro

	# Handle map music.
	if delay_music:
		AudioManager.stop_music()
	else:
		_play_current_map_music()

	# Fade into the map with the correct camera active.
	await _fade_from_black()

	# Play the introduction, or finish early if skipped.
	if is_instance_valid(_active_intro):
		await _active_intro.play_intro_test()

	_active_intro = null

	# The intro has finished. Restore the money display.
	ui_money_display.show()

	# Start delayed music, including after a developer skip.
	if delay_music:
		_play_current_map_music()

	# Restore normal gameplay.
	_is_loading_map = false

	_unlock_player_after_map_change()

	map_loaded.emit(map_id)

	return true


func _play_current_map_music() -> void:
	if _current_map is not GameMap:
		push_warning(
			"Map '%s' does not use the GameMap script."
			% GameState.current_map_id
		)
		return

	var game_map := _current_map as GameMap

	if game_map.music_id.is_empty():
		AudioManager.stop_music()
		return

	AudioManager.play_music(game_map.music_id)

func _remove_current_map() -> void:
	if not is_instance_valid(_current_map):
		_current_map = null
		return

	if _current_map.get_parent() == map_container:
		map_container.remove_child(_current_map)

	_current_map.queue_free()
	_current_map = null


# ---------------------------------------------------------------------------
# Current-map node connections
# ---------------------------------------------------------------------------

func _connect_current_map_nodes() -> void:
	_connect_current_map_exits()
	_connect_current_map_ending_interactables()


func _connect_current_map_exits() -> void:
	if not is_instance_valid(_current_map):
		return

	var exit_count: int = 0

	var child_nodes := _current_map.find_children(
		"*",
		"",
		true,
		false
	)

	for node in child_nodes:
		if node is not MapExit:
			continue

		var map_exit := node as MapExit
		exit_count += 1

		if not map_exit.map_change_requested.is_connected(
			_on_map_change_requested
		):
			map_exit.map_change_requested.connect(
				_on_map_change_requested
			)

			print(
				"Connected map exit: ",
				map_exit.get_path()
			)

	print(
		"Connected ",
		exit_count,
		" exit(s) in the current map."
	)


func _connect_current_map_ending_interactables() -> void:
	if not is_instance_valid(_current_map):
		return

	var child_nodes := _current_map.find_children(
		"*",
		"",
		true,
		false
	)

	for node in child_nodes:
		if node is not EndingInteractable:
			continue

		var ending_interactable := node as EndingInteractable

		if not ending_interactable.ending_requested.is_connected(
			_on_ending_requested
		):
			ending_interactable.ending_requested.connect(
				_on_ending_requested
			)


# ---------------------------------------------------------------------------
# Map-exit requests
# ---------------------------------------------------------------------------

func _on_map_change_requested(
	map_id: StringName,
	entry_id: StringName
) -> void:
	print(
		"Main received map request: ",
		map_id,
		" / ",
		entry_id
	)

	if _is_loading_map:
		print(
			"Request ignored because a map is currently loading."
		)
		return

	var map_scene := _get_map_scene(map_id)

	if map_scene == null:
		push_error(
			"No map scene is registered for ID '%s'."
			% map_id
		)

		map_load_failed.emit(map_id)
		return

	await load_map(
		map_scene,
		map_id,
		entry_id
	)


# ---------------------------------------------------------------------------
# Entry points and player placement
# ---------------------------------------------------------------------------

func _find_entry_point(entry_id: StringName) -> Marker3D:
	if not is_instance_valid(_current_map):
		return null

	var entry_points := _current_map.get_node_or_null(
		"EntryPoints"
	)

	if entry_points == null:
		return null

	var entry_point := entry_points.get_node_or_null(
		NodePath(String(entry_id))
	)

	if entry_point is Marker3D:
		return entry_point as Marker3D

	return null


func _place_player_at_entry(
	entry_point: Marker3D
) -> void:
	player.place_at_spawn(
		entry_point.global_transform
	)

	await get_tree().physics_frame


# ---------------------------------------------------------------------------
# Player control locking
# ---------------------------------------------------------------------------

func _lock_player_for_map_change() -> void:
	player.set_movement_enabled(false)
	player.set_camera_enabled(false)
	player.set_interaction_enabled(false)

	interaction_prompt.set_prompt_enabled(false)


func _unlock_player_after_map_change() -> void:
	player.set_movement_enabled(true)
	player.set_camera_enabled(true)
	player.set_interaction_enabled(true)

	interaction_prompt.set_prompt_enabled(true)


func _lock_player_for_fullscreen_ui() -> void:
	player.set_movement_enabled(false)
	player.set_camera_enabled(false)
	player.set_interaction_enabled(false)

	interaction_prompt.set_prompt_enabled(false)


func _unlock_player_after_fullscreen_ui() -> void:
	player.set_movement_enabled(true)
	player.set_camera_enabled(true)
	player.set_interaction_enabled(true)

	interaction_prompt.set_prompt_enabled(true)


# ---------------------------------------------------------------------------
# Screen transitions
# ---------------------------------------------------------------------------

func _fade_to_black() -> void:
	fade_rect.visible = true
	fade_rect.mouse_filter = Control.MOUSE_FILTER_STOP

	if is_instance_valid(_fade_tween):
		_fade_tween.kill()

	if fade_out_duration <= 0.0:
		fade_rect.modulate = Color.WHITE
		return

	# Avoid waiting through a redundant fade when the game starts black.
	if fade_rect.modulate.a >= 0.999:
		fade_rect.modulate.a = 1.0
		return

	_fade_tween = create_tween()

	_fade_tween.tween_property(
		fade_rect,
		"modulate",
		Color.WHITE,
		fade_out_duration
	).set_trans(
		Tween.TRANS_SINE
	).set_ease(
		Tween.EASE_IN_OUT
	)

	await _fade_tween.finished


func _fade_from_black() -> void:
	fade_rect.visible = true
	fade_rect.mouse_filter = Control.MOUSE_FILTER_STOP

	if is_instance_valid(_fade_tween):
		_fade_tween.kill()

	if fade_in_duration <= 0.0:
		fade_rect.modulate = Color(
			1.0,
			1.0,
			1.0,
			0.0
		)

		fade_rect.visible = false
		fade_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
		return

	_fade_tween = create_tween()

	_fade_tween.tween_property(
		fade_rect,
		"modulate",
		Color(
			1.0,
			1.0,
			1.0,
			0.0
		),
		fade_in_duration
	).set_trans(
		Tween.TRANS_SINE
	).set_ease(
		Tween.EASE_IN_OUT
	)

	await _fade_tween.finished

	fade_rect.visible = false
	fade_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE


# ---------------------------------------------------------------------------
# Interaction prompt
# ---------------------------------------------------------------------------

func _connect_player_ui() -> void:
	if not player.interaction_target_changed.is_connected(
		_on_player_interaction_target_changed
	):
		player.interaction_target_changed.connect(
			_on_player_interaction_target_changed
		)

	interaction_prompt.set_interactable(
		player.get_current_interactable()
	)


func _on_player_interaction_target_changed(
	interactable: Interactable
) -> void:
	interaction_prompt.set_interactable(
		interactable
	)


# ---------------------------------------------------------------------------
# Journal
# ---------------------------------------------------------------------------

func _connect_journal_signals() -> void:
	if not journal.journal_opened.is_connected(
		_on_journal_opened
	):
		journal.journal_opened.connect(
			_on_journal_opened
		)

	if not journal.journal_closed.is_connected(
		_on_journal_closed
	):
		journal.journal_closed.connect(
			_on_journal_closed
		)


func _on_journal_opened() -> void:
	_lock_player_for_fullscreen_ui()
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE


func _on_journal_closed() -> void:
	_unlock_player_after_fullscreen_ui()
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED


# ---------------------------------------------------------------------------
# Save and load
# ---------------------------------------------------------------------------

func _save_current_game() -> void:
	if _is_loading_map:
		print("Cannot save while changing maps.")
		return

	SaveManager.save_game()


func _load_saved_game() -> void:
	if _is_loading_map:
		print("Cannot load while changing maps.")
		return

	if not SaveManager.load_game():
		return

	var saved_map_id := GameState.current_map_id
	var saved_entry_id := GameState.current_entry_id

	var saved_map_scene := _get_map_scene(
		saved_map_id
	)

	if saved_map_scene == null:
		push_error(
			"No registered map exists for saved map ID '%s'."
			% saved_map_id
		)
		return

	await load_map(
		saved_map_scene,
		saved_map_id,
		saved_entry_id
	)


# ---------------------------------------------------------------------------
# Ending sequence
# ---------------------------------------------------------------------------

func _connect_ending_screen_signals() -> void:
	if not ending_screen.return_to_title_requested.is_connected(
		_on_return_to_title_requested
	):
		ending_screen.return_to_title_requested.connect(
			_on_return_to_title_requested
		)


func _on_ending_requested() -> void:
	if _is_loading_map:
		return

	ending_started.emit()

	_lock_player_for_fullscreen_ui()

	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE

	ending_screen.show_ending()


func _on_return_to_title_requested() -> void:
	var change_error := get_tree().change_scene_to_file(
		TITLE_SCREEN_PATH
	)

	if change_error != OK:
		push_error(
			"Could not return to title screen: %s"
			% error_string(change_error)
		)
