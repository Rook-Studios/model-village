class_name NPCInteractable
extends Interactable

# ---------------------------------------------------------------------------
# NPC configuration
# ---------------------------------------------------------------------------

const DIALOGUE_BALLOON_SCENE: PackedScene = preload(
	"res://scenes/world/game objects/GOJ_dialogue_balloon.tscn"
)

var npc_id: StringName

var dialogue_resource: DialogueResource
var dialogue_start_title: String = "start"
var lock_camera_during_dialogue: bool = true

var has_favour: bool = false
var favour_id: StringName


var _active_player: PlayerController = null
var _dialogue_active: bool = false


func _ready() -> void:
	interaction_text = "Talk"


func can_interact(_player: PlayerController) -> bool:
	if _dialogue_active:
		return false

	return dialogue_resource != null


func interact(player: PlayerController) -> void:
	if _dialogue_active:
		return

	if dialogue_resource == null:
		push_warning(
			"NPCInteractable '%s' has no dialogue resource."
			% name
		)
		return

	if npc_id.is_empty():
		push_warning(
			"NPCInteractable '%s' has no NPC ID assigned."
			% name
		)
	else:
		GameState.record_npc_conversation(npc_id)

	_active_player = player
	_dialogue_active = true

	_lock_player()

	if not DialogueManager.dialogue_ended.is_connected(
		_on_dialogue_ended
	):
		DialogueManager.dialogue_ended.connect(
			_on_dialogue_ended
		)

	var dialogue_state := {
		"npc_has_favour": has_favour,
		"npc_favour_id": String(favour_id),
	}

	_show_dialogue_balloon(
		[dialogue_state]
	)

func _show_dialogue_balloon(
	extra_game_states: Array
) -> void:
	var balloon := (
		DIALOGUE_BALLOON_SCENE.instantiate()
	)

	# The player lives inside GameViewport, so this retrieves
	# the correct SubViewport rather than the root window.
	var dialogue_viewport := (
		_active_player.get_viewport()
	)

	dialogue_viewport.add_child(
		balloon
	)

	balloon.start(
		dialogue_resource,
		dialogue_start_title,
		extra_game_states
	)

func _lock_player() -> void:
	if not is_instance_valid(_active_player):
		return

	_active_player.set_movement_enabled(false)
	_active_player.set_interaction_enabled(false)

	if lock_camera_during_dialogue:
		_active_player.set_camera_enabled(false)


func _unlock_player() -> void:
	if not is_instance_valid(_active_player):
		return

	_active_player.set_movement_enabled(true)
	_active_player.set_interaction_enabled(true)

	if lock_camera_during_dialogue:
		_active_player.set_camera_enabled(true)


func _on_dialogue_ended(
	ended_resource: DialogueResource
) -> void:
	if ended_resource != dialogue_resource:
		return

	if DialogueManager.dialogue_ended.is_connected(
		_on_dialogue_ended
	):
		DialogueManager.dialogue_ended.disconnect(
			_on_dialogue_ended
		)

	await _finish_dialogue()
	
func _finish_dialogue() -> void:
	if not is_instance_valid(_active_player):
		_dialogue_active = false
		_active_player = null
		return

	# Camera can return immediately.
	if lock_camera_during_dialogue:
		_active_player.set_camera_enabled(true)

	# Keep gameplay actions disabled until the button that closed
	# the dialogue has been fully released.
	while (
		Input.is_action_pressed("ui_accept")
		or Input.is_action_pressed("move_interact")
		or Input.is_action_pressed("move_jump")
	):
		await get_tree().process_frame

	# Wait one extra frame so no just-pressed state carries into gameplay.
	await get_tree().process_frame

	_active_player.set_movement_enabled(true)
	_active_player.set_interaction_enabled(true)

	_dialogue_active = false
	_active_player = null
