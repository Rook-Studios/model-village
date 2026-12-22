class_name TitleScreen
extends Control


const MAIN_SCENE_PATH: String = (
	"res://scenes/core/SCN_main.tscn"
)


@onready var new_game_button: Button = $VBoxContainer/NewGameButton
@onready var continue_button: Button = $VBoxContainer/ContinueButton
@onready var quit_button: Button = $VBoxContainer/QuitButton

var _is_starting_game: bool = false

func _ready() -> void:
	_connect_buttons()
	_refresh_continue_button()

	new_game_button.grab_focus()
	
	AudioManager.play_music(&"title_theme")


func _connect_buttons() -> void:
	if not new_game_button.pressed.is_connected(
		_on_new_game_pressed
	):
		new_game_button.pressed.connect(
			_on_new_game_pressed
		)

	if not continue_button.pressed.is_connected(
		_on_continue_pressed
	):
		continue_button.pressed.connect(
			_on_continue_pressed
		)

	if not quit_button.pressed.is_connected(
		_on_quit_pressed
	):
		quit_button.pressed.connect(
			_on_quit_pressed
		)


func _refresh_continue_button() -> void:
	continue_button.disabled = not SaveManager.has_save_file()


func _on_new_game_pressed() -> void:
	if _is_starting_game:
		return

	_is_starting_game = true
	_disable_menu_buttons()

	GameState.reset_state()

	_open_gameplay_scene()


func _on_continue_pressed() -> void:
	if _is_starting_game:
		return

	_is_starting_game = true
	_disable_menu_buttons()

	if not SaveManager.load_game():
		_is_starting_game = false
		_enable_menu_buttons()
		_refresh_continue_button()
		return

	_open_gameplay_scene()


func _on_quit_pressed() -> void:
	if _is_starting_game:
		return

	get_tree().quit()


func _open_gameplay_scene() -> void:
	var change_error := get_tree().change_scene_to_file(
		MAIN_SCENE_PATH
	)

	if change_error != OK:
		push_error(
			"Could not open gameplay scene: %s"
			% error_string(change_error)
		)

		_is_starting_game = false
		_enable_menu_buttons()


func _disable_menu_buttons() -> void:
	new_game_button.disabled = true
	continue_button.disabled = true
	quit_button.disabled = true


func _enable_menu_buttons() -> void:
	new_game_button.disabled = false
	quit_button.disabled = false

	_refresh_continue_button()
