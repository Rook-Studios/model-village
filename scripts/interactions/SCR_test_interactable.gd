class_name TestInteractable
extends Interactable


@export_multiline var message: String = "Hello from the test object."


func interact(_player: PlayerController) -> void:
	print(message)
