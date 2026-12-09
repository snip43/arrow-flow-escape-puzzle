extends RefCounted
const Art:=preload("res://ui/neon/neon.gd")
const Frame:=preload("res://ui/neon/game_frame.gd")

static func install(host:Control) -> void:
	Art.top_back(host.get_node("Back"))
	var title:Label=host.get_node("Title")
	title.horizontal_alignment=HORIZONTAL_ALIGNMENT_CENTER
	Frame.band(title,.17,.81,0,115)
	title.add_theme_font_size_override("font_size",56)
	var wallet:=host.get_node_or_null("Wallet") as Label
	if wallet==null:
		wallet=preload("res://ui/coin_balance.gd").new()
		wallet.name="Wallet"
		host.add_child(wallet)
	Frame.band(wallet,.79,1,0,115)
	wallet.horizontal_alignment=HORIZONTAL_ALIGNMENT_RIGHT
	wallet.vertical_alignment=VERTICAL_ALIGNMENT_CENTER
	wallet.add_theme_font_size_override("font_size",39)
	var progress:Label=host.get_node("Progress")
	progress.horizontal_alignment=HORIZONTAL_ALIGNMENT_CENTER
	Frame.band(progress,0,1,120,204)
	var track:=ProgressBar.new()
	track.name="CampaignProgress"
	track.show_percentage=false
	host.add_child(track)
	Frame.band(track,.12,.88,215,232)

static func card_state(card:Button,id:int,status:String) -> void:
	card.tooltip_text="%s %d · %s" % [card.tr("Level"),id,card.tr(status)]
	card.theme_type_variation=&"Primary" if status=="Open" else &"Button"
	var mark:=card.get_node_or_null("StateIcon") as TextureRect
	if mark==null:
		mark=Art.image(card,"StateIcon",null)
		Art.place(mark,Rect2(.35,.61,.3,.25))
	mark.self_modulate=Color("345471") if status!="Open" and card.get_theme_color("bg","Flow").get_luminance()>.5 else Color.WHITE
	mark.texture=Art.glyph({"Open":"play","Cleared":"cleared","Locked":"locked"}[status])

static func group(parent:Control,title:String,accent:String) -> GridContainer:
	var caption:=Label.new()
	caption.text=title
	caption.custom_minimum_size.y=83
	caption.add_theme_font_size_override("font_size",42)
	var recolor:=func(): caption.add_theme_color_override("font_color",parent.get_theme_color(accent,"Flow"))
	parent.theme_changed.connect(recolor)
	recolor.call()
	parent.add_child(caption)
	var grid:=GridContainer.new()
	grid.columns=4
	grid.add_theme_constant_override("h_separation",18)
	grid.add_theme_constant_override("v_separation",18)
	parent.add_child(grid)
	return grid

static func rush_tier(id:int) -> String:
	if id<=3: return "Tutorial"
	if id<=20: return "Easy"
	if id<=50: return "Normal"
	if id<=74: return "Hard"
	return "Expert"
