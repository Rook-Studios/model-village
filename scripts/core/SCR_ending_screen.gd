class_name EndingScreen
extends Control


signal return_to_title_requested


@onready var return_button: Button = (
	$Background/CenterContainer/VBoxContainer/ReturnButton
)


func _ready() -> void:
	visible = false

	if not return_button.pressed.is_connected(
		_on_return_button_pressed
	):
		return_button.pressed.connect(
			_on_return_button_pressed
		)


func show_ending() -> void:
	visible = true
	return_button.grab_focus()


func hide_ending() -> void:
	visible = false


func _on_return_button_pressed() -> void:
	return_to_title_requested.emit()
