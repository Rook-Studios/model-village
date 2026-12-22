class_name Journal
extends Control


# ---------------------------------------------------------------------------
# Signals
# ---------------------------------------------------------------------------

signal journal_opened
signal journal_closed


# ---------------------------------------------------------------------------
# Pages
# ---------------------------------------------------------------------------


const PAGE_TITLES := [
	"CONTROLS",
	"FAVOURS",
	"INVENTORY",
	"SETTINGS",
]


const STATUS_ICON_MONEY := "res://icon.svg"
const STATUS_ICON_ACTIVE := "res://icon.svg"
const STATUS_ICON_COMPLETED := "res://icon.svg"

var current_page: int = 0
var is_open: bool = false


# ---------------------------------------------------------------------------
# Audio
# ---------------------------------------------------------------------------

@export_category("Audio")
@export var open_sound: AudioStream
@export var close_sound: AudioStream
@export var page_turn_sound: AudioStream

# ---------------------------------------------------------------------------
# Animation
# ---------------------------------------------------------------------------

@export_category("Animation")
@export var slide_duration: float = 0.35
@export var hidden_margin: float = 40.0

@onready var journal_animated_root: Control = %JournalAnimatedRoot

var journal_shown_position: Vector2
var journal_hidden_position: Vector2
var journal_tween: Tween

# ---------------------------------------------------------------------------
# Node references
# ---------------------------------------------------------------------------

@onready var journal_root: Control = %JournalRoot

@onready var pages: TabContainer = %Pages
@onready var page_title: Label = %PageTitle
@onready var previous_page_button: Button = %PreviousPageButton
@onready var next_page_button: Button = %NextPageButton

@onready var active_favours: RichTextLabel = %ActiveFavours
@onready var completed_favours: RichTextLabel = %CompletedFavours

@onready var journal_audio: AudioStreamPlayer = %JournalAudio
@onready var page_audio: AudioStreamPlayer = %PageAudio

@onready var money_label: RichTextLabel = %MoneyLabel
@onready var active_favours_label: RichTextLabel = %ActiveFavoursLabel
@onready var completed_label: RichTextLabel = %CompletedLabel
@onready var item_row: HBoxContainer = %ItemRow
@onready var item_scroll: ScrollContainer = %ItemScroll

@onready var item_name: RichTextLabel = %ItemName
@onready var item_description: RichTextLabel = %ItemDescription


@onready var master_slider: HSlider = %MasterSlider
@onready var music_slider: HSlider = %MusicSlider
@onready var sfx_slider: HSlider = %SFXSlider
@onready var max_fps_option: OptionButton = %MaxFPSOption
@onready var vsync_toggle: CheckButton = %VSyncToggle
@onready var pixelation_option: OptionButton = %PixelationOption
@onready var crt_toggle: CheckButton = %CRTToggle
@onready var invert_x_toggle: CheckButton = %InvertXToggle
@onready var invert_y_toggle: CheckButton = %InvertYToggle
@onready var sensitivity_slider: HSlider = %SensitivitySlider
@onready var text_speed_slider: HSlider = %TextSpeedSlider
@onready var dialogue_sounds_toggle: CheckButton = %DialogueSoundsToggle
# ---------------------------------------------------------------------------
# Lifecycle
# ---------------------------------------------------------------------------

func _ready() -> void:
	journal_shown_position = journal_animated_root.position

	journal_hidden_position = Vector2(
		journal_shown_position.x,
		-journal_animated_root.size.y - hidden_margin
	)

	journal_animated_root.position = journal_hidden_position
	journal_root.hide()

	previous_page_button.pressed.connect(
		_show_previous_page
	)

	next_page_button.pressed.connect(
		_show_next_page
	)

	if not GameState.favour_state_changed.is_connected(
		_on_favour_state_changed
	):
		GameState.favour_state_changed.connect(
			_on_favour_state_changed
		)

	if not GameState.money_changed.is_connected(
		_on_money_changed
	):
		GameState.money_changed.connect(
			_on_money_changed
		)

	if not GameState.inventory_changed.is_connected(
		_on_inventory_changed
	):
		GameState.inventory_changed.connect(
			_on_inventory_changed
		)

	master_slider.value_changed.connect(
		_on_master_volume_changed
	)

	music_slider.value_changed.connect(
		_on_music_volume_changed
	)

	sfx_slider.value_changed.connect(
		_on_sfx_volume_changed
	)

	_refresh_volume_settings()
	_setup_display_settings()
	_setup_camera_settings()
	_setup_other_settings()

	_show_page(0, false)
	_refresh_favours()
	


# ---------------------------------------------------------------------------
# Open / close
# ---------------------------------------------------------------------------


func open_journal() -> void:
	if is_open:
		return

	is_open = true

	# Always open the journal on the Controls page. TEMPORARY
	_show_page(0, false)

	_play_journal_sound(open_sound)


	if journal_tween != null:
		journal_tween.kill()

	_refresh_favours()
	_refresh_inventory_page()
	_refresh_volume_settings()
	_refresh_display_settings()
	_refresh_camera_settings()
	_refresh_other_settings()

	journal_animated_root.position = journal_hidden_position
	journal_root.show()

	
	journal_opened.emit()

	journal_tween = create_tween()

	journal_tween.tween_property(
		journal_animated_root,
		"position",
		journal_shown_position,
		slide_duration
	).set_trans(
		Tween.TRANS_BACK
	).set_ease(
		Tween.EASE_OUT
	)


func close_journal() -> void:
	if not is_open:
		return

	is_open = false
	_play_journal_sound(close_sound)

	if journal_tween != null:
		journal_tween.kill()


	journal_tween = create_tween()

	journal_tween.tween_property(
		journal_animated_root,
		"position",
		journal_hidden_position,
		slide_duration
	).set_trans(
		Tween.TRANS_QUAD
	).set_ease(
		Tween.EASE_IN
	)

	await journal_tween.finished

	if is_open:
		return

	journal_root.hide()
	journal_closed.emit()


func toggle_journal() -> void:
	if is_open:
		close_journal()
	else:
		open_journal()


# ---------------------------------------------------------------------------
# Page navigation
# ---------------------------------------------------------------------------

func _show_page(
	page_index: int,
	play_sound: bool = true
) -> void:
	var new_page := wrapi(
		page_index,
		0,
		pages.get_tab_count()
	)
	
	if play_sound:
		_play_page_sound()

	if new_page == current_page and play_sound:
		return

	current_page = new_page
	pages.current_tab = current_page
	page_title.text = PAGE_TITLES[current_page]



func _show_previous_page() -> void:
	_show_page(current_page - 1)


func _show_next_page() -> void:
	_show_page(current_page + 1)


# ---------------------------------------------------------------------------
# Favours
# ---------------------------------------------------------------------------

func _refresh_favours() -> void:
	_refresh_active_favours()
	_refresh_completed_favours()


func _refresh_active_favours() -> void:
	var favour_ids := GameState.get_active_favour_ids()

	if favour_ids.is_empty():
		active_favours.text = (
			"[i]No active favours.[/i]"
		)
		return

	var entries: Array[String] = []

	for favour_id in favour_ids:
		var title := GameState.get_favour_title(
			favour_id
		)

		var requester := GameState.get_favour_requester(
			favour_id
		)

		var description := GameState.get_favour_description(
			favour_id
		)

		var objective := GameState.get_favour_objective(
			favour_id
		)

		var counter := (
			GameState
			.get_favour_objective_counter_text(
				favour_id
			)
		)

		if not counter.is_empty():
			objective += " (%s)" % counter

		var entry := "[b]%s[/b]" % title

		if not requester.is_empty():
			entry += "\nFrom: %s" % requester

		if not description.is_empty():
			entry += "\n%s" % description

		if not objective.is_empty():
			entry += "\n[b]Current:[/b] %s" % objective

		entries.append(entry)

	active_favours.text = "\n\n".join(entries)


func _refresh_completed_favours() -> void:
	var favour_ids := GameState.get_completed_favour_ids()

	if favour_ids.is_empty():
		completed_favours.text = (
			"[i]No completed favours yet.[/i]"
		)
		return

	var entries: Array[String] = []

	for favour_id in favour_ids:
		var title := GameState.get_favour_title(
			favour_id
		)

		var requester := GameState.get_favour_requester(
			favour_id
		)

		var entry := "[b]✓ %s[/b]" % title

		if not requester.is_empty():
			entry += "\nFrom: %s" % requester

		entries.append(entry)

	completed_favours.text = "\n\n".join(entries)

func _refresh_inventory_page() -> void:
	money_label.text = (
		"[center][b]Money[/b]\n[img=32x32]%s[/img] %d[/center]"
		% [
			STATUS_ICON_MONEY,
			GameState.money
		]
	)

	active_favours_label.text = (
		"[center][b]Active Favours[/b]\n[img=32x32]%s[/img] %d[/center]"
		% [
			STATUS_ICON_ACTIVE,
			GameState.get_active_favour_ids().size()
		]
	)

	completed_label.text = (
		"[center][b]Completed[/b]\n[img=32x32]%s[/img] %d[/center]"
		% [
			STATUS_ICON_COMPLETED,
			GameState.get_completed_favour_ids().size()
		]
	)

	_refresh_inventory_items()

func _refresh_inventory_items() -> void:
	for child in item_row.get_children():
		item_row.remove_child(child)
		child.queue_free()

	var item_ids := GameState.get_inventory_item_ids()

	if item_ids.is_empty():
		item_name.text = "Nothing carried"
		item_description.text = (
			"Kit isn't carrying anything."
		)
		return

	for item_id in item_ids:
		_create_inventory_item_card(item_id)

	# Show the first item's information by default.
	_show_inventory_item_details(
		item_ids[0]
	)

func _create_inventory_item_card(
	item_id: StringName
) -> void:
	var card := Button.new()

	card.custom_minimum_size = Vector2(
		128.0,
		128.0
	)

	card.focus_mode = Control.FOCUS_ALL
	card.text = ""

	item_row.add_child(card)

	var icon := TextureRect.new()

	icon.texture = GameState.get_item_icon(
		item_id
	)

	icon.expand_mode = (
		TextureRect.EXPAND_IGNORE_SIZE
	)

	icon.stretch_mode = (
		TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	)

	icon.mouse_filter = (
		Control.MOUSE_FILTER_IGNORE
	)

	card.add_child(icon)

	icon.set_anchors_and_offsets_preset(
		Control.PRESET_FULL_RECT
	)

	icon.offset_left = 8.0
	icon.offset_top = 8.0
	icon.offset_right = -8.0
	icon.offset_bottom = -8.0
	icon.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST

	card.mouse_entered.connect(
		_show_inventory_item_details.bind(
			item_id
		)
	)

	card.focus_entered.connect(
		_on_inventory_item_focused.bind(
			item_id,
			card
		)
	)

func _show_inventory_item_details(
	item_id: StringName
) -> void:
	item_name.text = GameState.get_item_name(
		item_id
	)

	item_description.text = (
		GameState.get_item_description(
			item_id
		)
	)

func _on_inventory_item_focused(
	item_id: StringName,
	card: Control
) -> void:
	_show_inventory_item_details(
		item_id
	)

	item_scroll.ensure_control_visible(
		card
	)

func _on_favour_state_changed(
	_favour_id: StringName
) -> void:
	_refresh_favours()
	_refresh_inventory_page()

func _on_money_changed(
	_total_money: int
) -> void:
	_refresh_inventory_page()


func _on_inventory_changed() -> void:
	_refresh_inventory_page()

# ---------------------------------------------------------------------------
# Audio
# ---------------------------------------------------------------------------

func _play_journal_sound(
	stream: AudioStream
) -> void:
	if stream == null:
		return

	journal_audio.stream = stream
	journal_audio.play()


func _play_page_sound() -> void:
	if page_turn_sound == null:
		return

	page_audio.stream = page_turn_sound
	page_audio.play()


# ---------------------------------------------------------------------------
# Settings - Volume
# ---------------------------------------------------------------------------

func _refresh_volume_settings() -> void:
	master_slider.set_value_no_signal(
		SettingsManager.master_volume
	)

	music_slider.set_value_no_signal(
		SettingsManager.music_volume
	)

	sfx_slider.set_value_no_signal(
		SettingsManager.sfx_volume
	)


func _on_master_volume_changed(
	value: float
) -> void:
	SettingsManager.set_master_volume(
		value
	)


func _on_music_volume_changed(
	value: float
) -> void:
	SettingsManager.set_music_volume(
		value
	)


func _on_sfx_volume_changed(
	value: float
) -> void:
	SettingsManager.set_sfx_volume(
		value
	)


# ---------------------------------------------------------------------------
# Settings - Display
# ---------------------------------------------------------------------------

func _setup_display_settings() -> void:
	_setup_max_fps_options()
	_setup_pixelation_options()

	max_fps_option.item_selected.connect(_on_max_fps_selected)
	vsync_toggle.toggled.connect(_on_vsync_toggled)
	pixelation_option.item_selected.connect(_on_pixelation_selected)
	crt_toggle.toggled.connect(_on_crt_toggled)

	_setup_option_popup(max_fps_option)
	_setup_option_popup(pixelation_option)
	_refresh_display_settings()


func _setup_max_fps_options() -> void:
	max_fps_option.clear()
	for value in [30, 50, 55, 60]:
		max_fps_option.add_item(str(value), value)
	max_fps_option.add_item("Unlimited", 0)


func _setup_pixelation_options() -> void:
	pixelation_option.clear()
	pixelation_option.add_item("Off", SettingsManager.PixelationMode.OFF)
	pixelation_option.add_item("Light", SettingsManager.PixelationMode.LIGHT)
	pixelation_option.add_item("Heavy", SettingsManager.PixelationMode.HEAVY)


func _on_max_fps_selected(index: int) -> void:
	SettingsManager.set_max_fps(max_fps_option.get_item_id(index))


func _on_vsync_toggled(enabled: bool) -> void:
	SettingsManager.set_vsync_enabled(enabled)


func _on_pixelation_selected(index: int) -> void:
	SettingsManager.set_pixelation_mode(
		pixelation_option.get_item_id(index)
	)


func _on_crt_toggled(enabled: bool) -> void:
	SettingsManager.set_crt_enabled(enabled)


func _refresh_display_settings() -> void:
	_select_option_by_id(max_fps_option, SettingsManager.max_fps)
	_select_option_by_id(pixelation_option, SettingsManager.pixelation_mode)
	vsync_toggle.set_pressed_no_signal(SettingsManager.vsync_enabled)
	crt_toggle.set_pressed_no_signal(SettingsManager.crt_enabled)


func _select_option_by_id(option: OptionButton, id: int) -> void:
	for index in option.item_count:
		if option.get_item_id(index) == id:
			option.select(index)
			return


func _setup_option_popup(option: OptionButton) -> void:
	var popup := option.get_popup()
	popup.force_native = false
	popup.about_to_popup.connect(_prepare_option_popup.bind(option))


func _prepare_option_popup(option: OptionButton) -> void:
	var popup := option.get_popup()
	var transform := option.get_global_transform_with_canvas()
	var scale_factor := transform.basis_xform(Vector2.RIGHT).length()
	var bottom_left := transform * Vector2(0.0, option.size.y)

	popup.content_scale_factor = scale_factor
	popup.reset_size()
	popup.position = Vector2i(roundi(bottom_left.x), roundi(bottom_left.y))
	popup.size = Vector2i(
		maxi(popup.size.x, roundi(option.size.x * scale_factor)),
		popup.size.y
	)

# ---------------------------------------------------------------------------
# Settings - Camera
# ---------------------------------------------------------------------------

func _setup_camera_settings() -> void:
	sensitivity_slider.min_value = SettingsManager.CAMERA_SENSITIVITY_MIN
	sensitivity_slider.max_value = SettingsManager.CAMERA_SENSITIVITY_MAX
	sensitivity_slider.step = SettingsManager.CAMERA_SENSITIVITY_STEP
	sensitivity_slider.allow_lesser = false
	sensitivity_slider.allow_greater = false

	invert_x_toggle.toggled.connect(_on_invert_x_toggled)
	invert_y_toggle.toggled.connect(_on_invert_y_toggled)
	sensitivity_slider.value_changed.connect(
		_on_camera_sensitivity_changed
	)

	_refresh_camera_settings()


func _refresh_camera_settings() -> void:
	invert_x_toggle.set_pressed_no_signal(SettingsManager.invert_x)
	invert_y_toggle.set_pressed_no_signal(SettingsManager.invert_y)

	sensitivity_slider.set_value_no_signal(
		SettingsManager.camera_sensitivity
	)


func _on_invert_x_toggled(enabled: bool) -> void:
	SettingsManager.set_invert_x(enabled)


func _on_invert_y_toggled(enabled: bool) -> void:
	SettingsManager.set_invert_y(enabled)


func _on_camera_sensitivity_changed(value: float) -> void:
	SettingsManager.set_camera_sensitivity(value)


# ---------------------------------------------------------------------------
# Settings - Other / Accessibility
# ---------------------------------------------------------------------------

func _setup_other_settings() -> void:
	text_speed_slider.min_value = SettingsManager.TEXT_SPEED_MIN
	text_speed_slider.max_value = SettingsManager.TEXT_SPEED_MAX
	text_speed_slider.step = SettingsManager.TEXT_SPEED_STEP
	text_speed_slider.allow_lesser = false
	text_speed_slider.allow_greater = false

	text_speed_slider.value_changed.connect(_on_text_speed_changed)
	dialogue_sounds_toggle.toggled.connect(_on_dialogue_sounds_toggled)

	_refresh_other_settings()


func _refresh_other_settings() -> void:
	text_speed_slider.set_value_no_signal(SettingsManager.text_speed)
	dialogue_sounds_toggle.set_pressed_no_signal(
		SettingsManager.dialogue_sounds_enabled
	)


func _on_text_speed_changed(value: float) -> void:
	SettingsManager.set_text_speed(value)


func _on_dialogue_sounds_toggled(enabled: bool) -> void:
	SettingsManager.set_dialogue_sounds_enabled(enabled)
