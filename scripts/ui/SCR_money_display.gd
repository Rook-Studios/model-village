class_name MoneyDisplay
extends Control


# ---------------------------------------------------------------------------
# Node references
# ---------------------------------------------------------------------------

@onready var money_label: Label = $MarginContainer/PanelContainer/MoneyLabel


# ---------------------------------------------------------------------------
# Startup
# ---------------------------------------------------------------------------

func _ready() -> void:
	if not GameState.money_changed.is_connected(
		_on_money_changed
	):
		GameState.money_changed.connect(
			_on_money_changed
		)

	_refresh_display()


func _exit_tree() -> void:
	if GameState.money_changed.is_connected(
		_on_money_changed
	):
		GameState.money_changed.disconnect(
			_on_money_changed
		)


# ---------------------------------------------------------------------------
# Money display
# ---------------------------------------------------------------------------

func _on_money_changed(
	total_money: int
) -> void:
	_update_label(total_money)


func _refresh_display() -> void:
	_update_label(GameState.money)


func _update_label(
	total_money: int
) -> void:
	money_label.text = (
		"Money: %d"
		% total_money
	)
