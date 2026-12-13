extends RefCounted
const Art:=preload("res://ui/neon/neon.gd")
const Frame:=preload("res://ui/neon/game_frame.gd")

static func install(host:Control) -> void:
	Art.top_back(host.get_node("Back"))
	var title:Label=host.get_node("Title")
	title.horizontal_alignment=HORIZONTAL_ALIGNMENT_CENTER
	Frame.band(title,.18,.78,0,124)
	title.vertical_alignment=VERTICAL_ALIGNMENT_CENTER
	title.add_theme_font_size_override("font_size",51)
	var wallet:=host.get_node_or_null("Wallet") as Label
	if wallet==null:
		wallet=preload("res://ui/coin_balance.gd").new()
		wallet.name="Wallet"
		host.add_child(wallet)
	Frame.band(wallet,.73,1,0,124)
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

# Each catalog owns its scroll position. Snap again only when progression
# or the viewport changed, not on Back from browsing the same campaign.
static func align_row(scroll:ScrollContainer,card:Button) -> void:
	await scroll.get_tree().process_frame
	if not is_instance_valid(scroll) or not scroll.is_visible_in_tree(): return
	await scroll.get_tree().process_frame
	if not is_instance_valid(card) or not scroll.is_visible_in_tree(): return
	var stamp:=[card.get_instance_id(),scroll.size]
	if scroll.get_meta("aligned",[])==stamp: return
	scroll.set_meta("aligned",stamp)
	var groups:=scroll.get_child(0) as VBoxContainer
	var origin:=groups.global_position.y
	var top:=card.global_position.y-origin
	var rows:Array[float]=[0.0]
	var bottom:=0.0
	for group in groups.get_children():
		if group is GridContainer:
			for i in range(0,group.get_child_count(),group.columns):
				var cell:Control=group.get_child(i)
				rows.append(cell.global_position.y-origin)
				bottom=rows.back()+cell.size.y
		elif group is Label:
			rows.append(group.global_position.y-origin)
	# Small bottom inset lets the last page start at an intact row.
	var last:=0.0
	var desired:=0.0
	for y in rows:
		if y<=maxf(0,top-180): desired=y
		last=y
		if y+scroll.size.y>=bottom: break
	if top<scroll.size.y-card.size.y: desired=0
	var inset:=groups.get_node_or_null("EndInset") as Control
	if inset==null:
		inset=Control.new()
		inset.name="EndInset"
		groups.add_child(inset)
	inset.custom_minimum_size.y=maxf(0,ceilf(last+scroll.size.y-bottom)-groups.get_theme_constant("separation"))
	if desired+scroll.size.y<top+card.size.y: desired=last
	scroll.set_deferred("scroll_vertical",roundi(minf(desired,last)))

static func card_state(card:Button,id:int,status:String) -> void:
	card.tooltip_text="%s %d · %s" % [card.tr("Level"),id,card.tr(status)]
	card.theme_type_variation=&"Primary" if status=="Open" else &"Button"
	var mark:=card.get_node_or_null("StateIcon") as TextureRect
	if mark==null:
		mark=Art.image(card,"StateIcon",null)
		Art.place(mark,Rect2(.35,.61,.3,.25))
	var light:=card.get_theme_color("bg","Flow").get_luminance()>.5
	mark.self_modulate=Color("183750") if (status=="Open")!=light else Color.WHITE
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
