class_name Interactable
extends Area3D


@export_category("Interaction")

## Text shown beside the input prompt.
## Examples: Talk, Read, Inspect, Open.
@export var interaction_text: String = "Interact"

## Allows an interactable to remain functional without displaying a prompt.
@export var show_interaction_prompt: bool = true

## Reserved for choosing between overlapping interactables.
## Higher-priority objects can be preferred before distance is considered.
@export var interaction_priority: int = 0


func can_interact(_player: PlayerController) -> bool:
	return true


func interact(_player: PlayerController) -> void:
	pass
