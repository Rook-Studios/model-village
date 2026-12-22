class_name LunchboxInteractable
extends Interactable


const FAVOUR_ID: StringName = &"out_for_lunch"
const PROGRESS_ID: StringName = &"lunchbox_found"


func _ready() -> void:
	interaction_text = "Pick up lunchbox"

	# Don't let the lunchbox reappear after it has already been collected.
	if GameState.has_favour_progress(FAVOUR_ID, PROGRESS_ID):
		queue_free()
		return

	if GameState.is_favour_completed(FAVOUR_ID):
		queue_free()


func can_interact(_player) -> bool:
	return (
		GameState.is_favour_active(FAVOUR_ID)
		and not GameState.has_favour_progress(FAVOUR_ID, PROGRESS_ID)
	)


func interact(_player) -> void:
	if not can_interact(_player):
		return

	GameState.set_favour_progress(
		FAVOUR_ID,
		PROGRESS_ID,
		true
	)

	GameState.set_favour_stage(
		FAVOUR_ID,
		2
	)

	queue_free()
