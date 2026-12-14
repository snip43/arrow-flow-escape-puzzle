extends "res://tests/stage2j_ui.gd"

const EXPECTED := {
	"ru":["На время","Наоборот","Мозаика","Бесконечный","Скоро"],
	"en":["Time Attack","Reverse","Mosaic","Infinite","Coming soon"],
	"zh_CN":["限时","反向","马赛克","无限","即将推出"],
}

func frames() -> void:
	for i in 4: await process_frame

func snapshot() -> Array:
	return [store.last_snapshot,app.album.values,app.last_campaign.values,app.session.coins,
		app.rush_progress.count,app.session.completed_count(),app.screen].duplicate(true)

func click_card(card:Control) -> void:
	for down in [true,false]:
		var event:=InputEventMouseButton.new()
		event.position=card.get_global_transform_with_canvas()*(card.size*.5)
		event.button_index=MOUSE_BUTTON_LEFT
		event.pressed=down
		view.push_input(event,true)

func verify_home(lang:String) -> void:
	var m=app.menu
	var names:=["Classic","Rush","Timed","Opposite","Mosaic","Infinite"]
	var tabs:=["Home","Shop","Collection","Settings"]
	check(m.mode_buttons.keys()==names and m.nav.keys()==tabs,"six modes and four tabs")
	var area:Rect2=app.get_node("Layout").get_global_rect()
	var used:=[]
	var errors:=[]
	for key in names+tabs+["Play","Track","Brand","Progress","Wallet","SaveNotice"]:
		var node:Control=m.get_node(key)
		if key=="SaveNotice" and not node.visible: continue
		var rect:=node.get_global_rect()
		if not node.is_visible_in_tree() or not area.grow(1).encloses(rect):
			errors.append([key,rect,area])
		for prior in used:
			if rect.intersects(prior.get_global_rect()):
				errors.append([key,prior.name,rect,prior.get_global_rect()])
		used.append(node)
		if key in names+tabs+["Brand"]:
			for part in node.get_children():
				if not rect.grow(1).encloses(part.get_global_rect()) or (part is Label and part.get_line_count()!=1):
					errors.append([key,part.name,rect,part.get_global_rect()])
	check(errors.is_empty(),"layout "+str(errors))
	var first:Button=m.get_node("Classic")
	var pitch:Vector2=m.get_node("Opposite").position-first.position
	check(absf(pitch.x-first.size.x-pitch.y+first.size.y)<1 and pitch.x>first.size.x,"uniform gap")
	var before:=snapshot()
	var labels:=[]
	var statuses:=[]
	var grid_ok:=true
	var inert:=true
	for i in names.size():
		var card:Button=m.mode_buttons[names[i]]
		var expected:=first.position+pitch*Vector2(i%2,floori(i/2.0))
		grid_ok=grid_ok and card.size==first.size and card.position==expected and card.disabled==(i>=2)
		var title:Label=card.get_node("Title")
		var detail:Label=card.get_node("Detail")
		grid_ok=grid_ok and not title.get_rect().intersects(detail.get_rect())
		if i<2: continue
		labels.append(title.tr(title.text))
		inert=inert and card.pressed.get_connections().is_empty() and card.focus_mode==Control.FOCUS_NONE
		statuses.append(detail.text)
		click_card(card)
	check(grid_ok,"grid "+lang)
	check(labels==EXPECTED[lang].slice(0,4) and statuses.count(EXPECTED[lang][-1])==4,"labels "+str([labels,statuses]))
	check(inert,"no launch route")
	await frames()
	check(snapshot()==before and m.visible,"previews inert")
	print(lang," ",theme_name," ",view.size," card ",first.size," save notice ",m.get_node("SaveNotice").visible)

func run() -> void:
	view.size_2d_override_stretch=true
	view.render_target_update_mode=SubViewport.UPDATE_ALWAYS
	root.add_child(view)
	size_view(Vector2i(405,720))
	store=Fixture.make_store()
	check(Fixture.seed_profile(store,2,95),"fixture")
	store.restore()
	check(store.ensure_inventory(),"inventory")
	mount()
	for dims in [Vector2i(405,720),Vector2i(414,920)]:
		size_view(dims)
		await frames()
		for lang in EXPECTED:
			app.display.write_option("language",lang)
			app.Language.install(lang)
			for tone in ["light","dark"]:
				theme_name=tone
				app.display.write_option("appearance",tone)
				app.update_appearance()
				app.show_menu()
				await frames()
				await verify_home(lang)
				if (dims.x==405 and lang=="ru") or (dims.x==414 and lang==("zh_CN" if tone=="dark" else "en")):
					await shot("home-"+lang)
				var notice:Label=app.menu.get_node("SaveNotice")
				notice.text=store.CONFLICT
				notice.show()
				await frames()
				await verify_home(lang)
				notice.hide()
	size_view(Vector2i(405,540))
	await frames()
	var layout=app.get_node("Layout")
	var margins:=preload("res://ui/safe_layout.gd").mobile_margins(view.size_2d_override,Rect2(0,0,405,540),Rect2(0,48,405,466))
	layout.offset_top=margins.y
	layout.offset_bottom=-margins.w
	app.menu.get_node("SaveNotice").show()
	await frames()
	await verify_home("zh_CN")
	app.menu.get_node("SaveNotice").hide()
	size_view(Vector2i(405,720))
	await frames()
	var m=app.menu
	check(m.current_mode=="classic" and m.classic_count==2 and m.rush_count==0,"progress")
	click_card(m.get_node("Classic"))
	check(app.screen==app.Screen.CLASSIC_HUB,"Classic hub")
	app.show_menu()
	m.get_node("Play").pressed.emit()
	check(app.screen==app.Screen.GAME and app.game.level_id==3 and app.last_campaign.values.mode=="classic","continue Classic")
	app.request_back()
	app.show_menu()
	await frames()
	click_card(m.get_node("Rush"))
	check(app.screen==app.Screen.RUSH_HUB,"Rush hub")
	app.rush_hub.play()
	app.leave_rush_board(false)
	app.show_menu()
	check(m.current_mode=="rush","Rush progress")
	m.get_node("Play").pressed.emit()
	check(app.screen==app.Screen.RUSH and app.rush.attempt.index==0 and app.last_campaign.values.mode=="rush","continue Rush")
	app.leave_rush_board(false)
	app.show_menu()
	for pair in [["Shop",app.shop],["Settings",app.settings],["Collection",app.collection]]:
		m.get_node(pair[0]).pressed.emit()
		check(pair[1].visible,"route "+pair[0])
		app.request_back()
		check(m.visible and not pair[1].visible,"home return")
	app.free()
	for owner in [store,rush_files,preference_files]: check(Fixture.clean(owner),"clean fixture")
	print("STAGE 2K home: %d checks, %d failures"%[checks,failures])
	quit(1 if failures else 0)
