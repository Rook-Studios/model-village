class_name InteractionPrompt
extends Control


@export_category("Prompt")

## Temporary keyboard prompt.
## This will later be supplied by the input-glyph system.
@export var fallback_input_text: String = "[E]"

## Prevents the prompt from immediately reappearing while another
## interaction UI, such as a dialogue balloon, is active.
var prompt_enabled: bool = true


@onready var input_label: Label = (
	$MarginContainer/PanelContainer/HBoxContainer/InputLabel
)

@onready var action_label: Label = (
	$MarginContainer/PanelContainer/HBoxContainer/ActionLabel
)


var _current_interactable: Interactable = null


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	hide_prompt()


## Called whenever the player selects a different interaction target.
func set_interactable(interactable: Interactable) -> void:
	_current_interactable = interactable
	_refresh_prompt()


func set_prompt_enabled(enabled: bool) -> void:
	prompt_enabled = enabled
	_refresh_prompt()


func set_input_text(input_text: String) -> void:
	input_label.text = input_text


func refresh() -> void:
	_refresh_prompt()


func hide_prompt() -> void:
	visible = false


func _refresh_prompt() -> void:
	if not prompt_enabled:
		hide_prompt()
		return

	if not is_instance_valid(_current_interactable):
		hide_prompt()
		return

	if not _current_interactable.show_interaction_prompt:
		hide_prompt()
		return

	input_label.text = fallback_input_text
	action_label.text = _current_interactable.interaction_text

	visible = true
