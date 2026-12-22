@tool
class_name NPC
extends Node3D


# ---------------------------------------------------------------------------
# Identity
# ---------------------------------------------------------------------------

@export_category("NPC")

@export var npc_id: StringName:
	set(value):
		npc_id = value
		_apply_configuration()


# ---------------------------------------------------------------------------
# Appearance
# ---------------------------------------------------------------------------

@export_category("Appearance")

## Scene used as this NPC's visible model.
@export var model_scene: PackedScene:
	set(value):
		model_scene = value
		_refresh_model()


# ---------------------------------------------------------------------------
# Dialogue
# ---------------------------------------------------------------------------

@export_category("Dialogue")

@export var dialogue_resource: DialogueResource:
	set(value):
		dialogue_resource = value
		_apply_configuration()

@export var dialogue_start_title: String = "start":
	set(value):
		dialogue_start_title = value
		_apply_configuration()

@export var lock_camera_during_dialogue: bool = true:
	set(value):
		lock_camera_during_dialogue = value
		_apply_configuration()


# ---------------------------------------------------------------------------
# Node references
# ---------------------------------------------------------------------------

@onready var model_root: Node3D = $ModelRoot

@onready var npc_interactable: NPCInteractable = (
	$NPCInteractable
)


# ---------------------------------------------------------------------------
# Startup
# ---------------------------------------------------------------------------

func _ready() -> void:
	_refresh_model()
	_apply_configuration()


# ---------------------------------------------------------------------------
# Configuration
# ---------------------------------------------------------------------------

func _apply_configuration() -> void:
	var interactable := get_node_or_null(
		"NPCInteractable"
	) as NPCInteractable

	if interactable == null:
		return

	interactable.npc_id = npc_id
	interactable.dialogue_resource = dialogue_resource
	interactable.dialogue_start_title = dialogue_start_title
	interactable.lock_camera_during_dialogue = (
		lock_camera_during_dialogue
	)

	interactable.has_favour = has_favour
	interactable.favour_id = favour_id

# ---------------------------------------------------------------------------
# Model
# ---------------------------------------------------------------------------

func _refresh_model() -> void:
	var root := get_node_or_null(
		"ModelRoot"
	) as Node3D

	if root == null:
		return

	for child in root.get_children():
		child.queue_free()

	if model_scene == null:
		return

	var model_instance := model_scene.instantiate()

	root.add_child(model_instance)

	if Engine.is_editor_hint():
		model_instance.owner = get_tree().edited_scene_root
		
# ---------------------------------------------------------------------------
# Favour
# ---------------------------------------------------------------------------

@export_category("Favour")

## Whether this NPC is associated with a favour.
@export var has_favour: bool = false

## Stable favour ID used by GameState.
@export var favour_id: StringName
