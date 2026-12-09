extends Control

signal board_requested(index: int)
signal levels_requested
signal back_requested
const Progress := preload("res://game/rush_progress.gd")
var progress: Progress
var cards:Array[Button]=[]
var levels := false
const Art:=preload("res://ui/neon/neon.gd")
const CatalogUI:=preload("res://ui/neon/catalog.gd")
var hero:TextureRect

func _ready() -> void:
	CatalogUI.install(self)
	hero=Art.image(self,"PatrolArt",preload("res://ui/neon/glyphs/patrol_scene.svg"))
	Art.place(hero,Rect2(.035,.178,.93,.335))
	$Detail.horizontal_alignment=HORIZONTAL_ALIGNMENT_CENTER
	Art.place($Detail,Rect2(.07,.50,.86,.115))
	Art.place($Play,Rect2(.075,.68,.85,.095))
	Art.place($Levels,Rect2(.075,.794,.85,.08))
	$Play.theme_type_variation=&"Ember"
	$Levels.text="Choose level"
	$Back.pressed.connect(func(): back_requested.emit())
	$Play.pressed.connect(play)
	$Levels.pressed.connect(func(): levels_requested.emit())

func build_cards() -> void:
	var tier:=""
	var grid:GridContainer
	for i in preload("res://game/rush_boards.gd").BOARDS.size():
		var section:=CatalogUI.rush_tier(i+1)
		if section!=tier:
			tier=section
			grid=CatalogUI.group($Scroll/Cards,tier,{"Tutorial":"mint","Easy":"accent","Normal":"gold","Hard":"coral","Expert":"ghost"}[tier])
		var card := Button.new()
		card.name = "Board%d" % (i+1)
		card.mouse_filter = Control.MOUSE_FILTER_PASS
		card.custom_minimum_size.y = 148
		card.size_flags_horizontal=Control.SIZE_EXPAND_FILL
		card.add_theme_font_size_override("font_size",34)
		grid.add_child(card)
		cards.append(card)
		card.pressed.connect(select.bind(i))

func play() -> void:
	select(0 if progress.count == progress.IDS.size() else progress.count)

func select(index: int) -> void:
	if progress.unlocked(index): board_requested.emit(index)

func refresh(show_levels: bool) -> void:
	levels = show_levels
	$Scroll.anchor_bottom=1
	$Scroll.offset_bottom=-Art.NAV_HEIGHT-20
	var total: int = progress.IDS.size()
	$Title.text="Levels" if levels else "RUSH"
	$Title.add_theme_font_size_override("font_size",56 if levels else 78)
	hero.visible=not levels
	$CampaignProgress.value=progress.count
	if levels:
		CatalogUI.Frame.band($Progress,0,1,120,204)
		CatalogUI.Frame.band($CampaignProgress,.12,.88,215,232)
	else:
		Art.place($Progress,Rect2(.08,.595,.84,.045))
		Art.place($CampaignProgress,Rect2(.16,.65,.68,.01))
	$Detail.visible=not levels
	if has_node("CampaignTabs"): $CampaignTabs.visible=levels
	$Progress.text = tr("%d / %d completed") % [progress.count,total]
	$Detail.text = "Choose an unlocked board." if levels else "Clear arrows between patrol passes."
	if progress.count == total and not levels: $Detail.text = "Rush complete. Replay any board."
	$Play.text = "Replay · Board 1" if progress.count == total else tr("Continue · Level %d") % (progress.count+1)
	$Scroll.visible = levels
	$Play.visible = not levels
	$Levels.visible = not levels
	if total == 0:
		$Detail.text = tr("Rush catalog unavailable.")
		$Play.hide()
		$Levels.hide()
	if not levels: return
	if cards.is_empty(): build_cards()
	for i in cards.size():
		var button: Button = cards[i]
		button.disabled = not progress.unlocked(i)
		var status:="Cleared" if i<progress.count else ("Locked" if button.disabled else "Open")
		button.text=""
		if not button.has_node("Number"):
			var number:=Label.new()
			number.name="Number"
			number.horizontal_alignment=HORIZONTAL_ALIGNMENT_CENTER
			number.add_theme_font_size_override("font_size",52)
			button.add_child(number)
			Art.place(number,Rect2(0,.02,1,.57))
		button.get_node("Number").text="%02d" % (i+1)
		var ink:=Color("12384a") if status=="Open" else get_theme_color("muted" if button.disabled else "paper","Flow")
		button.get_node("Number").add_theme_color_override("font_color",ink)
		CatalogUI.card_state(button,i+1,status)
	$Scroll.ensure_control_visible.call_deferred(cards[mini(progress.count,total-1)])
