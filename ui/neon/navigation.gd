extends RefCounted
const Art:=preload("res://ui/neon/neon.gd")
const ENTRIES:=[["Home","Home","home"],["Levels","Levels","levels"],["Shop","Shop","shop"],["Collection","Album","stickers"],["Settings","Settings","settings"]]

static func build(host:Control,active:String,home:=false) -> Dictionary:
	var tabs:={}
	for i in ENTRIES.size():
		var entry:Array=ENTRIES[i]
		var tab:=Button.new()
		tab.name=entry[0]
		tab.tooltip_text=entry[1]
		tab.theme_type_variation=&"Primary" if active==entry[0] else &"Nav"
		host.add_child(tab)
		Art.place(tab,Rect2(i*.2,1.0 if home else 0.0,.2,0.0 if home else 1.0),5)
		if home: tab.offset_top=-Art.NAV_HEIGHT+5
		var icon:=Art.image(tab,"Icon",Art.glyph(entry[2]))
		var ink:=func():
			var light:=tab.get_theme_color("bg","Flow").get_luminance()>.5
			icon.self_modulate=Color("4a647b") if light or entry[0]==active else Color.WHITE
		tab.theme_changed.connect(ink)
		ink.call()
		Art.place(icon,Rect2(.28,.10,.44,.44))
		var label:=Label.new()
		label.name="Title"
		label.text=entry[1]
		label.horizontal_alignment=HORIZONTAL_ALIGNMENT_CENTER
		label.vertical_alignment=VERTICAL_ALIGNMENT_CENTER
		label.mouse_filter=Control.MOUSE_FILTER_IGNORE
		label.add_theme_font_size_override("font_size",25)
		if entry[0]==active: label.add_theme_color_override("font_color",Color("14394c"))
		tab.add_child(label)
		Art.place(label,Rect2(.01,.55,.98,.34))
		tabs[entry[0]]=tab
	return tabs
