class_name JournalOld
extends Control


# ---------------------------------------------------------------------------
# Signals
# ---------------------------------------------------------------------------

signal journal_opened
signal journal_closed


# ---------------------------------------------------------------------------
# Node references
# ---------------------------------------------------------------------------

@onready var active_heading: Label = (
	$Background/MarginContainer/VBoxContainer/ScrollContainer/FavourList/ActiveHeading
)

@onready var active_favours: VBoxContainer = (
	$Background/MarginContainer/VBoxContainer/ScrollContainer/FavourList/ActiveFavours
)

@onready var completed_heading: Label = (
	$Background/MarginContainer/VBoxContainer/ScrollContainer/FavourList/CompletedHeading
)

@onready var completed_favours: VBoxContainer = (
	$Background/MarginContainer/VBoxContainer/ScrollContainer/FavourList/CompletedFavours
)


# ---------------------------------------------------------------------------
# Runtime state
# ---------------------------------------------------------------------------

var _is_open: bool = false


# ---------------------------------------------------------------------------
# Startup
# ---------------------------------------------------------------------------

func _ready() -> void:
	visible = false
	_is_open = false

	if not GameState.favour_state_changed.is_connected(
		_on_favour_state_changed
	):
		GameState.favour_state_changed.connect(
			_on_favour_state_changed
		)

	_refresh()


# ---------------------------------------------------------------------------
# Input
# ---------------------------------------------------------------------------

func _unhandled_input(event: InputEvent) -> void:
	if not event.is_action_pressed("open_journal"):
		return

	toggle_journal()
	get_viewport().set_input_as_handled()


# ---------------------------------------------------------------------------
# Open and close
# ---------------------------------------------------------------------------

func toggle_journal() -> void:
	if _is_open:
		close_journal()
	else:
		open_journal()


func open_journal() -> void:
	_is_open = true
	visible = true

	_refresh()

	AudioManager.play_ui_sound(
		&"journal_open"
	)

	journal_opened.emit()


func close_journal() -> void:
	_is_open = false
	visible = false

	AudioManager.play_ui_sound(
		&"journal_close"
	)

	journal_closed.emit()


# ---------------------------------------------------------------------------
# Favour list
# ---------------------------------------------------------------------------

func _refresh() -> void:
	_clear_favour_list(active_favours)
	_clear_favour_list(completed_favours)

	var active_ids := GameState.get_active_favour_ids()
	var completed_ids := GameState.get_completed_favour_ids()

	active_heading.visible = not active_ids.is_empty()
	completed_heading.visible = not completed_ids.is_empty()

	for favour_id: StringName in active_ids:
		_add_active_favour_entry(favour_id)

	for favour_id: StringName in completed_ids:
		_add_completed_favour_entry(favour_id)

	if active_ids.is_empty() and completed_ids.is_empty():
		_add_empty_message()


func _clear_favour_list(
	container: VBoxContainer
) -> void:
	for child: Node in container.get_children():
		child.queue_free()


func _add_active_favour_entry(
	favour_id: StringName
) -> void:
	var title := GameState.get_favour_title(
		favour_id
	)

	var description := GameState.get_favour_description(
		favour_id
	)

	var objective := GameState.get_favour_objective(
		favour_id
	)

	var counter_text := (
		GameState.get_favour_objective_counter_text(
			favour_id
		)
	)

	var objective_display := objective

	if not counter_text.is_empty():
		objective_display += " (%s)" % counter_text

	var text := (
		"[color=#f2d675][b]%s[/b][/color]\n"
		+ "%s\n\n"
		+ "[b]Current objective[/b]\n"
		+ "%s"
	) % [
		title,
		description,
		objective_display,
	]

	active_favours.add_child(
		_create_favour_entry(text)
	)


func _add_completed_favour_entry(
	favour_id: StringName
) -> void:
	var title := GameState.get_favour_title(
		favour_id
	)

	var description := GameState.get_favour_description(
		favour_id
	)

	var text := (
		"[color=#8fd694][b]%s[/b][/color]\n"
		+ "[color=#8fd694]Completed[/color]\n"
		+ "[color=#b8b8b8]%s[/color]"
	) % [
		title,
		description,
	]

	completed_favours.add_child(
		_create_favour_entry(text)
	)


func _add_empty_message() -> void:
	var text := (
		"[color=#888888]"
		+ "No favours recorded yet."
		+ "[/color]"
	)

	active_favours.add_child(
		_create_favour_entry(text)
	)


func _create_favour_entry(
	text: String
) -> RichTextLabel:
	var entry := RichTextLabel.new()

	entry.bbcode_enabled = true
	entry.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	entry.fit_content = true
	entry.scroll_active = false
	entry.mouse_filter = Control.MOUSE_FILTER_IGNORE

	entry.text = text

	return entry


# ---------------------------------------------------------------------------
# Signals
# ---------------------------------------------------------------------------

func _on_favour_state_changed(
	_favour_id: StringName
) -> void:
	_refresh()
