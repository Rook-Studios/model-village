class_name EndingInteractable
extends Interactable


signal ending_requested


@export_category("Ending Requirement")

@export var required_favour_id: StringName = (
	&"deliver_test_parcel"
)

@export_multiline var locked_text: String = (
	"I should finish what I agreed to do first."
)


func _ready() -> void:
	interaction_text = "Head home"


func can_interact(player: PlayerController) -> bool:
	return (
		super.can_interact(player)
		and is_instance_valid(player)
	)


func interact(_player: PlayerController) -> void:
	if not GameState.is_favour_completed(required_favour_id):
		print(locked_text)
		return

	ending_requested.emit()
