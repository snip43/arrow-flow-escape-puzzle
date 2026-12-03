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

func build_cards() -> void:
	for i in preload("res://game/rush_boards.gd").BOARDS.size():
		var card := Button.new()
		card.name = "Board%d" % (i+1)
		card.mouse_filter = Control.MOUSE_FILTER_PASS
		card.custom_minimum_size.y = 163
		card.size_flags_horizontal=Control.SIZE_EXPAND_FILL
		card.add_theme_font_size_override("font_size",34)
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
	$Title.offset_top=140 if levels else 228
	$Title.offset_bottom=245 if levels else 400
	$Title.add_theme_font_size_override("font_size",67)
	$Detail.visible=not levels
	if has_node("CampaignTabs"): $CampaignTabs.visible=levels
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
	if not levels: return
	if $Scroll/Cards.get_child_count()==0: build_cards()
	for i in $Scroll/Cards.get_child_count():
		var button: Button = $Scroll/Cards.get_child(i)
		button.disabled = not progress.unlocked(i)
		button.text = "%02d\n%s" % [i+1, tr("Cleared") if i < progress.count else (tr("Open") if not button.disabled else tr("Locked"))]
		button.theme_type_variation = &"Primary" if i == progress.count else &"Button"
