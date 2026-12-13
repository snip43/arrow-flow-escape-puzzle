extends Control

signal board_requested(index: int)
signal classic_requested(id:int)
var classic_count:=-1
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
	Art.place(hero,Rect2(.035,.108,.93,.335))
	$Detail.horizontal_alignment=HORIZONTAL_ALIGNMENT_CENTER
	Art.place($Detail,Rect2(.05,.448,.90,.115))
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
	if classic_count>=0:
		classic_requested.emit(1 if classic_count==100 else classic_count+1)
		return
	select(0 if progress.count == progress.IDS.size() else progress.count)

func select(index: int) -> void:
	if progress.unlocked(index): board_requested.emit(index)

func refresh(show_levels: bool,classic:=-1) -> void:
	classic_count=classic
	var is_classic:=classic>=0
	var count:int=classic if is_classic else progress.count
	$Scroll.offset_top=262
	levels = show_levels
	$Scroll.anchor_bottom=1
	$Scroll.offset_bottom=-Art.NAV_HEIGHT-20
	var total: int = progress.IDS.size()
	$Title.text="Classic" if is_classic else "Rush"
	var tone:=get_theme_color("accent" if is_classic else "coral","Flow")
	$Title.add_theme_color_override("font_color",tone)
	$CampaignProgress.add_theme_stylebox_override("fill",Art.box(tone,tone,9))
	$Play.theme_type_variation=&"Primary" if is_classic else &"Ember"
	hero.texture=preload("res://ui/neon/glyphs/classic_scene.svg") if is_classic else preload("res://ui/neon/glyphs/patrol_scene.svg")
	$Title.add_theme_font_size_override("font_size",56 if levels else 78)
	hero.visible=not levels
	$CampaignProgress.value=count
	if levels:
		CatalogUI.Frame.band($Progress,0,1,120,204)
		CatalogUI.Frame.band($CampaignProgress,.12,.88,215,232)
	else:
		Art.place($Progress,Rect2(.08,.57,.84,.045))
		Art.place($CampaignProgress,Rect2(.16,.628,.68,.01))
	$Detail.visible=not levels
	$Progress.text = tr("%d / %d completed") % [count,total]
	$Detail.text = "Choose an unlocked board." if levels else ("Clear the board by tapping arrows with a free path." if is_classic else "Clear arrows between patrol passes.")
	if not is_classic and count == total and not levels: $Detail.text = "Rush complete. Replay any board."
	$Play.text = "Replay · Board 1" if count == total else tr("Continue · Level %d") % (count+1)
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
		var ink:=button.get_theme_color("font_color","Ember") if status=="Open" else get_theme_color("muted" if button.disabled else "paper","Flow")
		button.get_node("Number").add_theme_color_override("font_color",ink)
		CatalogUI.card_state(button,i+1,status)
		if status=="Open": button.theme_type_variation=&"Ember"
	CatalogUI.align_row($Scroll,cards[mini(progress.count,total-1)])
