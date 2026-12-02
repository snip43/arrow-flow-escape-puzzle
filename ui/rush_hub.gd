extends Control

signal board_requested(index: int)
signal levels_requested
signal back_requested
const Progress := preload("res://game/rush_progress.gd")
var progress: Progress
var levels := false

func _ready() -> void:
	$Back.pressed.connect(func(): back_requested.emit())
	$Play.pressed.connect(play)
	$Levels.pressed.connect(func(): levels_requested.emit())
	for i in preload("res://game/rush_boards.gd").BOARDS.size():
		var card := Button.new()
		card.name = "Board%d" % (i+1)
		card.mouse_filter = Control.MOUSE_FILTER_PASS
		card.custom_minimum_size.y = 170
		$Scroll/Cards.add_child(card)
		card.pressed.connect(select.bind(i))

func play() -> void:
	select(0 if progress.count == progress.IDS.size() else progress.count)

func select(index: int) -> void:
	if progress.unlocked(index): board_requested.emit(index)

func refresh(show_levels: bool) -> void:
	levels = show_levels
	var total: int = progress.IDS.size()
	$Title.text = "Rush levels" if levels else "Rush"
	$Progress.text = tr("%d / %d completed") % [progress.count,total]
	$Detail.text = "Choose an unlocked board." if levels else "Clear each board between patrol passes.\nPaid attempts resume after a restart."
	if progress.count == total and not levels: $Detail.text = "Rush complete. Replay any board."
	$Play.text = "Replay · Board 1" if progress.count == total else (tr("%s · Board %d") % [tr("Play") if progress.count == 0 else tr("Continue"),progress.count+1])
	$Scroll.visible = levels
	$Play.visible = not levels
	$Levels.visible = not levels
	if total == 0:
		$Detail.text = tr("Rush catalog unavailable.")
		$Play.hide()
		$Levels.hide()
	for i in $Scroll/Cards.get_child_count():
		var button: Button = $Scroll/Cards.get_child(i)
		button.disabled = not progress.unlocked(i)
		button.text = tr("Board %d     ·     %s") % [i+1, tr("Cleared") if i < progress.count else (tr("Open") if not button.disabled else tr("Locked"))]
		button.theme_type_variation = &"Primary" if i == progress.count else &"Button"
